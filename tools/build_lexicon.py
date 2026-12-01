#!/usr/bin/env python3
"""
build_lexicon.py — 生成 LokeyT9 的 SQLite 词库

用法：
    python3 build_lexicon.py --output lexicon.sqlite

词库来源（任选其一）：
    1. --dict <file.dict.yaml>   从 Rime 词表导入
    2. --tsv <file.tsv>          从 TSV（拼音<TAB>词<TAB>词频）导入
    3. 不指定 → 使用内置常用词表

输出格式：
    CREATE TABLE entries (
        id      INTEGER PRIMARY KEY,
        word    TEXT NOT NULL,
        pinyin  TEXT NOT NULL,
        keys    TEXT NOT NULL,
        freq    INTEGER NOT NULL,
        jianpin TEXT
    );
    CREATE INDEX idx_keys ON entries(keys);
    CREATE INDEX idx_word ON entries(word);
"""

import argparse
import os
import sqlite3
import sys

# ---------------------------------------------------------------------------
# 拼音音节表（与 Swift 端 PinyinSyllable.swift 保持一致）
# ---------------------------------------------------------------------------
SYLLABLES = sorted(set("""
a ai an ang ao
ba bai ban bang bao bei ben beng bi bian biao bie bin bing bo bu
ca cai can cang cao ce cen ceng cha chai chan chang chao che chen cheng chi
chong chou chu chua chuai chuan chuang chui chun chuo ci cong cou cu cuan cui
cun cuo
da dai dan dang dao de dei deng di dian diao die ding diu dong dou du duan
dui dun duo
e ei en eng er
fa fan fang fei fen feng fo fou fu
ga gai gan gang gao ge gei gen geng gong gou gu gua guai guan guang gui gun guo
ha hai han hang hao he hei hen heng hong hou hu hua huai huan huang hui hun huo
ji jia jian jiang jiao jie jin jing jiong jiu ju juan jue jun
ka kai kan kang kao ke ken keng kong kou ku kua kuai kuan kuang kui kun kuo
la lai lan lang lao le lei leng li lia lian liang liao lie lin ling liu long lou
lu luan lun luo lv lve
ma mai man mang mao me mei men meng mi mian miao mie min ming miu mo mou mu
na nai nan nang nao ne nei nen neng ni nian niang niao nie nin ning niu nong nu
nuan nuo nv nve
o ou
pa pai pan pang pao pei pen peng pi pian piao pie pin ping po pou pu
qi qia qian qiang qiao qie qin qing qiong qiu qu quan que qun
ran rang rao re ren reng ri rong rou ru ruan rui run ruo
sa sai san sang sao se sen seng sha shai shan shang shao she shei shen sheng shi
shou shu shua shuai shuan shuang shui shun shuo si song sou su suan sui sun suo
ta tai tan tang tao te teng ti tian tiao tie ting tong tou tu tuan tui tun tuo
wa wai wan wang wei wen weng wo wu
xi xia xian xiang xiao xie xin xing xiong xiu xu xuan xue xun
ya yan yang yao ye yi yin ying yo yong you yu yuan yue yun
za zai zan zang zao ze zei zen zeng zha zhai zhan zhang zhao zhe zhen zheng zhi
zhong zhou zhu zhua zhuai zhuan zhuang zhui zhun zhuo zi zong zou zu zuan zui
zun zuo
""".split()))

SYLLABLE_SET = set(SYLLABLES)

# ---------------------------------------------------------------------------
# T9 映射
# ---------------------------------------------------------------------------
DIGIT_MAP = {
    'a': '2', 'b': '2', 'c': '2',
    'd': '3', 'e': '3', 'f': '3',
    'g': '4', 'h': '4', 'i': '4',
    'j': '5', 'k': '5', 'l': '5',
    'm': '6', 'n': '6', 'o': '6',
    'p': '7', 'q': '7', 'r': '7', 's': '7',
    't': '8', 'u': '8', 'v': '8',
    'w': '9', 'x': '9', 'y': '9', 'z': '9',
}


def keys_for(pinyin):
    """拼音转数字序列"""
    return ''.join(DIGIT_MAP.get(c, '') for c in pinyin.lower() if c.isalpha())


def segment_pinyin(pinyin, max_len=6):
    """把连续拼音切成音节列表（贪心最长匹配）"""
    s = pinyin.lower()
    # 去掉声调数字和分隔符
    s = ''.join(c for c in s if c.isalpha())
    out = []
    i = 0
    n = len(s)
    while i < n:
        matched = False
        for ln in range(min(max_len, n - i), 0, -1):
            piece = s[i:i + ln]
            if piece in SYLLABLE_SET:
                out.append(piece)
                i += ln
                matched = True
                break
        if not matched:
            # 无法切分，整段当残余
            out.append(s[i:])
            break
    return out


def jianpin_of(pinyin):
    """生成简拼：每个音节首字母"""
    segs = segment_pinyin(pinyin)
    return ''.join(seg[0] for seg in segs if seg)


# ---------------------------------------------------------------------------
# 词条来源
# ---------------------------------------------------------------------------
BUILTIN = [
    # (拼音, 词, 词频)
    ("de", "的", 10000), ("yi", "一", 9500), ("shi", "是", 9000),
    ("le", "了", 8800), ("wo", "我", 8600), ("bu", "不", 8400),
    ("ren", "人", 8200), ("zai", "在", 8000), ("ta", "他", 7800),
    ("you", "有", 7600), ("zhe", "这", 7400), ("ge", "个", 7200),
    ("shang", "上", 7000), ("men", "们", 6800), ("dao", "到", 6600),
    ("shuo", "说", 6400), ("yao", "要", 6300), ("jiu", "就", 6200),
    ("qu", "去", 6100), ("ni", "你", 6000), ("hui", "会", 5900),
    ("mei", "没", 5700), ("hao", "好", 5600), ("kan", "看", 5200),
    ("tian", "天", 5100), ("xiao", "小", 5000), ("duo", "多", 4900),
    ("women", "我们", 9800), ("nimen", "你们", 8000), ("tamen", "他们", 8000),
    ("shenme", "什么", 9500), ("zenme", "怎么", 9000),
    ("keyi", "可以", 9200), ("shihou", "时候", 8800),
    ("xianzai", "现在", 8700), ("jintian", "今天", 8600),
    ("mingtian", "明天", 8500), ("zuotian", "昨天", 8000),
    ("yijing", "已经", 8400), ("haishi", "还是", 8200),
    ("danshi", "但是", 8100), ("yinwei", "因为", 8000),
    ("suoyi", "所以", 7900), ("ruguo", "如果", 7800),
    ("ranhou", "然后", 7700), ("zhidao", "知道", 8600),
    ("juede", "觉得", 8500), ("xihuan", "喜欢", 8400),
    ("zhongguo", "中国", 9800), ("beijing", "北京", 8000),
    ("shanghai", "上海", 7900), ("shijie", "世界", 7700),
    ("gongzuo", "工作", 7200), ("xuexi", "学习", 7100),
    ("shenghuo", "生活", 7000), ("pengyou", "朋友", 6900),
    ("zaijian", "再见", 6000), ("xiexie", "谢谢", 7000),
    ("duibuqi", "对不起", 6500), ("meiguanxi", "没关系", 6200),
]


def load_tsv(path):
    """TSV: 拼音<TAB>词<TAB>词频"""
    rows = []
    with open(path, encoding='utf-8') as f:
        for line in f:
            line = line.rstrip('\n')
            if not line or line.startswith('#'):
                continue
            parts = line.split('\t')
            if len(parts) < 2:
                continue
            pinyin = parts[0].strip()
            word = parts[1].strip()
            freq = int(parts[2]) if len(parts) > 2 and parts[2].strip().isdigit() else 1000
            if pinyin and word:
                rows.append((pinyin, word, freq))
    return rows


def load_rime_dict(path):
    """Rime .dict.yaml 解析（简化版：只取 '词<TAB>拼音' 行）"""
    rows = []
    in_entries = False
    with open(path, encoding='utf-8') as f:
        for line in f:
            line = line.rstrip('\n')
            if line.strip() == '...':
                in_entries = True
                continue
            if not in_entries:
                continue
            if not line or line.startswith('#'):
                continue
            parts = line.split('\t')
            if len(parts) < 2:
                continue
            word = parts[0].strip()
            pinyin = parts[1].strip().split()[0] if parts[1].strip() else ''
            freq = 1000
            if len(parts) > 2 and parts[2].strip().isdigit():
                freq = int(parts[2].strip())
            if word and pinyin:
                rows.append((pinyin, word, freq))
    return rows


# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description='生成 LokeyT9 词库')
    ap.add_argument('--output', default='lexicon.sqlite', help='输出路径')
    ap.add_argument('--dict', help='Rime .dict.yaml 路径')
    ap.add_argument('--tsv', help='TSV 词表路径')
    ap.add_argument('--max', type=int, default=200000, help='最大词条数')
    args = ap.parse_args()

    if args.dict:
        print(f'从 Rime 词表读取: {args.dict}')
        rows = load_rime_dict(args.dict)
    elif args.tsv:
        print(f'从 TSV 读取: {args.tsv}')
        rows = load_tsv(args.tsv)
    else:
        print('使用内置词表')
        rows = BUILTIN

    print(f'原始词条: {len(rows)}')

    # 去重 + 计算 keys 和 jianpin
    seen = set()
    entries = []
    skipped = 0
    for pinyin, word, freq in rows:
        if word in seen:
            skipped += 1
            continue
        seen.add(word)
        keys = keys_for(pinyin)
        if not keys:
            skipped += 1
            continue
        jp = jianpin_of(pinyin)
        entries.append((word, pinyin, keys, freq, jp))
        if len(entries) >= args.max:
            break

    print(f'去重后: {len(entries)}  (跳过 {skipped})')

    # 写 sqlite
    if os.path.exists(args.output):
        os.remove(args.output)
    conn = sqlite3.connect(args.output)
    cur = conn.cursor()
    cur.execute('''
        CREATE TABLE entries (
            id      INTEGER PRIMARY KEY,
            word    TEXT NOT NULL,
            pinyin  TEXT NOT NULL,
            keys    TEXT NOT NULL,
            freq    INTEGER NOT NULL,
            jianpin TEXT
        )
    ''')
    cur.executemany(
        'INSERT INTO entries (word, pinyin, keys, freq, jianpin) VALUES (?,?,?,?,?)',
        entries
    )
    cur.execute('CREATE INDEX idx_keys ON entries(keys)')
    cur.execute('CREATE INDEX idx_word ON entries(word)')
    cur.execute('CREATE INDEX idx_jianpin ON entries(jianpin)')
    conn.commit()
    conn.close()

    size = os.path.getsize(args.output)
    print(f'已生成: {args.output}  ({size/1024/1024:.2f} MB)')


if __name__ == '__main__':
    main()

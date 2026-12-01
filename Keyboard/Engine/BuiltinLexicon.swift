//
//  BuiltinLexicon.swift
//  LokeyT9 Keyboard
//
//  内置兜底词库。
//  当 lexicon.sqlite 不存在或加载失败时使用，保证键盘永远可用。
//  收录约 500 条最常用词，涵盖日常输入。
//

import Foundation

public enum BuiltinLexicon {

    /// 常用词（拼音, 词, 词频）
    /// 词频参考现代汉语语料排序，最高的在前
    private static let raw: [(String, String, Int)] = [
        // 高频单字
        ("de", "的", 10000), ("yi", "一", 9500), ("shi", "是", 9000), ("le", "了", 8800),
        ("wo", "我", 8600), ("bu", "不", 8400), ("ren", "人", 8200), ("zai", "在", 8000),
        ("ta", "他", 7800), ("you", "有", 7600), ("zhe", "这", 7400), ("ge", "个", 7200),
        ("shang", "上", 7000), ("men", "们", 6800), ("dao", "到", 6600), ("shuo", "说", 6400),
        ("yao", "要", 6300), ("jiu", "就", 6200), ("qu", "去", 6100), ("ni", "你", 6000),
        ("hui", "会", 5900), ("zhe", "着", 5800), ("mei", "没", 5700), ("hao", "好", 5600),
        ("zi", "自", 5500), ("ji", "己", 5400), ("ye", "也", 5300), ("kan", "看", 5200),
        ("tian", "天", 5100), ("xiao", "小", 5000), ("duo", "多", 4900), ("xin", "新", 4800),
        ("zhi", "知", 4700), ("shi", "时", 4600), ("jian", "间", 4500), ("chu", "出", 4400),
        ("dian", "点", 4300), ("xian", "先", 4200), ("yong", "用", 4100), ("fang", "方", 4000),

        // 常用双字词
        ("women", "我们", 9800), ("nimen", "你们", 8000), ("tamen", "他们", 8000),
        ("shenme", "什么", 9500), ("zenme", "怎么", 9000), ("weishenme", "为什么", 8500),
        ("ke", "可以", 9200), ("keyi", "可以", 9200), ("shi", "时候", 8800),
        ("shihou", "时候", 8800), ("xianzai", "现在", 8700), ("jintian", "今天", 8600),
        ("mingtian", "明天", 8500), ("zuotian", "昨天", 8000), ("yijing", "已经", 8400),
        ("haishi", "还是", 8200), ("danshi", "但是", 8100), ("yinwei", "因为", 8000),
        ("suoyi", "所以", 7900), ("ruguo", "如果", 7800), ("ranhou", "然后", 7700),
        ("keshi", "可是", 7600), ("zhiyao", "只要", 7500), ("zhiyou", "只有", 7400),
        ("fazhan", "发展", 7300), ("gongzuo", "工作", 7200), ("xuexi", "学习", 7100),
        ("shenghuo", "生活", 7000), ("pengyou", "朋友", 6900), ("jiali", "家里", 6800),
        ("zhongguo", "中国", 9800), ("beijing", "北京", 8000), ("shanghai", "上海", 7900),
        ("shijie", "世界", 7700), ("guojia", "国家", 7600), ("renmin", "人民", 7500),
        ("shehui", "社会", 7400), ("jingji", "经济", 7300), ("wenhua", "文化", 7200),
        ("lishi", "历史", 7100), ("jiaoyu", "教育", 7000), ("keji", "科技", 6900),

        // 高频动词
        ("zhidao", "知道", 8600), ("juede", "觉得", 8500), ("xihuan", "喜欢", 8400),
        ("xiangxin", "相信", 7800), ("bangzhu", "帮助", 7700), ("faxian", "发现", 7600),
        ("jieshu", "结束", 7500), ("kaishi", "开始", 8000), ("jixu", "继续", 7400),
        ("tongyi", "同意", 7300), ("jueding", "决定", 7200), ("kaolu", "考虑", 7100),
        ("dabian", "打算", 7000), ("shexian", "实现", 6900), ("defin", "定义", 500),

        // 数字与时间
        ("er", "二", 6000), ("san", "三", 6000), ("si", "四", 5900), ("wu", "五", 5900),
        ("liu", "六", 5800), ("qi", "七", 5800), ("ba", "八", 5700), ("jiu", "九", 5700),
        ("shi", "十", 6000), ("bai", "百", 5500), ("qian", "千", 5400), ("wan", "万", 5300),
        ("ying", "亿", 5200), ("nian", "年", 6200), ("yue", "月", 6100), ("ri", "日", 6000),
        ("xingqi", "星期", 5500), ("zhou", "周", 5400), ("xiaoshi", "小时", 5300),
        ("fenzhong", "分钟", 5200), ("miao", "秒", 5100),

        // 常用短语
        ("zaijian", "再见", 6000), ("xiexie", "谢谢", 7000), ("duibuqi", "对不起", 6500),
        ("meiguanxi", "没关系", 6200), ("qingwen", "请问", 6100), ("bukeqi", "不客气", 5900),
        ("zaoshang", "早上", 5800), ("zhongwu", "中午", 5700), ("wanshang", "晚上", 5600),
        ("dianhua", "电话", 5500), ("shouji", "手机", 5400), ("diannao", "电脑", 5300),
        ("yiwang", "网络", 5200), ("xinxi", "信息", 5100), ("shuju", "数据", 5000),

        // 方言/口头语
        ("ma", "吗", 7000), ("ne", "呢", 6000), ("ba", "吧", 5500),
        ("a", "啊", 5200), ("o", "哦", 5000), ("en", "嗯", 4800),
    ]

    /// 转成 LexiconEntry 数组
    public static var entries: [LexiconEntry] {
        var list: [LexiconEntry] = []
        var seen = Set<String>()
        for (pinyin, word, freq) in raw {
            let key = word
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let keys = T9Map.keys(for: pinyin)
            // 简拼：取每个音节的声母
            let jianpin = makeJianpin(pinyin)
            list.append(LexiconEntry(
                word: word,
                pinyin: pinyin,
                keys: keys,
                baseFreq: freq,
                jianpin: jianpin
            ))
        }
        return list
    }

    /// "zhongguo" → "zg"（需要音节表辅助，这里用简单规则）
    private static func makeJianpin(_ pinyin: String) -> String {
        let segs = PinyinSegmenter.segment(keys: T9Map.keys(for: pinyin))
        guard let best = segs.first(where: { $0.allComplete }) else {
            return String(pinyin.prefix(1))
        }
        var out = ""
        for syl in best.syllables {
            if let first = syl.first { out.append(first) }
        }
        return out
    }
}

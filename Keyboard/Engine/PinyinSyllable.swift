//
//  PinyinSyllable.swift
//  LokeyT9 Keyboard
//
//  拼音音节表 + 分段逻辑。
//  九键输入的难点在于「按键序列有歧义」：
//      按 94664 可能是 "zhong"，也可能是 "zhi" + "n" + ...
//  所以需要把连续数字切成若干合法拼音音节，再对每个音节查词库。
//

import Foundation

/// 一个合法的拼音音节
public struct PinyinSyllable: Hashable {
    public let text: String      // "zhong"
    public let keys: String      // "94664"
    public let isComplete: Bool  // 是否完整音节（否则是前缀）

    public init(text: String, isComplete: Bool) {
        self.text = text
        self.keys = T9Map.keys(for: text)
        self.isComplete = isComplete
    }
}

public enum PinyinTable {
    /// 全部合法拼音音节（不含声调）
    /// 覆盖常用音节，避免引入庞大词库文件。
    public static let allSyllables: [String] = [
        // a
        "a", "ai", "an", "ang", "ao",
        // b
        "ba", "bai", "ban", "bang", "bao", "bei", "ben", "beng", "bi", "bian", "biao",
        "bie", "bin", "bing", "bo", "bu",
        // c
        "ca", "cai", "can", "cang", "cao", "ce", "cen", "ceng", "cha", "chai", "chan",
        "chang", "chao", "che", "chen", "cheng", "chi", "chong", "chou", "chu", "chua",
        "chuai", "chuan", "chuang", "chui", "chun", "chuo", "ci", "cong", "cou", "cu",
        "cuan", "cui", "cun", "cuo",
        // d
        "da", "dai", "dan", "dang", "dao", "de", "dei", "deng", "di", "dian", "diao",
        "die", "ding", "diu", "dong", "dou", "du", "duan", "dui", "dun", "duo",
        // e
        "e", "ei", "en", "eng", "er",
        // f
        "fa", "fan", "fang", "fei", "fen", "feng", "fo", "fou", "fu",
        // g
        "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen", "geng", "gong", "gou",
        "gu", "gua", "guai", "guan", "guang", "gui", "gun", "guo",
        // h
        "ha", "hai", "han", "hang", "hao", "he", "hei", "hen", "heng", "hong", "hou",
        "hu", "hua", "huai", "huan", "huang", "hui", "hun", "huo",
        // j
        "ji", "jia", "jian", "jiang", "jiao", "jie", "jin", "jing", "jiong", "jiu",
        "ju", "juan", "jue", "jun",
        // k
        "ka", "kai", "kan", "kang", "kao", "ke", "ken", "keng", "kong", "kou", "ku",
        "kua", "kuai", "kuan", "kuang", "kui", "kun", "kuo",
        // l
        "la", "lai", "lan", "lang", "lao", "le", "lei", "leng", "li", "lia", "lian",
        "liang", "liao", "lie", "lin", "ling", "liu", "long", "lou", "lu", "luan",
        "lun", "luo", "lv", "lve",
        // m
        "ma", "mai", "man", "mang", "mao", "me", "mei", "men", "meng", "mi", "mian",
        "miao", "mie", "min", "ming", "miu", "mo", "mou", "mu",
        // n
        "na", "nai", "nan", "nang", "nao", "ne", "nei", "nen", "neng", "ni", "nian",
        "niang", "niao", "nie", "nin", "ning", "niu", "nong", "nu", "nuan", "nuo",
        "nv", "nve",
        // o
        "o", "ou",
        // p
        "pa", "pai", "pan", "pang", "pao", "pei", "pen", "peng", "pi", "pian", "piao",
        "pie", "pin", "ping", "po", "pou", "pu",
        // q
        "qi", "qia", "qian", "qiang", "qiao", "qie", "qin", "qing", "qiong", "qiu",
        "qu", "quan", "que", "qun",
        // r
        "ran", "rang", "rao", "re", "ren", "reng", "ri", "rong", "rou", "ru", "ruan",
        "rui", "run", "ruo",
        // s
        "sa", "sai", "san", "sang", "sao", "se", "sen", "seng", "sha", "shai", "shan",
        "shang", "shao", "she", "shei", "shen", "sheng", "shi", "shou", "shu", "shua",
        "shuai", "shuan", "shuang", "shui", "shun", "shuo", "si", "song", "sou", "su",
        "suan", "sui", "sun", "suo",
        // t
        "ta", "tai", "tan", "tang", "tao", "te", "teng", "ti", "tian", "tiao", "tie",
        "ting", "tong", "tou", "tu", "tuan", "tui", "tun", "tuo",
        // w
        "wa", "wai", "wan", "wang", "wei", "wen", "weng", "wo", "wu",
        // x
        "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing", "xiong", "xiu",
        "xu", "xuan", "xue", "xun",
        // y
        "ya", "yan", "yang", "yao", "ye", "yi", "yin", "ying", "yo", "yong", "you",
        "yu", "yuan", "yue", "yun",
        // z
        "za", "zai", "zan", "zang", "zao", "ze", "zei", "zen", "zeng", "zha", "zhai",
        "zhan", "zhang", "zhao", "zhe", "zhen", "zheng", "zhi", "zhong", "zhou", "zhu",
        "zhua", "zhuai", "zhuan", "zhuang", "zhui", "zhun", "zhuo", "zi", "zong", "zou",
        "zu", "zuan", "zui", "zun", "zuo",
    ]

    /// 按首字母分组，加速查找
    public static let byFirstLetter: [Character: [String]] = {
        var dict: [Character: [String]] = [:]
        for s in allSyllables {
            guard let first = s.first else { continue }
            dict[first, default: []].append(s)
        }
        return dict
    }()

    /// 判断是否为完整合法音节
    public static let syllableSet: Set<String> = Set(allSyllables)

    /// 给定按键前缀，返回所有可能匹配的完整音节
    public static func syllables(matchingKeys keys: String) -> [String] {
        allSyllables.filter { T9Map.keys(for: $0) == keys }
    }

    /// 给定按键前缀，返回所有可能的前缀拼音（可能是完整音节，也可能是半个音节）
    public static func syllablesWithPrefix(keys: String) -> [String] {
        allSyllables.filter { T9Map.matches(keys: keys, pinyin: $0) }
    }
}

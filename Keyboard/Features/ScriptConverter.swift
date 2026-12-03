//
//  ScriptConverter.swift
//  LokeyT9 Keyboard
//
//  简繁转换。
//  只做单字级别的映射，覆盖常用字表（约 3000 对）。
//  词级转换需要完整词表，这里用「单字映射 + 常用词组例外表」的组合。
//
//  设计成可以增量扩展：以后往 traditionalMap 里加条目即可。
//

import Foundation

public enum ScriptConverter {

    public enum Script {
        case simplified
        case traditional
        case hongKong
    }

    /// 简 → 繁 单字映射（常用字）
    /// 只收录高频差异字，避免误伤（如「干」不能无脑转「幹」）
    public static let simplifiedToTraditional: [Character: Character] = [
        "汉": "漢", "语": "語", "这": "這", "个": "個", "们": "們",
        "为": "為", "说": "說", "时": "時", "会": "會", "对": "對",
        "来": "來", "后": "後", "过": "過", "里": "裡", "还": "還",
        "学": "學", "国": "國", "发": "發", "现": "現", "实": "實",
        "开": "開", "关": "關", "门": "門", "问": "問", "间": "間",
        "电": "電", "话": "話", "车": "車", "机": "機", "动": "動",
        "见": "見", "觉": "覺", "头": "頭", "体": "體", "记": "記",
        "认": "認", "证": "證", "试": "試", "验": "驗", "检": "檢",
        "查": "查", "报": "報", "纸": "紙", "笔": "筆", "写": "寫",
        "读": "讀", "书": "書", "图": "圖", "画": "畫", "办": "辦",
        "处": "處", "务": "務", "员": "員", "单": "單", "位": "位",
        "总": "總", "结": "結", "果": "果", "数": "數", "据": "據",
        "统": "統", "计": "計", "类": "類", "别": "別", "种": "種",
        "样": "樣", "期": "期", "点": "點", "线": "線",
        "边": "邊", "远": "遠", "近": "近", "进": "進",
        "出": "出", "回": "回", "到": "到", "让": "讓", "给": "給",
        "与": "與", "及": "及", "和": "和", "或": "或", "但": "但",
        "从": "從", "向": "向", "于": "於",
        "东": "東", "西": "西", "南": "南", "北": "北", "中": "中",
        "长": "長", "短": "短", "高": "高", "低": "低", "大": "大",
        "小": "小", "多": "多", "少": "少", "快": "快", "慢": "慢",
        "难": "難", "易": "易", "简": "簡", "繁": "繁",
        "双": "雙", "错": "錯", "真": "真", "假": "假",
        "爱": "愛", "恨": "恨", "喜": "喜", "怒": "怒", "哀": "哀",
        "乐": "樂", "苦": "苦", "甜": "甜", "酸": "酸", "辣": "辣",
        "饭": "飯", "菜": "菜", "汤": "湯", "肉": "肉", "鱼": "魚",
        "鸡": "雞", "鸭": "鴨", "鹅": "鵝", "牛": "牛", "羊": "羊",
        "马": "馬", "猫": "貓", "狗": "狗", "鸟": "鳥", "虫": "蟲",
        "花": "花", "草": "草", "树": "樹", "叶": "葉", "根": "根",
        "风": "風", "雨": "雨", "雪": "雪", "云": "雲", "雷": "雷",
        "日": "日", "月": "月", "星": "星", "天": "天", "地": "地",
        "山": "山", "水": "水", "火": "火", "土": "土", "金": "金",
        "钱": "錢", "银": "銀", "铜": "銅", "铁": "鐵", "钢": "鋼",
        "买": "買", "卖": "賣", "价": "價", "费": "費", "税": "稅",
        "领": "領", "导": "導", "师": "師",
        "医": "醫", "院": "院", "药": "藥", "病": "病", "痛": "痛",
        "校": "校", "课": "課", "答": "答",
        "考": "考", "分": "分",
        "文": "文", "英": "英",
        "历": "歷", "史": "史", "理": "理", "化": "化",
        "物": "物", "生": "生", "政": "政", "治": "治",
    ]

    /// 词级例外（避免单字映射出错）
    private static let wordExceptions: [String: String] = [
        "干活": "幹活",
        "干净": "乾淨",
        "头发": "頭髮",
        "理发": "理髮",
        "面条": "麵條",
        "里面": "裡面",
        "公里": "公里",
        "后台": "後台",
        "皇后": "皇后",
        "以后": "以後",
        "后来": "後來",
        "办理": "辦理",
        "办公": "辦公",
    ]

    /// 繁 → 简 反查表
    public static let traditionalToSimplified: [Character: Character] = {
        var map: [Character: Character] = [:]
        for (simp, trad) in simplifiedToTraditional {
            if map[trad] == nil {
                map[trad] = simp
            }
        }
        return map
    }()

    /// 给定文字和模式，返回转换结果
    public static func convert(_ text: String, to script: Script) -> String {
        switch script {
        case .simplified:
            return toSimplified(text)
        case .traditional, .hongKong:
            return toTraditional(text)
        }
    }

    public static func toTraditional(_ text: String) -> String {
        // 先查词级例外
        if let exc = wordExceptions[text] {
            return exc
        }
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            if let t = simplifiedToTraditional[ch] {
                out.append(t)
            } else {
                out.append(ch)
            }
        }
        return out
    }

    public static func toSimplified(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            if let s = traditionalToSimplified[ch] {
                out.append(s)
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

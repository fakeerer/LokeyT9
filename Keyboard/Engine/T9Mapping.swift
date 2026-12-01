//
//  T9Mapping.swift
//  LokeyT9 Keyboard
//
//  九键数字到拼音字母的映射表。
//  与 iOS 系统九键一致：2=abc 3=def 4=ghi 5=jkl 6=mno 7=pqrs 8=tuv 9=wxyz
//

import Foundation

/// 九键布局的键位定义
public enum T9Key: Int, CaseIterable {
    case k1 = 1, k2, k3, k4, k5, k6, k7, k8, k9

    /// 该键包含的字母（用于显示在键帽上）
    public var letters: String {
        switch self {
        case .k1: return ""
        case .k2: return "abc"
        case .k3: return "def"
        case .k4: return "ghi"
        case .k5: return "jkl"
        case .k6: return "mno"
        case .k7: return "pqrs"
        case .k8: return "tuv"
        case .k9: return "wxyz"
        }
    }

    /// 数字字符
    public var digit: String { String(rawValue) }
}

/// 数字 → 字母集合
public enum T9Map {
    /// 0-9 每个数字对应的字母（0 和 1 无字母）
    public static let digitToLetters: [Character: [Character]] = [
        "2": ["a", "b", "c"],
        "3": ["d", "e", "f"],
        "4": ["g", "h", "i"],
        "5": ["j", "k", "l"],
        "6": ["m", "n", "o"],
        "7": ["p", "q", "r", "s"],
        "8": ["t", "u", "v"],
        "9": ["w", "x", "y", "z"],
    ]

    /// 字母 → 数字（反向映射，用于把拼音转成按键序列）
    public static let letterToDigit: [Character: Character] = {
        var map: [Character: Character] = [:]
        for (digit, letters) in digitToLetters {
            for letter in letters {
                map[letter] = digit
            }
        }
        return map
    }()

    /// 把一段拼音（"zhong"）转成按键序列（"94664"）
    public static func keys(for pinyin: String) -> String {
        var out = ""
        for ch in pinyin.lowercased() {
            if let d = letterToDigit[ch] {
                out.append(d)
            } else {
                // 非字母（比如 ' 分隔符）直接跳过
                continue
            }
        }
        return out
    }

    /// 按键序列能否匹配某个拼音（长度前缀匹配）
    /// - Parameters:
    ///   - keys: 用户按下的数字序列
    ///   - pinyin: 待比对的拼音（全拼）
    /// - Returns: 是否所有位都匹配
    public static func matches(keys: String, pinyin: String) -> Bool {
        let pk = T9Map.keys(for: pinyin)
        guard pk.count >= keys.count else { return false }
        return pk.hasPrefix(keys)
    }

    /// 精确匹配（长度相等）
    public static func exactlyMatches(keys: String, pinyin: String) -> Bool {
        return T9Map.keys(for: pinyin) == keys
    }
}

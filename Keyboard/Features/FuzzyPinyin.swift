//
//  FuzzyPinyin.swift
//  LokeyT9 Keyboard
//
//  模糊音支持（功能 9：给使用者选择权）。
//
//  南方口音常见混淆：zh/z、ch/c、sh/s、n/l、an/ang、en/eng、in/ing、fen/feng
//  开启后，输入 "zong"（按 9 6 6 4）也能匹配到「中」。
//
//  与老版本的区别：不再是一刀切的全开/全关，
//  而是每一组独立开关，由 KeyboardSettings.fuzzyRuleSet 描述。
//
//  实现方式：把拼音串按启用规则归一化成"模糊形式"，
//  查询时对候选的拼音做同样归一化后比较。
//

import Foundation

// MARK: - 规则集合

/// 描述「当前启用了哪些模糊规则」，由设置页逐项控制。
public struct FuzzyRuleSet: Equatable {
    public var zhZ: Bool
    public var chC: Bool
    public var shS: Bool
    public var nL: Bool
    public var anAng: Bool
    public var enEng: Bool
    public var inIng: Bool
    public var fenFeng: Bool

    public init(zhZ: Bool = false,
                chC: Bool = false,
                shS: Bool = false,
                nL: Bool = false,
                anAng: Bool = false,
                enEng: Bool = false,
                inIng: Bool = false,
                fenFeng: Bool = false) {
        self.zhZ = zhZ
        self.chC = chC
        self.shS = shS
        self.nL = nL
        self.anAng = anAng
        self.enEng = enEng
        self.inIng = inIng
        self.fenFeng = fenFeng
    }

    /// 一条规则都没开
    public static let none = FuzzyRuleSet()

    /// 全开（预设「南方口音」）
    public static let all = FuzzyRuleSet(
        zhZ: true, chC: true, shS: true, nL: true,
        anAng: true, enEng: true, inIng: true, fenFeng: true
    )

    public var isActive: Bool {
        zhZ || chC || shS || nL || anAng || enEng || inIng || fenFeng
    }

    /// 归一化时使用的替换组，(规范形, [变体])
    /// 顺序很重要：长串优先，否则 "zh" 会被 "z" 先吃掉。
    var substitutionGroups: [(String, [String])] {
        var g: [(String, [String])] = []
        if zhZ { g.append(("zh", ["z"])) }
        if chC { g.append(("ch", ["c"])) }
        if shS { g.append(("sh", ["s"])) }
        if anAng {
            g.append(("ang", ["an"]))
            g.append(("iang", ["ian"]))
            g.append(("uang", ["uan"]))
        }
        if enEng {
            g.append(("eng", ["en"]))
            g.append(("feng", ["fen"]))
        }
        if fenFeng {
            g.append(("feng", ["fen"]))
        }
        if inIng {
            g.append(("ing", ["in"]))
        }
        if nL {
            g.append(("n", ["l"]))
        }
        // 长串优先
        return g.sorted { $0.0.count > $1.0.count }
    }
}

// MARK: - 归一化器

public enum FuzzyPinyin {

    /// 老的固定规则组，保留给需要的调用方
    public static let groups: [[String]] = [
        ["zh", "z"], ["ch", "c"], ["sh", "s"],
        ["n", "l"], ["f", "h"], ["r", "l"],
        ["an", "ang"], ["en", "eng"], ["in", "ing"],
        ["ian", "iang"], ["uan", "uang"],
    ]

    /// 用指定规则集归一化拼音
    /// - Parameters:
    ///   - pinyin: "zhong"
    ///   - rules: 当前启用的规则
    /// - Returns: 归一化后的串；规则全关时原样返回
    public static func normalize(_ pinyin: String, rules: FuzzyRuleSet) -> String {
        guard rules.isActive else { return pinyin.lowercased() }
        var s = pinyin.lowercased()
        for (canonical, variants) in rules.substitutionGroups {
            for v in variants {
                s = s.replacingOccurrences(of: v, with: canonical)
            }
        }
        return s
    }

    /// 兼容旧签名：全开规则
    public static func normalize(_ pinyin: String) -> String {
        return normalize(pinyin, rules: .all)
    }

    /// 判断两个拼音在给定规则下是否等价
    public static func equivalent(_ a: String, _ b: String, rules: FuzzyRuleSet) -> Bool {
        return normalize(a, rules: rules) == normalize(b, rules: rules)
    }

    public static func equivalent(_ a: String, _ b: String) -> Bool {
        return equivalent(a, b, rules: .all)
    }

    /// 给一组拼音生成所有模糊变体（用于扩展词库索引）
    public static func variants(of pinyin: String, rules: FuzzyRuleSet) -> Set<String> {
        var result: Set<String> = [pinyin]
        guard rules.isActive else { return result }
        for (canonical, variants) in rules.substitutionGroups {
            guard pinyin.contains(canonical) else { continue }
            for v in variants {
                result.insert(pinyin.replacingOccurrences(of: canonical, with: v))
            }
        }
        return result
    }

    public static func variants(of pinyin: String) -> Set<String> {
        return variants(of: pinyin, rules: .all)
    }
}

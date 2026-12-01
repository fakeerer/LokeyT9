//
//  FuzzyPinyin.swift
//  LokeyT9 Keyboard
//
//  模糊音支持。
//  南方口音常见混淆：zh/z、ch/c、sh/s、n/l、an/ang、en/eng、in/ing、f/h、r/l
//  开启后，输入 "zong"（按 9 6 6 4）也能匹配到「中」。
//
//  实现方式：把用户的拼音串归一化成"模糊形式"，
//  词库里的拼音也做同样归一化，双方都用模糊形式建索引。
//

import Foundation

public enum FuzzyPinyin {

    /// 模糊规则组（每组的字母可以互相替换）
    public static let groups: [[String]] = [
        ["zh", "z"],
        ["ch", "c"],
        ["sh", "s"],
        ["n", "l"],
        ["f", "h"],
        ["r", "l"],
        ["an", "ang"],
        ["en", "eng"],
        ["in", "ing"],
        ["ian", "iang"],
        ["uan", "uang"],
    ]

    /// 把拼音归一化成模糊形式
    /// - Parameter pinyin: "zhong"
    /// - Returns: 归一化后的串，每组取第一个作为代表
    public static func normalize(_ pinyin: String) -> String {
        var s = pinyin.lowercased()
        // 按长度降序处理，避免 "zh" 先被 "z" 吃掉
        for group in groups.sorted(by: { $0[0].count > $1[0].count }) {
            let canonical = group[0]
            for variant in group.dropFirst() {
                s = s.replacingOccurrences(of: variant, with: canonical)
            }
        }
        return s
    }

    /// 判断两个拼音在模糊规则下是否等价
    public static func equivalent(_ a: String, _ b: String) -> Bool {
        return normalize(a) == normalize(b)
    }

    /// 给一组拼音生成所有模糊变体（用于扩展词库索引）
    /// - Parameter pinyin: "zhong"
    /// - Returns: ["zhong", "zong"]
    public static func variants(of pinyin: String) -> Set<String> {
        var result: Set<String> = [pinyin]
        for group in groups {
            let canonical = group[0]
            guard pinyin.contains(canonical) else { continue }
            for variant in group.dropFirst() {
                result.insert(pinyin.replacingOccurrences(of: canonical, with: variant))
            }
        }
        return result
    }
}

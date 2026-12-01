//
//  PinyinSegmenter.swift
//  LokeyT9 Keyboard
//
//  把连续的九键数字序列切成若干合法拼音音节。
//  例：94664 → ["zhong"]，也保留 ["zhi","ng"] 之类的解释供后续查词。
//
//  这是九键输入的核心难点：同一个数字串有多种切法，
//  需要按"音节长度从长到短"生成所有可行组合，再交给词库打分。
//

import Foundation

/// 一种切分方案
public struct SegmentOption {
    /// 每个音节（最后一个可能是未完成的前缀）
    public let syllables: [String]
    /// 是否所有音节都是完整合法音节
    public let allComplete: Bool

    public init(syllables: [String], allComplete: Bool) {
        self.syllables = syllables
        self.allComplete = allComplete
    }

    /// 拼接成全拼串（用于查词）
    public var fullPinyin: String { syllables.joined() }
}

public enum PinyinSegmenter {

    /// 单次输入最多解析的音节数（防止爆炸）
    private static let maxSyllables = 6

    /// 生成所有可行的音节切分
    /// - Parameter keys: 用户按下的数字串，例如 "94664"
    /// - Returns: 按"完整音节数优先、音节长度优先"排序的方案列表
    public static func segment(keys: String) -> [SegmentOption] {
        let digits = Array(keys)
        var results: [SegmentOption] = []

        // DFS 回溯
        func walk(_ index: Int, _ acc: [String], _ allComplete: Bool) {
            if acc.count > maxSyllables { return }

            if index == digits.count {
                results.append(SegmentOption(syllables: acc, allComplete: allComplete))
                return
            }

            // 尝试从当前位置匹配长度为 1...6 的音节
            // 拼音最长音节是 "zhuang"/"chuang"（6 个字母）
            var foundAny = false
            for len in stride(from: min(6, digits.count - index), through: 1, by: -1) {
                let sub = String(digits[index..<(index + len)])
                let cands = PinyinTable.syllables(matchingKeys: sub)
                for syl in cands {
                    foundAny = true
                    walk(index + len, acc + [syl], allComplete)
                }
            }

            // 如果一个完整音节都匹配不上，把剩余部分当作未完成前缀
            if !foundAny {
                let rest = String(digits[index...])
                // 取最长的可能前缀
                let prefixCands = PinyinTable.syllablesWithPrefix(keys: rest)
                if let best = prefixCands.max(by: { $0.count < $1.count }) {
                    results.append(SegmentOption(syllables: acc + [best], allComplete: false))
                } else {
                    // 完全无法匹配（例如用户按了无意义组合）
                    results.append(SegmentOption(syllables: acc, allComplete: false))
                }
            }
        }

        walk(0, [], true)

        // 排序：完整音节多的优先；总长度长的优先
        results.sort { a, b in
            if a.allComplete != b.allComplete { return a.allComplete }
            if a.syllables.count != b.syllables.count { return a.syllables.count > b.syllables.count }
            return a.fullPinyin.count > b.fullPinyin.count
        }
        return results
    }

    /// 简化接口：只返回最可能的一个全拼串（用于快速查询）
    public static func bestFullPinyin(keys: String) -> String? {
        guard let first = segment(keys: keys).first else { return nil }
        return first.allComplete ? first.fullPinyin : nil
    }

    /// 判断当前输入是否是"完整可上屏"的拼音串
    public static func isComplete(keys: String) -> Bool {
        return segment(keys: keys).contains { $0.allComplete && $0.syllables.count > 0 }
    }
}

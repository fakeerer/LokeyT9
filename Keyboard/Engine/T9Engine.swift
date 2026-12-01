//
//  T9Engine.swift
//  LokeyT9 Keyboard
//
//  输入引擎总入口。
//  负责：按键序列 → 候选列表，并维护当前输入状态。
//
//  流程：
//      用户按 "9" "4" "6" "6" "4"
//          ↓
//      keys = "94664"
//          ↓
//      PinyinSegmenter 切分 → ["zhong"]（完整）
//          ↓
//      Lexicon 按 keys 查 → [中国, 中, 种, 重, ...]
//          ↓
//      CandidateRanker 混合用户词频排序
//          ↓
//      返回候选列表
//

import Foundation

/// 候选词（带来源标记，用于 UI 区分）
public struct Candidate {
    public enum Source {
        case userLexicon   // 用户自造/高频
        case lexicon       // 基础词库
        case jianpin       // 简拼
        case ascii         // 英文/数字兜底
    }

    public let text: String
    public let pinyin: String
    public let source: Source
    public let score: Int

    public init(text: String, pinyin: String, source: Source, score: Int) {
        self.text = text
        self.pinyin = pinyin
        self.source = source
        self.score = score
    }
}

public final class T9Engine {

    private let lexicon: Lexicon
    private let userLexicon: UserLexicon
    private let settings: KeyboardSettings

    /// 当前输入的数字序列
    public private(set) var currentKeys: String = ""
    /// 当前选中的候选索引
    public private(set) var selectedIndex: Int = 0
    /// 最近一次算出的候选
    public private(set) var candidates: [Candidate] = []

    /// 每次候选变化时回调（UI 刷新候选栏）
    public var onCandidatesChanged: (() -> Void)?

    public init(lexicon: Lexicon, userLexicon: UserLexicon, settings: KeyboardSettings) {
        self.lexicon = lexicon
        self.userLexicon = userLexicon
        self.settings = settings
    }

    // MARK: - 输入操作

    /// 按下数字键
    public func input(digit: Character) {
        guard "123456789".contains(digit) else { return }
        if currentKeys.count >= 32 { return }   // 防止过长
        currentKeys.append(digit)
        selectedIndex = 0
        recompute()
    }

    /// 删除一位
    @discardableResult
    public func deleteBackward() -> Bool {
        guard !currentKeys.isEmpty else { return false }
        currentKeys.removeLast()
        selectedIndex = 0
        recompute()
        return true
    }

    /// 清空当前输入
    public func clear() {
        currentKeys = ""
        selectedIndex = 0
        candidates = []
        onCandidatesChanged?()
    }

    /// 选择候选，返回应上屏的文字
    public func selectCandidate(at index: Int) -> String? {
        guard index >= 0 && index < candidates.count else { return nil }
        let cand = candidates[index]
        userLexicon.boost(word: cand.text)
        // 上屏后清空输入
        let text = cand.text
        clear()
        return text
    }

    /// 选择第一个候选（空格键行为）
    public func commitFirstCandidate() -> String? {
        return selectCandidate(at: 0)
    }

    // MARK: - 候选计算

    private func recompute() {
        guard !currentKeys.isEmpty else {
            candidates = []
            onCandidatesChanged?()
            return
        }

        var pool: [Candidate] = []
        var seen = Set<String>()

        func add(_ text: String, _ pinyin: String, _ source: Candidate.Source, _ baseScore: Int) {
            guard !text.isEmpty, !seen.contains(text) else { return }
            seen.insert(text)
            let userWeight = userLexicon.weight(for: text)
            let score = baseScore + userWeight * 50_000
            pool.append(Candidate(text: text, pinyin: pinyin, source: source, score: score))
        }

        // 1. 用户词优先
        for w in userLexicon.userWords(matchingKeys: currentKeys) {
            add(w, "", .userLexicon, 1_000_000)
        }

        // 2. 精确全拼匹配
        let segs = PinyinSegmenter.segment(keys: currentKeys)
        for seg in segs where seg.allComplete {
            for entry in lexicon.lookup(keys: T9Map.keys(for: seg.fullPinyin)) {
                add(entry.word, entry.pinyin, .lexicon, entry.baseFreq)
            }
        }

        // 3. 按键直接匹配（词库按 keys 建过索引，最快）
        for entry in lexicon.lookup(keys: currentKeys) {
            add(entry.word, entry.pinyin, .lexicon, entry.baseFreq)
        }

        // 4. 前缀匹配（输入未完整时给出预测）
        if pool.count < 20 {
            for entry in lexicon.lookupPrefix(keys: currentKeys).prefix(40) {
                add(entry.word, entry.pinyin, .lexicon, entry.baseFreq / 4)
            }
        }

        // 5. 简拼匹配（当输入较短时启用）
        if currentKeys.count <= 4 && settings.enableJianpin {
            let jpLetters = decodeKeysToLetters(currentKeys)
            for entry in lexicon.lookupJianpin(jpLetters).prefix(20) {
                add(entry.word, entry.pinyin, .jianpin, entry.baseFreq / 8)
            }
        }

        // 6. 兜底：把数字原样作为候选（方便输入数字）
        add(currentKeys, "", .ascii, 1)

        // 排序
        pool.sort { $0.score > $1.score }

        // 限制数量
        candidates = Array(pool.prefix(settings.maxCandidates))
        selectedIndex = min(selectedIndex, max(0, candidates.count - 1))
        onCandidatesChanged?()
    }

    /// 把数字串粗略还原成字母串（仅用于简拼查询，取每个数字的首字母）
    private func decodeKeysToLetters(_ keys: String) -> String {
        var out = ""
        for d in keys {
            if let letters = T9Map.digitToLetters[d], let first = letters.first {
                out.append(first)
            }
        }
        return out
    }
}

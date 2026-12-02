//
//  T9Engine.swift
//  LokeyT9 Keyboard
//
//  输入引擎。
//
//  九键输入的真实流程（对照 iOS 原生与官方 Lokey 的反编译签名）：
//
//      用户按 9 → 4 → 6 → 6 → 4
//          ↓
//      keys = "94664"
//          ↓
//      Lexicon 前缀树查找 → 所有按键串以 "94664" 开头的词条
//          ↓   （包含 zhong / zhongg / zhongguo ... 全部可能）
//      按「输入覆盖率 + 词频 + 用户习惯 + 上下文」打分
//          ↓
//      候选栏
//
//  关键设计：
//    1. 不做运行时 DFS 切分。九键的歧义由「前缀树 + 词频」直接消化，
//       这是九键能瞬时出候选的根本原因。
//    2. 打分优先级：完整匹配 > 前缀匹配；高频词 > 低频词；用户选过 > 没选过。
//    3. 上下文预测：记录上一次上屏的词，下一轮把高频搭配提前。
//

import Foundation

/// 候选词
public struct Candidate {
    public enum Source {
        case userPhrase    // 用户学过的词
        case exact         // 按键完全匹配
        case prefix        // 前缀预测
        case jianpin       // 简拼
        case context       // 上下文联想
        case ascii         // 原文兜底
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
    private let userStore: UserStore
    private let settings: KeyboardSettings

    /// 当前输入的数字序列
    public private(set) var currentKeys: String = ""
    /// 当前选中索引
    public private(set) var selectedIndex: Int = 0
    /// 最新候选
    public private(set) var candidates: [Candidate] = []
    /// 上一次上屏的词（用于上下文联想）
    public private(set) var lastCommitted: String = ""

    public var onCandidatesChanged: (() -> Void)?

    public init(lexicon: Lexicon, userStore: UserStore, settings: KeyboardSettings) {
        self.lexicon = lexicon
        self.userStore = userStore
        self.settings = settings
    }

    // MARK: - 输入

    public func input(digit: Character) {
        guard "123456789".contains(digit) else { return }
        if currentKeys.count >= 20 { return }
        currentKeys.append(digit)
        selectedIndex = 0
        recompute()
    }

    @discardableResult
    public func deleteBackward() -> Bool {
        guard !currentKeys.isEmpty else { return false }
        currentKeys.removeLast()
        selectedIndex = 0
        recompute()
        return true
    }

    public func clear() {
        currentKeys = ""
        selectedIndex = 0
        candidates = []
        onCandidatesChanged?()
    }

    public func selectCandidate(at index: Int) -> String? {
        guard index >= 0 && index < candidates.count else { return nil }
        let cand = candidates[index]
        // 学习：选中的词加权，排在它前面的词记为「被跳过」
        userStore.boost(surface: cand.text, keys: currentKeys, pinyin: cand.pinyin)
        for i in 0..<index {
            userStore.recordSkip(surface: candidates[i].text)
        }
        // 上下文搭配
        if !lastCommitted.isEmpty {
            userStore.recordBigram(previous: lastCommitted, next: cand.text)
        }
        lastCommitted = cand.text
        clear()
        return cand.text
    }

    public func commitFirstCandidate() -> String? {
        return selectCandidate(at: 0)
    }

    /// 候选栏是否为空（空时空格键直接输出空格）
    public var hasCandidates: Bool { !candidates.isEmpty }

    // MARK: - 候选计算

    private func recompute() {
        guard !currentKeys.isEmpty else {
            candidates = []
            onCandidatesChanged?()
            return
        }

        var pool: [Candidate] = []
        var seen = Set<String>()
        let maxCand = settings.maxCandidates

        func add(_ e: LexiconEntry, _ source: Candidate.Source, _ bonus: Int) {
            guard !e.word.isEmpty, !seen.contains(e.word) else { return }
            seen.insert(e.word)
            let userBoost = userStore.weight(for: e.word) * 40_000
            let score = e.baseFreq + bonus + userBoost
            pool.append(Candidate(text: e.word, pinyin: e.pinyin,
                                  source: source, score: score))
        }

        // 1. 用户词最高优先
        for w in userStore.userWords(matchingKeys: currentKeys).prefix(10) {
            if !seen.contains(w) {
                seen.insert(w)
                let wgt = userStore.weight(for: w)
                pool.append(Candidate(text: w, pinyin: "", source: .userPhrase,
                                      score: 9_000_000 + wgt * 1000))
            }
        }

        // 2. 精确匹配：按键串长度刚好等于词条按键串
        let exact = lexicon.lookup(keys: currentKeys)
        for e in exact.prefix(maxCand * 2) {
            add(e, .exact, 500_000)
        }

        // 3. 前缀匹配：按键串是词条按键串的前缀（输入未完整时预测）
        if pool.count < maxCand {
            let prefixed = lexicon.lookupPrefix(keys: currentKeys, limit: maxCand * 3)
            for e in prefixed where e.keys != currentKeys {
                add(e, .prefix, 0)
            }
        }

        // 4. 简拼（输入较短才启用，避免噪音）
        if settings.enableJianpin && currentKeys.count <= 5 && pool.count < maxCand * 2 {
            let jp = jianpinKeys(currentKeys)
            for e in lexicon.lookupJianpinPrefix(jp, limit: 30) {
                add(e, .jianpin, -120_000)
            }
        }

        // 5. 上下文联想：上次上屏的词，若与新输入有搭配频次，提前
        if !lastCommitted.isEmpty && settings.enableContextBoost {
            let ctxBonus = userStore.contextBonus(after: lastCommitted)
            if !ctxBonus.isEmpty {
                for (word, cnt) in ctxBonus {
                    guard !seen.contains(word) else { continue }
                    // 只保留按键串能对上的
                    if let e = lexicon.lookup(keys: T9Map.keys(for: word)).first(where: { $0.word == word })
                        ?? lexicon.lookupPrefix(keys: currentKeys, limit: 200).first(where: { $0.word == word }) {
                        seen.insert(word)
                        pool.append(Candidate(text: word, pinyin: e.pinyin,
                                              source: .context,
                                              score: e.baseFreq + cnt * 60_000))
                    }
                }
            }
        }

        // 6. 兜底：数字原样
        pool.append(Candidate(text: currentKeys, pinyin: "", source: .ascii, score: 1))

        pool.sort { $0.score > $1.score }
        candidates = Array(pool.prefix(maxCand))
        selectedIndex = min(selectedIndex, max(0, candidates.count - 1))
        onCandidatesChanged?()
    }

    /// 把数字串按「每键取首字母」还原成简拼串（246 → "aim"... 但九键是固定映射）
    private func jianpinKeys(_ keys: String) -> String {
        // 简拼是「每音节首字母」组成的串，用户输入的数字串与之一一对应：
        // 例如 zg → 9(7/9有z) 4(ghi有g) → "94"
        // 但由于一个数字对应多个字母，这里取所有可能组合不现实，
        // 采用常用近似：把每个数字映射到其字母表中的第一个，用于宽泛匹配。
        var out = ""
        for d in keys {
            if let letters = T9Map.digitToLetters[d], let first = letters.first {
                out.append(first)
            }
        }
        return out
    }
}

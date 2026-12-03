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
//    2. 打分优先级：用户改过的词组 > 用户选过 > 完整匹配 > 前缀匹配 > 简拼
//    3. 上下文预测：记录上一次上屏的词，下一轮把高频搭配提前。
//
//  功能接入点：
//    · 中英混输（1）      → EnglishCandidates，条目排在中文之后
//    · 九键简拼（2）      → 简拼前缀查询，覆盖到音节边界
//    · 长句顺畅（3）      → 多音节前缀组合 + 上下文加权
//    · 表情联想（4）      → 上屏后 EmojiPredictor 出候选
//    · 模糊音可选（9）    → FuzzyRuleSet 逐项开关
//    · 日期时间（10）     → DateTimeCandidates 触发码
//    · 词组记忆（11）     → UserStore.healedWords 置顶
//

import Foundation

/// 候选词
public struct Candidate {
    public enum Source {
        case healed        // 用户改写过的词组（功能 11）
        case userPhrase    // 用户学过的词
        case exact         // 按键完全匹配
        case prefix        // 前缀预测
        case jianpin       // 简拼
        case context       // 上下文联想
        case sentence      // 长句预测（功能 3）
        case datetime      // 日期时间（功能 10）
        case english       // 英文（功能 1）
        case emoji         // 表情（功能 4）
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

    /// 是否为非中文候选（用于在候选栏分区显示）
    public var isSpecial: Bool {
        switch source {
        case .english, .emoji, .datetime, .ascii: return true
        default: return false
        }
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
        if currentKeys.count >= 24 { return }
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

    /// 当前输入串（原始数字）
    public var rawKeys: String { currentKeys }

    /// 词库在后台加载完成后，重算当前候选
    public func refreshCandidates() {
        guard !currentKeys.isEmpty else { return }
        recompute()
    }

    /// 上屏后重新算一批「后续候选」（表情联想用）
    public func predictAfterCommit(_ word: String) -> [Candidate] {
        guard settings.enableEmojiPredict else { return [] }
        let emojis = EmojiPredictor.shared.suggest(for: word,
                                                   limit: settings.emojiSuggestionCount)
        var out: [Candidate] = []
        for (i, e) in emojis.enumerated() {
            out.append(Candidate(text: e, pinyin: "", source: .emoji,
                                 score: 100_000 - i * 1000))
        }
        return out
    }

    /// 直接把一批候选设为当前候选（表情联想、后续词用）
    public func showCandidates(_ list: [Candidate]) {
        candidates = list
        selectedIndex = 0
        onCandidatesChanged?()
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
        let maxCand = settings.maxCandidates
        let rules = settings.fuzzyRuleSet

        func add(_ word: String, _ pinyin: String, _ source: Candidate.Source, _ score: Int) {
            guard !word.isEmpty, !seen.contains(word) else { return }
            seen.insert(word)
            pool.append(Candidate(text: word, pinyin: pinyin, source: source, score: score))
        }

        func add(_ e: LexiconEntry, _ source: Candidate.Source, _ bonus: Int) {
            let userBoost = userStore.weight(for: e.word) * 40_000
            add(e.word, e.pinyin, source, e.baseFreq + bonus + userBoost)
        }

        // ── 0. 功能 11：用户改写过的词组最优先 ──────────────────────
        for (healed, cnt) in userStore.healedWords(forKeys: currentKeys) {
            add(healed, "", .healed, 12_000_000 + cnt * 200_000)
        }

        // ── 1. 功能 10：日期时间触发码 ─────────────────────────────
        if settings.enableDateTimeCandidates,
           let dt = DateTimeCandidates.candidates(for: decodedLetters(currentKeys),
                                                  preset: settings.dateFormatPreset) {
            for (i, s) in dt.enumerated() {
                add(s, "", .datetime, 8_000_000 - i * 10_000)
            }
        }

        // ── 2. 用户词 ─────────────────────────────────────────────
        for w in userStore.userWords(matchingKeys: currentKeys).prefix(10) {
            let wgt = userStore.weight(for: w)
            add(w, "", .userPhrase, 9_000_000 + wgt * 1000)
        }

        // ── 3. 精确匹配 ───────────────────────────────────────────
        let exact = lexicon.lookup(keys: currentKeys)
        for e in exact.prefix(maxCand * 2) {
            add(e, .exact, 500_000)
        }

        // ── 4. 前缀匹配 ───────────────────────────────────────────
        if pool.count < maxCand {
            let prefixed = lexicon.lookupPrefix(keys: currentKeys, limit: maxCand * 3)
            for e in prefixed where e.keys != currentKeys {
                add(e, .prefix, 0)
            }
        }

        // ── 5. 功能 2 + 9：简拼 + 模糊音 ──────────────────────────
        if settings.enableJianpin && currentKeys.count <= 6 && pool.count < maxCand * 2 {
            let jp = jianpinKeys(currentKeys)
            for e in lexicon.lookupJianpinPrefix(jp, limit: 30) {
                add(e, .jianpin, -120_000)
            }
        }

        if rules.isActive {
            collectFuzzyCandidates(into: &pool, seen: &seen, rules: rules, limit: 20)
        }

        // ── 6. 功能 3：长句预测（上下文后继 + 多音节组合） ─────────
        if settings.enableSentencePredict && settings.enableContextBoost && !lastCommitted.isEmpty {
            let ctxBonus = userStore.contextBonus(after: lastCommitted)
            if !ctxBonus.isEmpty {
                for (word, cnt) in ctxBonus where !seen.contains(word) {
                    if let e = lexicon.lookup(keys: T9Map.keys(for: word)).first(where: { $0.word == word })
                        ?? lexicon.lookupPrefix(keys: currentKeys, limit: 200).first(where: { $0.word == word }) {
                        add(e.word, e.pinyin, .context, e.baseFreq + cnt * 60_000)
                    }
                }
            }
            collectSentenceContinuations(into: &pool, seen: &seen)
        }

        // ── 7. 功能 1：英文候选（排在中文之后） ────────────────────
        if settings.enableMixedInput {
            let en = EnglishCandidates.shared.candidates(forKeys: currentKeys,
                                                         limit: 4,
                                                         caseMode: settings.englishCaseMode)
            for (i, w) in en.enumerated() {
                add(w, "", .english, -400_000 - i * 1000)
            }
        }

        // ── 8. 兜底：数字原样 ─────────────────────────────────────
        add(currentKeys, "", .ascii, -900_000)

        pool.sort { $0.score > $1.score }
        candidates = Array(pool.prefix(maxCand))
        selectedIndex = min(selectedIndex, max(0, candidates.count - 1))
        onCandidatesChanged?()
    }

    // MARK: - 功能 9：模糊音候选

    /// 用模糊规则去查词库。
    ///
    /// 思路：把数字串展开成所有可能的字母组合（每键 3-4 个字母），
    /// 对每个组合用「模糊归一化后的拼音」去比对词库里的拼音。
    /// 组合数会爆炸，所以限制在 256 种以内，且只在输入较短时启用。
    private func collectFuzzyCandidates(into pool: inout [Candidate],
                                        seen: inout Set<String>,
                                        rules: FuzzyRuleSet,
                                        limit: Int) {
        guard currentKeys.count <= 8 else { return }

        // 把数字串展开成字母组合（上限 256 种）
        var combos: [String] = [""]
        for d in currentKeys {
            guard let letters = T9Map.digitToLetters[d] else { return }
            var next: [String] = []
            for prefix in combos {
                for l in letters {
                    next.append(prefix + String(l))
                    if next.count >= 256 { break }
                }
                if next.count >= 256 { break }
            }
            combos = next
        }

        // 每个组合归一化后，用「归一化前缀」去查词库
        // 做法：拿当前按键串的前缀查询结果，比对它们的模糊形式
        let candidatesFromLexicon = lexicon.lookupPrefix(keys: currentKeys, limit: 400)
        guard !candidatesFromLexicon.isEmpty else { return }

        var added = 0
        for e in candidatesFromLexicon {
            guard added < limit else { break }
            guard !seen.contains(e.word) else { continue }

            // e.pinyin 可能是 "zhong guo"，取第一个音节比较
            let firstSyl = e.pinyin.split(separator: " ").first.map(String.init) ?? e.pinyin
            let normPinyin = FuzzyPinyin.normalize(firstSyl, rules: rules)

            for combo in combos {
                let normCombo = FuzzyPinyin.normalize(combo, rules: rules)
                // 归一化后互为前缀 → 命中
                guard normPinyin.hasPrefix(normCombo) || normCombo.hasPrefix(normPinyin) else { continue }
                // 原样就匹配的不算模糊音收益，跳过（已被前面步骤收录）
                guard !e.pinyin.hasPrefix(combo) else { break }

                seen.insert(e.word)
                pool.append(Candidate(text: e.word, pinyin: e.pinyin,
                                      source: .prefix,
                                      score: e.baseFreq - 200_000))
                added += 1
                break
            }
        }
    }

    // MARK: - 功能 3：长句预测

    /// 把输入串按「两音节 + 剩余」尝试，给出更长的组合候选。
    /// 例如 9466 4644 → 中国 + 人民 → 中国人民
    private func collectSentenceContinuations(into pool: inout [Candidate],
                                              seen: inout Set<String>) {
        guard currentKeys.count >= 4 else { return }

        // 找到所有可能的两段切分点
        for cut in 2...(currentKeys.count - 2) {
            let headKeys = String(currentKeys.prefix(cut))
            let tailKeys = String(currentKeys.suffix(currentKeys.count - cut))

            let heads = lexicon.lookup(keys: headKeys).prefix(3)
            guard !heads.isEmpty else { continue }
            let tails = lexicon.lookup(keys: tailKeys).prefix(3)
            guard !tails.isEmpty else { continue }

            for h in heads {
                for t in tails {
                    let joined = h.word + t.word
                    guard !seen.contains(joined), joined.count <= 8 else { continue }
                    // 组合词的分数：两个词的平均词频，再打折
                    let score = (h.baseFreq + t.baseFreq) / 2 - 300_000
                    // 如果用户之前选过这个组合，提升
                    let boost = userStore.weight(for: joined) * 40_000
                    seen.insert(joined)
                    pool.append(Candidate(text: joined,
                                          pinyin: h.pinyin + " " + t.pinyin,
                                          source: .sentence,
                                          score: score + boost))
                }
            }
        }
    }

    // MARK: - 工具

    /// 数字串 → 最可能的字母串（用于日期触发码识别）
    private func decodedLetters(_ keys: String) -> String {
        if let best = PinyinSegmenter.bestFullPinyin(keys: keys) {
            return best
        }
        var out = ""
        for d in keys {
            if let first = T9Map.digitToLetters[d]?.first {
                out.append(first)
            }
        }
        return out
    }

    /// 把数字串按「每键取首字母」还原成简拼串
    private func jianpinKeys(_ keys: String) -> String {
        var out = ""
        for d in keys {
            if let letters = T9Map.digitToLetters[d], let first = letters.first {
                out.append(first)
            }
        }
        return out
    }
}

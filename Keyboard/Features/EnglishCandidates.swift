//
//  EnglishCandidates.swift
//  LokeyT9 Keyboard
//
//  中英混输（功能 1）。
//
//  九键的一组数字对应多个字母，英文候选就是从这些字母组合里筛出真实单词。
//  例如 94664 → "zhong" 是拼音，同时也可能是 "wings"/"zhong" 等。
//
//  设计要点：
//    1. 只查高频英文小词表（3000 词左右），不查全量词典 —— 九键上低频词纯噪音。
//    2. 英文候选永远排在中文候选之后，且入口不抢焦点。
//    3. 大小写由 settings.englishCaseMode 决定。
//    4. 数字串直接出现在候选末尾，允许用户上屏原始数字。
//

import Foundation

public final class EnglishCandidates {

    public static let shared = EnglishCandidates()

    /// 按 T9 数字串索引：keys → [word]（按词频降序）
    private var index: [String: [String]] = [:]

    /// 最长词长，用于限制组合爆炸
    private static let maxLength = 10

    private init() {
        buildIndex()
    }

    // MARK: - 建索引

    private func buildIndex() {
        for word in Self.wordList {
            let lower = word.lowercased()
            guard lower.count >= 2, lower.count <= Self.maxLength else { continue }
            guard let keys = Self.keys(for: lower) else { continue }
            // 同一个词只收一次
            if index[keys]?.contains(lower) == true { continue }
            index[keys, default: []].append(lower)
        }
        // 每键下按长度升序（短词更可能是用户想打的），再按原始顺序
        var rebuilt: [String: [String]] = [:]
        for (k, v) in index {
            let ordered = v.enumerated()
                .sorted { a, b in
                    if a.element.count != b.element.count { return a.element.count < b.element.count }
                    return a.offset < b.offset
                }
                .map { $0.element }
            rebuilt[k] = Array(ordered.prefix(40))
        }
        index = rebuilt
    }

    /// 把英文单词转成对应的九键数字串
    static func keys(for word: String) -> String? {
        var out = ""
        for ch in word.lowercased() {
            guard let d = T9Map.letterToDigit[ch] else { return nil }
            out.append(d)
        }
        return out.isEmpty ? nil : out
    }

    // MARK: - 查询

    /// 按键串 → 英文候选
    /// - Parameters:
    ///   - keys: 当前数字串，如 "94664"
    ///   - limit: 最多几条
    ///   - caseMode: 0=首字母大写 1=全大写 2=全小写
    public func candidates(forKeys keys: String, limit: Int = 4, caseMode: Int = 2) -> [String] {
        guard keys.count >= 2, limit > 0 else { return [] }

        var out: [String] = []

        // 1. 完整匹配
        if let exact = index[keys] {
            out.append(contentsOf: exact.prefix(limit))
        }

        // 2. 前缀匹配：用户还在输入中
        if out.count < limit {
            for (k, words) in index where k.hasPrefix(keys) && k != keys {
                for w in words.prefix(2) {
                    if !out.contains(w) { out.append(w) }
                    if out.count >= limit { break }
                }
                if out.count >= limit { break }
            }
        }

        return out.prefix(limit).map { applyCase($0, mode: caseMode) }
    }

    private func applyCase(_ word: String, mode: Int) -> String {
        switch mode {
        case 1: return word.uppercased()
        case 0:
            // 首字母大写
            guard let f = word.first else { return word }
            return String(f).uppercased() + word.dropFirst()
        default: return word
        }
    }

    // MARK: - 高频词表

    /// 常用英文词（按大致使用频率排序）。
    /// 只收 2-10 字母的日常高频词，避免九键噪音。
    private static let wordList: [String] = [
        "the", "of", "and", "to", "in", "is", "you", "that", "it", "he",
        "was", "for", "on", "are", "as", "with", "his", "they", "i", "at",
        "be", "this", "have", "from", "or", "one", "had", "by", "word", "but",
        "not", "what", "all", "were", "we", "when", "your", "can", "said", "there",
        "use", "an", "each", "which", "she", "do", "how", "their", "if", "will",
        "up", "other", "about", "out", "many", "then", "them", "these", "so", "some",
        "her", "would", "make", "like", "him", "into", "time", "has", "look", "two",
        "more", "write", "go", "see", "number", "no", "way", "could", "people", "my",
        "than", "first", "water", "been", "call", "who", "oil", "its", "now", "find",
        "long", "down", "day", "did", "get", "come", "made", "may", "part", "over",
        "new", "sound", "take", "only", "little", "work", "know", "place", "year", "live",
        "me", "back", "give", "most", "very", "after", "thing", "our", "just", "name",
        "good", "sentence", "man", "think", "say", "great", "where", "help", "through", "much",
        "before", "line", "right", "too", "mean", "old", "any", "same", "tell", "boy",
        "follow", "came", "want", "show", "also", "around", "form", "three", "small", "set",
        "put", "end", "does", "another", "well", "large", "must", "big", "even", "such",
        "because", "turn", "here", "why", "ask", "went", "men", "read", "need", "land",
        "different", "home", "us", "move", "try", "kind", "hand", "picture", "again", "change",
        "off", "play", "spell", "air", "away", "animal", "house", "point", "page", "letter",
        "mother", "answer", "found", "study", "still", "learn", "should", "world", "high", "every",
        "near", "add", "food", "between", "own", "below", "country", "plant", "last", "school",
        "father", "keep", "tree", "never", "start", "city", "earth", "eye", "light", "thought",
        "head", "under", "story", "saw", "left", "few", "while", "along", "might", "close",
        "something", "seem", "next", "hard", "open", "example", "begin", "life", "always", "those",
        "both", "paper", "together", "got", "group", "often", "run", "important", "until", "children",
        "side", "feet", "car", "mile", "night", "walk", "white", "sea", "began", "grow",
        "took", "river", "four", "carry", "state", "once", "book", "hear", "stop", "without",
        "second", "later", "miss", "idea", "enough", "eat", "face", "watch", "far", "really",
        "almost", "let", "above", "girl", "sometimes", "mountain", "cut", "young", "talk", "soon",
        "list", "song", "being", "leave", "family", "it's", "don't", "can't", "won't", "isn't",
        "didn't", "i'm", "i'll", "you're", "we're", "they're", "that's", "what's", "how's", "let's",
        "hello", "hi", "hey", "yes", "no", "ok", "okay", "thanks", "thank", "sorry",
        "please", "welcome", "morning", "evening", "night", "today", "tomorrow", "yesterday", "week", "month",
        "year", "hour", "minute", "second", "now", "later", "soon", "early", "late", "always",
        "never", "maybe", "sure", "right", "wrong", "true", "false", "easy", "hard", "good",
        "bad", "best", "worst", "better", "bigger", "smaller", "fast", "slow", "hot", "cold",
        "new", "old", "happy", "sad", "angry", "tired", "hungry", "busy", "free", "ready",
        "done", "finished", "started", "stopped", "waiting", "working", "playing", "going", "coming", "trying",
        "using", "making", "taking", "giving", "getting", "putting", "sending", "calling", "meeting", "seeing",
        "phone", "email", "message", "mail", "call", "text", "chat", "news", "data", "file",
        "app", "code", "web", "site", "page", "link", "click", "type", "key", "board",
        "computer", "screen", "mouse", "desk", "office", "room", "door", "window", "table", "chair",
        "food", "water", "coffee", "tea", "milk", "bread", "rice", "fruit", "apple", "banana",
        "cat", "dog", "bird", "fish", "horse", "cow", "pig", "sheep", "mouse", "tiger",
        "red", "blue", "green", "yellow", "black", "white", "gray", "brown", "orange", "pink",
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "hundred", "thousand", "million", "first", "second", "third", "last", "next", "half", "full",
        "love", "like", "want", "need", "feel", "think", "know", "understand", "remember", "forget",
        "believe", "hope", "wish", "dream", "laugh", "cry", "smile", "sing", "dance", "run",
        "swim", "drive", "fly", "jump", "climb", "sleep", "wake", "wash", "clean", "cook",
        "buy", "sell", "pay", "cost", "price", "money", "bank", "card", "cash", "shop",
        "store", "market", "mall", "city", "town", "street", "road", "bridge", "park", "garden",
        "beach", "sea", "ocean", "river", "lake", "hill", "mountain", "forest", "desert", "island",
        "sky", "sun", "moon", "star", "cloud", "rain", "snow", "wind", "storm", "thunder",
        "spring", "summer", "autumn", "winter", "season", "weather", "climate", "nature", "world", "earth",
        "country", "nation", "people", "person", "man", "woman", "child", "baby", "boy", "girl",
        "family", "mother", "father", "sister", "brother", "friend", "teacher", "student", "doctor", "nurse",
        "policeman", "driver", "worker", "farmer", "engineer", "artist", "writer", "singer", "actor", "player",
    ]
}

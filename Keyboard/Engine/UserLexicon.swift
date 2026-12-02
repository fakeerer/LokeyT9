//
//  UserLexicon.swift
//  LokeyT9 Keyboard
//
//  用户词频学习。
//  每次用户从候选栏选词，就给这个词的权重 +1，
//  下次同样输入时它排得更前。权重存在 App Group 容器里，
//  宿主 App 和键盘扩展都能读写。
//
//  权重公式：
//      finalScore = baseFreq + userWeight * 50000
//  用户权重只加 5 万级别，不会彻底压过常用词，
//  但足以让「我自己常用的词」稳定排第一。
//

import Foundation

public final class UserLexicon {

    private struct Record: Codable {
        var word: String
        var weight: Int
        var lastUsed: TimeInterval
    }

    private var records: [String: Record] = [:]
    /// 上下文表，key 是前一个词，value 是 (后一个词 → 次数)
    private var contextTable: [String: [String: Int]] = [:]
    private let fileURL: URL
    private let contextURL: URL
    private let saveQueue = DispatchQueue(label: "lokey.t9.userlexicon", qos: .utility)

    /// 单个词最高权重（防止无限增长）
    private let maxWeight = 200
    /// 每个前词最多记多少个后继
    private let maxContextPerWord = 32

    public init(containerURL: URL?) {
        let base = containerURL ?? FileManager.default.temporaryDirectory
        self.fileURL = base.appendingPathComponent("user_lexicon.json")
        self.contextURL = base.appendingPathComponent("user_context.json")
        loadFromDisk()
        loadContext()
    }

    /// 给某个词加权
    public func boost(word: String, amount: Int = 1) {
        var rec = records[word] ?? Record(word: word, weight: 0, lastUsed: 0)
        rec.weight = min(maxWeight, rec.weight + amount)
        rec.lastUsed = Date().timeIntervalSince1970
        records[word] = rec
        scheduleSave()
    }

    /// 降低权重（例如用户删除了自造词）
    public func penalize(word: String, amount: Int = 1) {
        guard var rec = records[word] else { return }
        rec.weight = max(0, rec.weight - amount)
        records[word] = rec
        scheduleSave()
    }

    /// 查询某个词的额外权重
    public func weight(for word: String) -> Int {
        return records[word]?.weight ?? 0
    }

    /// 用户自造词（用户输入过、但基础词库没有的组合）
    public func userWords(matchingKeys keys: String) -> [String] {
        return records.values
            .filter { $0.weight > 0 && T9Map.keys(for: $0.word) == keys }
            .sorted { $0.weight > $1.weight }
            .map { $0.word }
    }

    // MARK: - 上下文搭配

    /// 记录「previous 之后出现了 word」这一搭配
    public func recordContext(previous: String, next: String) {
        guard !previous.isEmpty, !next.isEmpty, previous != next else { return }
        var table = contextTable[previous] ?? [:]
        table[next, default: 0] += 1
        // 超过上限时，裁掉次数最少的
        if table.count > maxContextPerWord {
            let trimmed = table.sorted { $0.value > $1.value }.prefix(maxContextPerWord)
            table = Dictionary(uniqueKeysWithValues: trimmed)
        }
        contextTable[previous] = table
        scheduleSaveContext()
    }

    /// 查询：某个词之后最常跟哪些词
    public func contextBonus(after previous: String) -> [(String, Int)] {
        guard let table = contextTable[previous] else { return [] }
        return table.sorted { $0.value > $1.value }
            .prefix(8)
            .map { ($0.key, $0.value) }
    }

    /// 全部搭配（用于导出）
    public func allContextPairs() -> [(previous: String, next: String, count: Int)] {
        var out: [(String, String, Int)] = []
        for (prev, table) in contextTable {
            for (nxt, cnt) in table {
                out.append((prev, nxt, cnt))
            }
        }
        return out.sorted { $0.2 > $1.2 }
    }

    /// 全部用户词（用于导出/清理）
    public func allWords() -> [(word: String, weight: Int)] {
        return records.values
            .sorted { $0.weight > $1.weight }
            .map { ($0.word, $0.weight) }
    }

    public func clear() {
        records.removeAll()
        contextTable.removeAll()
        scheduleSave()
        scheduleSaveContext()
    }

    // MARK: - 持久化

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let decoded = try? JSONDecoder().decode([String: Record].self, from: data) else { return }
        records = decoded
    }

    private func loadContext() {
        guard let data = try? Data(contentsOf: contextURL) else { return }
        guard let decoded = try? JSONDecoder().decode([String: [String: Int]].self, from: data) else { return }
        contextTable = decoded
    }

    private func scheduleSave() {
        let snapshot = records
        let url = fileURL
        saveQueue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private func scheduleSaveContext() {
        let snapshot = contextTable
        let url = contextURL
        saveQueue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
}

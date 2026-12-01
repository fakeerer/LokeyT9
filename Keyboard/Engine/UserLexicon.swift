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
    private let fileURL: URL
    private let saveQueue = DispatchQueue(label: "lokey.t9.userlexicon", qos: .utility)

    /// 单个词最高权重（防止无限增长）
    private let maxWeight = 200

    public init(containerURL: URL?) {
        let base = containerURL ?? FileManager.default.temporaryDirectory
        self.fileURL = base.appendingPathComponent("user_lexicon.json")
        loadFromDisk()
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

    /// 全部用户词（用于导出/清理）
    public func allWords() -> [(word: String, weight: Int)] {
        return records.values
            .sorted { $0.weight > $1.weight }
            .map { ($0.word, $0.weight) }
    }

    public func clear() {
        records.removeAll()
        scheduleSave()
    }

    // MARK: - 持久化

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let decoded = try? JSONDecoder().decode([String: Record].self, from: data) else { return }
        records = decoded
    }

    private func scheduleSave() {
        let snapshot = records
        let url = fileURL
        saveQueue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
}

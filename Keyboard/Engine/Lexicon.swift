//
//  Lexicon.swift
//  LokeyT9 Keyboard
//
//  词库：SQLite 加载 + 内存中按「按键序列」建前缀树索引。
//
//  为什么用前缀树而不是哈希表：
//    九键输入时，用户每按一个数字，都需要「所有以此数字串为前缀的候选」。
//    哈希表只能精确匹配，前缀查询要 O(n) 遍历全部 key。
//    前缀树把前缀查询降到 O(前缀长度 + 命中数)。
//
//  数据结构：
//    TrieNode
//      ├─ children: [Character: TrieNode]   数字字符 '2'..'9'
//      └─ entries:  [LexiconEntry]          在此节点结束的词条（按词频降序）
//
//  查询 keys="946" 时：
//    从 root 沿 '9'→'4'→'6' 走，收集沿途所有节点的 entries 即为前缀命中，
//    按词频归并后返回。
//

import Foundation
import SQLite3

public struct LexiconEntry {
    public let word: String
    public let pinyin: String
    public let keys: String
    public let baseFreq: Int
    public let jianpin: String
    /// 音节数（用于判断输入是否覆盖完整拼音）
    public let sylCount: Int

    public init(word: String, pinyin: String, keys: String,
                baseFreq: Int, jianpin: String, sylCount: Int = 0) {
        self.word = word
        self.pinyin = pinyin
        self.keys = keys
        self.baseFreq = baseFreq
        self.jianpin = jianpin
        self.sylCount = sylCount
    }
}

/// 前缀树节点
private final class TrieNode {
    var children: [Character: TrieNode] = [:]
    /// 在此节点结束的词条，按 baseFreq 降序
    var entries: [LexiconEntry] = []
}

public final class Lexicon {

    private var root = TrieNode()
    /// 简拼 → 词条（首字母串，如 "zg" → 中国）
    private var byJianpin: [String: [LexiconEntry]] = [:]

    public private(set) var loaded = false
    public private(set) var entryCount = 0
    /// 按键串长度上限（用于限制内存）
    private let maxKeyLength = 24

    public init() {}

    /// 从另一个已加载完成的 Lexicon 接管数据。
    /// 用途：键盘扩展启动时先用内置小词库保证可用，
    /// 完整词库在后台线程加载完毕后再一次性换上，避免同步加载超时。
    public func adopt(from other: Lexicon) {
        self.root = other.root
        self.byJianpin = other.byJianpin
        self.entryCount = other.entryCount
        self.loaded = other.loaded
    }

    // MARK: - 加载

    /// 从 SQLite 文件加载
    public func load(databaseURL: URL) throws {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw LexiconError.openFailed
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT word, pinyin, keys, freq, jianpin, syl_count FROM entries"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw LexiconError.queryFailed
        }
        defer { sqlite3_finalize(stmt) }

        var buffer: [LexiconEntry] = []
        buffer.reserveCapacity(entryCount + 1024)

        while sqlite3_step(stmt) == SQLITE_ROW {
            let word = String(cString: sqlite3_column_text(stmt, 0))
            let pinyin = String(cString: sqlite3_column_text(stmt, 1))
            let keys = String(cString: sqlite3_column_text(stmt, 2))
            let freq = Int(sqlite3_column_int(stmt, 3))
            let jpPtr = sqlite3_column_text(stmt, 4)
            let jianpin = jpPtr != nil ? String(cString: jpPtr!) : ""
            let sylCount = Int(sqlite3_column_int(stmt, 5))

            let e = LexiconEntry(word: word, pinyin: pinyin, keys: keys,
                                 baseFreq: freq, jianpin: jianpin, sylCount: sylCount)
            buffer.append(e)
        }

        build(entries: buffer)
        loaded = true
    }

    /// 内存加载（内置词库 / 测试）
    public func load(entries: [LexiconEntry]) {
        build(entries: entries)
        loaded = true
    }

    /// 建索引。先按词频降序，再逐条插入，保证每个节点的 entries 天然有序。
    private func build(entries: [LexiconEntry]) {
        let sorted = entries.sorted { $0.baseFreq > $1.baseFreq }
        for e in sorted {
            insert(e)
            entryCount += 1
        }
    }

    private func insert(_ e: LexiconEntry) {
        guard !e.keys.isEmpty, e.keys.count <= maxKeyLength else { return }

        var node = root
        for ch in e.keys {
            if let next = node.children[ch] {
                node = next
            } else {
                let next = TrieNode()
                node.children[ch] = next
                node = next
            }
        }
        node.entries.append(e)

        if !e.jianpin.isEmpty {
            byJianpin[e.jianpin, default: []].append(e)
        }
    }

    // MARK: - 查询

    /// 精确按键匹配（keys 长度完全等于某词条的按键串）
    public func lookup(keys: String) -> [LexiconEntry] {
        guard let node = locate(keys) else { return [] }
        return node.entries
    }

    /// 前缀匹配：返回所有「按键串以 keys 开头」的词条，已按词频排序。
    /// - Parameter limit: 最多返回多少条
    public func lookupPrefix(keys: String, limit: Int = 100) -> [LexiconEntry] {
        guard !keys.isEmpty, let start = locate(keys) else { return [] }

        // 收集起始节点及其所有后代
        var out: [LexiconEntry] = []
        out.append(contentsOf: start.entries)

        var queue: [TrieNode] = Array(start.children.values)
        var head = 0
        while head < queue.count && out.count < limit * 4 {
            let n = queue[head]
            head += 1
            out.append(contentsOf: n.entries)
            if head > 4000 { break }   // 防止极端情况暴走
            queue.append(contentsOf: n.children.values)
        }

        if out.count > limit {
            out.sort { $0.baseFreq > $1.baseFreq }
            return Array(out.prefix(limit))
        }
        out.sort { $0.baseFreq > $1.baseFreq }
        return out
    }

    /// 简拼匹配（输入 "zg" 命中 "中国"）
    public func lookupJianpin(_ jp: String) -> [LexiconEntry] {
        return byJianpin[jp] ?? []
    }

    /// 简拼前缀匹配（输入 "z" 时给出所有 z* 开头的词）
    public func lookupJianpinPrefix(_ jp: String, limit: Int = 50) -> [LexiconEntry] {
        guard !jp.isEmpty else { return [] }
        var out: [LexiconEntry] = []
        for (k, v) in byJianpin where k.hasPrefix(jp) {
            out.append(contentsOf: v)
            if out.count > limit * 6 { break }
        }
        out.sort { $0.baseFreq > $1.baseFreq }
        return Array(out.prefix(limit))
    }

    /// 定位到 keys 对应的节点（沿途不存在返回 nil）
    private func locate(_ keys: String) -> TrieNode? {
        var node = root
        for ch in keys {
            guard let next = node.children[ch] else { return nil }
            node = next
        }
        return node
    }
}

public enum LexiconError: Error {
    case openFailed
    case queryFailed
}

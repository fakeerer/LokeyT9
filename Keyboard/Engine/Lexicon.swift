//
//  Lexicon.swift
//  LokeyT9 Keyboard
//
//  词库：SQLite 存储 + 内存前缀索引。
//
//  表结构：
//    CREATE TABLE entries (
//        id        INTEGER PRIMARY KEY,
//        word      TEXT NOT NULL,      -- "中国"
//        pinyin    TEXT NOT NULL,      -- "zhongguo"
//        keys      TEXT NOT NULL,      -- "94664486"  九键序列
//        freq      INTEGER NOT NULL,   -- 基础词频
//        jianpin   TEXT                -- "zg" 简拼
//    );
//    CREATE INDEX idx_keys ON entries(keys);
//
//  首次加载会把整个词库读进内存（约 5-10 万条，占用 10-20MB），
//  这样查询是 O(1) 哈希，不依赖 SQL 查询速度，键盘响应更快。
//

import Foundation
import SQLite3

public struct LexiconEntry {
    public let word: String
    public let pinyin: String
    public let keys: String
    public let baseFreq: Int
    public let jianpin: String

    public init(word: String, pinyin: String, keys: String, baseFreq: Int, jianpin: String) {
        self.word = word
        self.pinyin = pinyin
        self.keys = keys
        self.baseFreq = baseFreq
        self.jianpin = jianpin
    }
}

public final class Lexicon {

    /// 按键序列 → 候选词条
    private var byKeys: [String: [LexiconEntry]] = [:]
    /// 简拼 → 候选词条
    private var byJianpin: [String: [LexiconEntry]] = [:]
    /// 所有首字母（用于前缀扫描）
    private var allPrefixKeys: [String] = []

    public private(set) var loaded = false
    public private(set) var entryCount = 0

    public init() {}

    /// 从 SQLite 文件加载
    public func load(databaseURL: URL) throws {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw LexiconError.openFailed
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT word, pinyin, keys, freq, jianpin FROM entries"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw LexiconError.queryFailed
        }
        defer { sqlite3_finalize(stmt) }

        while sqlite3_step(stmt) == SQLITE_ROW {
            let word = String(cString: sqlite3_column_text(stmt, 0))
            let pinyin = String(cString: sqlite3_column_text(stmt, 1))
            let keys = String(cString: sqlite3_column_text(stmt, 2))
            let freq = Int(sqlite3_column_int(stmt, 3))
            let jpPtr = sqlite3_column_text(stmt, 4)
            let jianpin = jpPtr != nil ? String(cString: jpPtr!) : ""

            let entry = LexiconEntry(word: word, pinyin: pinyin, keys: keys, baseFreq: freq, jianpin: jianpin)
            byKeys[keys, default: []].append(entry)
            if !jianpin.isEmpty {
                byJianpin[jianpin, default: []].append(entry)
            }
            entryCount += 1
        }

        // 每个键位桶内部按词频降序，查询时直接取前 N 个
        for (k, v) in byKeys {
            byKeys[k] = v.sorted { $0.baseFreq > $1.baseFreq }
        }
        for (k, v) in byJianpin {
            byJianpin[k] = v.sorted { $0.baseFreq > $1.baseFreq }
        }
        allPrefixKeys = Array(byKeys.keys)

        loaded = true
    }

    /// 从内存词典加载（用于内置小词库 / 单元测试）
    public func load(entries: [LexiconEntry]) {
        for e in entries {
            byKeys[e.keys, default: []].append(e)
            if !e.jianpin.isEmpty {
                byJianpin[e.jianpin, default: []].append(e)
            }
            entryCount += 1
        }
        for (k, v) in byKeys {
            byKeys[k] = v.sorted { $0.baseFreq > $1.baseFreq }
        }
        for (k, v) in byJianpin {
            byJianpin[k] = v.sorted { $0.baseFreq > $1.baseFreq }
        }
        allPrefixKeys = Array(byKeys.keys)
        loaded = true
    }

    /// 精确按键匹配
    public func lookup(keys: String) -> [LexiconEntry] {
        return byKeys[keys] ?? []
    }

    /// 前缀匹配（当前输入还未完整时用）
    public func lookupPrefix(keys: String) -> [LexiconEntry] {
        guard !keys.isEmpty else { return [] }
        var out: [LexiconEntry] = []
        for k in allPrefixKeys where k.hasPrefix(keys) {
            out.append(contentsOf: byKeys[k] ?? [])
        }
        return out.sorted { $0.baseFreq > $1.baseFreq }
    }

    /// 简拼匹配（zg → 中国）
    public func lookupJianpin(_ jp: String) -> [LexiconEntry] {
        return byJianpin[jp] ?? []
    }
}

public enum LexiconError: Error {
    case openFailed
    case queryFailed
}

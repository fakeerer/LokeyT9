//
//  UserStore.swift
//  LokeyT9 Keyboard
//
//  用户词库存储。
//
//  表结构逆向自官方 LokeyKeyboard 二进制的 SQL 常量，保持同构，
//  这样导入导出的 .lokeybackup / Rime 词表可以互通。
//
//  ┌─────────────────┬──────────────────────────────────────────┐
//  │ user_phrases    │ surface, compact_pinyin, spaced_pinyin,  │
//  │                 │ jianpin, use_count, is_custom,           │
//  │                 │ last_used, skip_count                    │
//  ├─────────────────┼──────────────────────────────────────────┤
//  │ user_bigrams    │ prev_surface, next_surface, count        │
//  ├─────────────────┼──────────────────────────────────────────┤
//  │ user_unigrams   │ surface, count                           │
//  ├─────────────────┼──────────────────────────────────────────┤
//  │ user_shortcuts  │ code, phrase, rank, updated_at           │
//  └─────────────────┴──────────────────────────────────────────┘
//
//  写入用 INSERT ... ON CONFLICT DO UPDATE，与官方一致：
//    use_count  取较大值（导入时不会覆盖掉用户已有的更高频次）
//    jianpin    只在本地为空时才填
//    skip_count 取较小值
//

import Foundation
import SQLite3

public struct UserPhrase {
    public let surface: String
    public let compactPinyin: String
    public let spacedPinyin: String
    public let jianpin: String
    public let useCount: Int
    public let isCustom: Bool
    public let lastUsed: TimeInterval
    public let skipCount: Int
}

public struct UserShortcut {
    public let code: String
    public let phrase: String
    public let rank: Int
}

public final class UserStore {

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "lokey.t9.userstore", qos: .utility)
    private let dbURL: URL

    /// 内存缓存，避免每次按键都查库
    private var phraseCache: [String: UserPhrase] = [:]
    /// compact_pinyin → [surface]
    private var byKeys: [String: [String]] = [:]
    /// bigram: prev → [(next, count)]
    private var bigrams: [String: [(String, Int)]] = [:]
    /// 快捷短语
    private var shortcuts: [String: [UserShortcut]] = [:]

    /// 功能 11：词组记忆缓存。「原始按键串 → [(原词, 改后词, 次数)]」
    private var heals: [String: [(original: String, healed: String, count: Int)]] = [:]

    public init(containerURL: URL?) {
        let base = containerURL ?? FileManager.default.temporaryDirectory
        self.dbURL = base.appendingPathComponent("user_store.sqlite")
        openDatabase()
        createTables()
        loadCache()
    }

    deinit {
        if let db = db { sqlite3_close(db) }
    }

    // MARK: - 建库

    private func openDatabase() {
        if sqlite3_open_v2(dbURL.path, &db,
                           SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) != SQLITE_OK {
            db = nil
        }
        exec("PRAGMA journal_mode = WAL;")
    }

    @discardableResult
    private func exec(_ sql: String) -> Bool {
        guard let db = db else { return false }
        return sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
    }

    private func createTables() {
        exec("""
        CREATE TABLE IF NOT EXISTS user_phrases (
            surface        TEXT NOT NULL,
            compact_pinyin TEXT NOT NULL DEFAULT '',
            spaced_pinyin  TEXT NOT NULL DEFAULT '',
            jianpin        TEXT NOT NULL DEFAULT '',
            use_count      INTEGER NOT NULL DEFAULT 0,
            is_custom      INTEGER NOT NULL DEFAULT 0,
            last_used      REAL    NOT NULL DEFAULT 0,
            skip_count     INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (surface, compact_pinyin)
        );
        """)
        exec("CREATE INDEX IF NOT EXISTS idx_user_compact ON user_phrases(compact_pinyin);")
        exec("CREATE INDEX IF NOT EXISTS idx_user_jianpin ON user_phrases(jianpin);")

        exec("""
        CREATE TABLE IF NOT EXISTS user_bigrams (
            prev_surface TEXT NOT NULL,
            next_surface TEXT NOT NULL,
            count        INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (prev_surface, next_surface)
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS user_unigrams (
            surface TEXT PRIMARY KEY,
            count   INTEGER NOT NULL DEFAULT 0
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS user_shortcuts (
            code       TEXT NOT NULL,
            phrase     TEXT NOT NULL,
            rank       INTEGER NOT NULL DEFAULT 0,
            updated_at REAL NOT NULL DEFAULT 0,
            PRIMARY KEY (code, phrase)
        );
        """)

        // 功能 11：词组整体记忆
        // 记录「用户最初选了什么」→「后来改成了什么」
        // 下次输入 original 对应的拼音时，直接给出 healed
        exec("""
        CREATE TABLE IF NOT EXISTS user_heals (
            original_keys TEXT NOT NULL,
            original      TEXT NOT NULL,
            healed        TEXT NOT NULL,
            healed_keys   TEXT NOT NULL DEFAULT '',
            count         INTEGER NOT NULL DEFAULT 1,
            updated_at    REAL NOT NULL DEFAULT 0,
            PRIMARY KEY (original_keys, original)
        );
        """)
        exec("CREATE INDEX IF NOT EXISTS idx_heals_keys ON user_heals(original_keys);")
    }

    // MARK: - 缓存

    private func loadCache() {
        guard let db = db else { return }

        phraseCache.removeAll()
        byKeys.removeAll()
        var stmt: OpaquePointer?
        let sql = """
            SELECT surface, compact_pinyin, spaced_pinyin, jianpin,
                   use_count, is_custom, last_used, skip_count
            FROM user_phrases
            """
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let p = UserPhrase(
                    surface: text(stmt, 0),
                    compactPinyin: text(stmt, 1),
                    spacedPinyin: text(stmt, 2),
                    jianpin: text(stmt, 3),
                    useCount: Int(sqlite3_column_int(stmt, 4)),
                    isCustom: sqlite3_column_int(stmt, 5) != 0,
                    lastUsed: sqlite3_column_double(stmt, 6),
                    skipCount: Int(sqlite3_column_int(stmt, 7))
                )
                phraseCache[p.surface] = p
                byKeys[p.compactPinyin, default: []].append(p.surface)
            }
        }
        sqlite3_finalize(stmt)

        bigrams.removeAll()
        if sqlite3_prepare_v2(db, "SELECT prev_surface, next_surface, count FROM user_bigrams ORDER BY count DESC",
                              -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let prev = text(stmt, 0)
                bigrams[prev, default: []].append((text(stmt, 1), Int(sqlite3_column_int(stmt, 2))))
            }
        }
        sqlite3_finalize(stmt)

        shortcuts.removeAll()
        if sqlite3_prepare_v2(db, "SELECT code, phrase, rank FROM user_shortcuts ORDER BY code ASC, rank ASC",
                              -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let s = UserShortcut(code: text(stmt, 0), phrase: text(stmt, 1),
                                     rank: Int(sqlite3_column_int(stmt, 2)))
                shortcuts[s.code, default: []].append(s)
            }
        }
        sqlite3_finalize(stmt)

        heals.removeAll()
        if sqlite3_prepare_v2(db,
            "SELECT original_keys, original, healed, count FROM user_heals ORDER BY count DESC",
            -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let k = text(stmt, 0)
                let entry: (original: String, healed: String, count: Int) = (
                    original: text(stmt, 1),
                    healed: text(stmt, 2),
                    count: Int(sqlite3_column_int(stmt, 3))
                )
                heals[k, default: []].append(entry)
            }
        }
        sqlite3_finalize(stmt)
    }

    private func text(_ stmt: OpaquePointer?, _ idx: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, idx) else { return "" }
        return String(cString: c)
    }

    // MARK: - 查询

    /// 某个按键串下用户学过的词
    public func userWords(matchingKeys keys: String) -> [String] {
        return (byKeys[keys] ?? []).sorted {
            (phraseCache[$0]?.useCount ?? 0) > (phraseCache[$1]?.useCount ?? 0)
        }
    }

    /// 用户权重（用于打分）
    public func weight(for word: String) -> Int {
        guard let p = phraseCache[word] else { return 0 }
        // skip_count 用于降权：用户多次跳过说明不想要
        return max(0, p.useCount - p.skipCount)
    }

    /// 上下文搭配
    public func contextBonus(after previous: String) -> [(String, Int)] {
        return Array((bigrams[previous] ?? []).prefix(8))
    }

    /// 快捷短语展开
    public func expandShortcut(_ code: String) -> String? {
        return shortcuts[code.lowercased()]?.first?.phrase
    }

    public func allShortcuts() -> [UserShortcut] {
        return shortcuts.values.flatMap { $0 }.sorted { $0.code < $1.code }
    }

    // MARK: - 学习

    /// 用户选了某个词
    public func boost(surface: String, keys: String, pinyin: String) {
        guard !surface.isEmpty else { return }
        let jp = Self.jianpin(from: pinyin)
        let spaced = pinyin
        let now = Date().timeIntervalSince1970

        var stmt: OpaquePointer?
        let sql = """
            INSERT INTO user_phrases
                (surface, compact_pinyin, spaced_pinyin, jianpin, use_count, is_custom, last_used, skip_count)
            VALUES (?1, ?2, ?3, ?4, 1, 0, ?5, 0)
            ON CONFLICT(surface, compact_pinyin) DO UPDATE SET
                use_count = user_phrases.use_count + 1,
                last_used = excluded.last_used,
                spaced_pinyin = CASE
                    WHEN length(excluded.spaced_pinyin) > length(user_phrases.spaced_pinyin)
                    THEN excluded.spaced_pinyin ELSE user_phrases.spaced_pinyin END,
                jianpin = CASE
                    WHEN user_phrases.jianpin = '' THEN excluded.jianpin
                    ELSE user_phrases.jianpin END
            """
        guard let db = db, sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        bind(stmt, 1, surface)
        bind(stmt, 2, keys)
        bind(stmt, 3, spaced)
        bind(stmt, 4, jp)
        sqlite3_bind_double(stmt, 5, now)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)

        // 更新缓存
        if var p = phraseCache[surface] {
            p = UserPhrase(surface: p.surface, compactPinyin: p.compactPinyin,
                           spacedPinyin: spaced.isEmpty ? p.spacedPinyin : spaced,
                           jianpin: p.jianpin.isEmpty ? jp : p.jianpin,
                           useCount: p.useCount + 1, isCustom: p.isCustom,
                           lastUsed: now, skipCount: p.skipCount)
            phraseCache[surface] = p
        } else {
            phraseCache[surface] = UserPhrase(surface: surface, compactPinyin: keys,
                                              spacedPinyin: spaced, jianpin: jp,
                                              useCount: 1, isCustom: false,
                                              lastUsed: now, skipCount: 0)
            if !keys.isEmpty {
                byKeys[keys, default: []].append(surface)
            }
        }
    }

    /// 用户跳过了某个词（没选它而选了别的）
    public func recordSkip(surface: String) {
        guard phraseCache[surface] != nil else { return }
        var stmt: OpaquePointer?
        if let db = db,
           sqlite3_prepare_v2(db, "UPDATE user_phrases SET skip_count = skip_count + 1 WHERE surface = ?1",
                              -1, &stmt, nil) == SQLITE_OK {
            bind(stmt, 1, surface)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
        if let p = phraseCache[surface] {
            phraseCache[surface] = UserPhrase(surface: p.surface, compactPinyin: p.compactPinyin,
                                              spacedPinyin: p.spacedPinyin, jianpin: p.jianpin,
                                              useCount: p.useCount, isCustom: p.isCustom,
                                              lastUsed: p.lastUsed, skipCount: p.skipCount + 1)
        }
    }

    /// 记录上下文搭配
    public func recordBigram(previous: String, next: String) {
        guard !previous.isEmpty, !next.isEmpty, previous != next else { return }
        var stmt: OpaquePointer?
        let sql = """
            INSERT INTO user_bigrams (prev_surface, next_surface, count) VALUES (?1, ?2, 1)
            ON CONFLICT(prev_surface, next_surface) DO UPDATE SET count = count + 1
            """
        guard let db = db, sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        bind(stmt, 1, previous)
        bind(stmt, 2, next)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)

        var list = bigrams[previous] ?? []
        if let idx = list.firstIndex(where: { $0.0 == next }) {
            list[idx].1 += 1
        } else {
            list.append((next, 1))
        }
        list.sort { $0.1 > $1.1 }
        bigrams[previous] = Array(list.prefix(32))
    }

    // MARK: - 功能 11：词组整体记忆

    /// 记录一次「词组被改写了」
    ///
    /// 场景：用户输入「今天天气」，上屏的是「今天天气」；
    /// 然后删掉「气」变成「今天天」，再输入「气」的拼音，
    /// 这次选了「晴」—— 于是就记住了「今天天气」→「今天天晴」。
    ///
    /// 下次再输入「今天天气」的拼音时，「今天天晴」会排在第一位。
    ///
    /// - Parameters:
    ///   - original: 最初上屏的完整词组
    ///   - originalKeys: 最初上屏时的按键串
    ///   - healed: 用户最终改成的词组
    ///   - healedKeys: 改后词组的按键串
    public func recordHeal(original: String, originalKeys: String,
                           healed: String, healedKeys: String) {
        guard !original.isEmpty, !healed.isEmpty, original != healed else { return }
        guard !originalKeys.isEmpty else { return }

        var stmt: OpaquePointer?
        let sql = """
            INSERT INTO user_heals
                (original_keys, original, healed, healed_keys, count, updated_at)
            VALUES (?1, ?2, ?3, ?4, 1, ?5)
            ON CONFLICT(original_keys, original) DO UPDATE SET
                healed = excluded.healed,
                healed_keys = excluded.healed_keys,
                count = count + 1,
                updated_at = excluded.updated_at
            """
        guard let db = db, sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        bind(stmt, 1, originalKeys)
        bind(stmt, 2, original)
        bind(stmt, 3, healed)
        bind(stmt, 4, healedKeys)
        sqlite3_bind_double(stmt, 5, Date().timeIntervalSince1970)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)

        // 更新缓存
        var list = heals[originalKeys] ?? []
        if let idx = list.firstIndex(where: { $0.original == original }) {
            list[idx].healed = healed
            list[idx].count += 1
        } else {
            let entry: (original: String, healed: String, count: Int) = (
                original: original, healed: healed, count: 1
            )
            list.append(entry)
        }
        list.sort { $0.count > $1.count }
        heals[originalKeys] = Array(list.prefix(32))
    }

    /// 查询某个按键串下记忆的词组改写
    /// - Returns: [(改后的词, 次数)]，按次数降序
    public func healedWords(forKeys keys: String) -> [(String, Int)] {
        guard !keys.isEmpty, let list = heals[keys] else { return [] }
        return list.map { ($0.healed, $0.count) }
    }

    /// 判断某个词是否是「被改写后的结果」
    public func isHealed(_ surface: String) -> Bool {
        return heals.values.contains { list in
            list.contains { $0.healed == surface }
        }
    }

    /// 词组记忆条目数
    public var healCount: Int {
        return heals.values.reduce(0) { $0 + $1.count }
    }

    // MARK: - 添加自造词
    public func addCustom(surface: String, pinyin: String, keys: String) -> Bool {
        guard !surface.isEmpty else { return false }
        var stmt: OpaquePointer?
        let sql = """
            INSERT OR IGNORE INTO user_phrases
                (surface, compact_pinyin, spaced_pinyin, jianpin, use_count, is_custom, last_used, skip_count)
            VALUES (?1, ?2, ?3, ?4, 1, 1, ?5, 0)
            """
        guard let db = db, sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        bind(stmt, 1, surface)
        bind(stmt, 2, keys)
        bind(stmt, 3, pinyin)
        bind(stmt, 4, Self.jianpin(from: pinyin))
        sqlite3_bind_double(stmt, 5, Date().timeIntervalSince1970)
        let ok = sqlite3_step(stmt) == SQLITE_DONE
        sqlite3_finalize(stmt)

        if ok {
            let now = Date().timeIntervalSince1970
            phraseCache[surface] = UserPhrase(surface: surface, compactPinyin: keys,
                                              spacedPinyin: pinyin,
                                              jianpin: Self.jianpin(from: pinyin),
                                              useCount: 1, isCustom: true,
                                              lastUsed: now, skipCount: 0)
            if !keys.isEmpty {
                byKeys[keys, default: []].append(surface)
            }
        }
        return ok
    }

    public func deletePhrase(surface: String) {
        var stmt: OpaquePointer?
        if let db = db,
           sqlite3_prepare_v2(db, "DELETE FROM user_phrases WHERE surface = ?1", -1, &stmt, nil) == SQLITE_OK {
            bind(stmt, 1, surface)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
        if let p = phraseCache.removeValue(forKey: surface) {
            if var list = byKeys[p.compactPinyin] {
                list.removeAll { $0 == surface }
                byKeys[p.compactPinyin] = list
            }
        }
    }

    public func clearAll() {
        exec("DELETE FROM user_phrases; DELETE FROM user_bigrams; DELETE FROM user_unigrams; DELETE FROM user_shortcuts; DELETE FROM user_heals;")
        phraseCache.removeAll()
        byKeys.removeAll()
        bigrams.removeAll()
        shortcuts.removeAll()
        heals.removeAll()
    }

    // MARK: - 统计与维护

    public var phraseCount: Int { phraseCache.count }

    public func allPhrases() -> [UserPhrase] {
        return phraseCache.values.sorted { $0.useCount > $1.useCount }
    }

    /// 官方同款清理规则：删掉过长的非自造词，避免词库膨胀
    public func prune() {
        exec("DELETE FROM user_phrases WHERE is_custom = 0 AND LENGTH(surface) >= 5;")
        exec("DELETE FROM user_phrases WHERE LENGTH(surface) <= 1;")
        loadCache()
    }

    // MARK: - 工具

    static func jianpin(from pinyin: String) -> String {
        // pinyin 可能是 "zhong guo" 或 "zhongguo"
        if pinyin.contains(" ") {
            return pinyin.split(separator: " ").compactMap { $0.first }.map(String.init).joined()
        }
        return ""   // 无音节边界时无法可靠拆简拼
    }

    private func bind(_ stmt: OpaquePointer?, _ idx: Int32, _ value: String) {
        sqlite3_bind_text(stmt, idx, (value as NSString).utf8String, -1, nil)
    }
}

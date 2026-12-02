//
//  LexiconImporter.swift
//  LokeyT9 Keyboard
//
//  词库导入 / 导出。
//
//  支持的输入格式（顺序即优先级）：
//
//  1. Rime 用户词表  custom_phrase 格式
//        # format: text<TAB>pinyin<TAB>weight
//        中国	zhong guo	1000
//        输入法	shu ru fa	800
//     —— 这是官方 Lokey 导出的兼容格式，也是 Rime 生态通用格式。
//
//  2. Rime 主词库  *.dict.yaml
//        解析 '...' 之后的正文，每行「词<TAB>拼音[<TAB>权重]」
//
//  3. 纯文本自定义短语  词<TAB>拼音
//        不带权重时默认 1
//
//  4. 官方 .lokeybackup（JSON）
//        { "format": "lokey-personal-backup-v1", "phrases": [...], "bigrams": [...] }
//
//  导入策略（与官方 ImportConflictPolicy 对齐）：
//    merge    —— 合并，use_count 取较大值（默认）
//    replace  —— 清空后导入
//    skip     —— 只补本地没有的词
//

import Foundation

public enum ImportFormat: String {
    case rimeCustomPhrase = "Rime 用户词表"
    case rimeDict         = "Rime 主词库"
    case plainText        = "自定义短语"
    case lokeyBackup      = "Lokey 备份"
}

public enum ImportConflictPolicy {
    case merge      // 合并，保留较高词频
    case replace    // 清空后导入
    case skipExisting   // 跳过已存在的词
}

public struct ImportResult {
    public let format: ImportFormat
    public var added: Int = 0
    public var updated: Int = 0
    public var skipped: Int = 0
    public var invalid: Int = 0
    public var errors: [String] = []

    public var total: Int { added + updated + skipped + invalid }

    public var summary: String {
        "\(format.rawValue)：新增 \(added)，更新 \(updated)，跳过 \(skipped)，无效 \(invalid)"
    }
}

public final class LexiconImporter {

    private let store: UserStore

    public init(store: UserStore) {
        self.store = store
    }

    // MARK: - 入口

    /// 从文件 URL 导入，自动识别格式
    public func importFile(at url: URL, policy: ImportConflictPolicy = .merge) -> ImportResult {
        guard let data = try? Data(contentsOf: url) else {
            var r = ImportResult(format: .plainText)
            r.errors.append("无法读取文件：\(url.lastPathComponent)")
            return r
        }
        return importData(data, filename: url.lastPathComponent, policy: policy)
    }

    /// 从数据导入
    public func importData(_ data: Data, filename: String,
                           policy: ImportConflictPolicy = .merge) -> ImportResult {
        let lower = filename.lowercased()

        // .lokeybackup —— JSON
        if lower.hasSuffix(".lokeybackup") || lower.hasSuffix(".json") {
            return importBackup(data, policy: policy)
        }

        guard let raw = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16) else {
            var r = ImportResult(format: .plainText)
            r.errors.append("文件不是 UTF-8 / UTF-16 文本")
            return r
        }

        if lower.hasSuffix(".yaml") || lower.hasSuffix(".yml") || raw.contains("---\nname:") {
            return importRimeDict(raw, policy: policy)
        }
        return importTabTable(raw, policy: policy)
    }

    // MARK: - Rime 表格 / 自定义短语

    /// 解析 `词<TAB>拼音<TAB>权重` 形式
    private func importTabTable(_ text: String, policy: ImportConflictPolicy) -> ImportResult {
        var result = ImportResult(format: .rimeCustomPhrase)
        if policy == .replace { store.clearAll() }

        for (lineNo, line) in text.components(separatedBy: .newlines).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            let cols = trimmed.components(separatedBy: "\t")
            guard cols.count >= 2 else {
                // 也接受用空格分隔的「词 拼音」
                let spaceCols = trimmed.split(separator: " ", maxSplits: 1).map(String.init)
                if spaceCols.count == 2, spaceCols[0].count <= 8 {
                    ingest(word: spaceCols[0], pinyin: spaceCols[1], weight: 1,
                           policy: policy, result: &result)
                } else {
                    result.invalid += 1
                }
                continue
            }

            let word = cols[0].trimmingCharacters(in: .whitespaces)
            let pinyin = cols[1].trimmingCharacters(in: .whitespaces)
            var weight = 1
            if cols.count >= 3, let w = Int(cols[2].trimmingCharacters(in: .whitespaces)) {
                weight = w
            }
            if word.isEmpty || pinyin.isEmpty {
                result.invalid += 1
                if result.errors.count < 10 {
                    result.errors.append("第 \(lineNo + 1) 行：词或拼音为空")
                }
                continue
            }
            ingest(word: word, pinyin: pinyin, weight: weight,
                   policy: policy, result: &result)
        }
        return result
    }

    /// 解析 Rime 主词库 *.dict.yaml
    private func importRimeDict(_ text: String, policy: ImportConflictPolicy) -> ImportResult {
        var result = ImportResult(format: .rimeDict)
        if policy == .replace { store.clearAll() }

        var inBody = false
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "..." {
                inBody = true
                continue
            }
            if !inBody || trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            let cols = trimmed.components(separatedBy: "\t")
            guard cols.count >= 2 else { continue }
            let word = cols[0].trimmingCharacters(in: .whitespaces)
            let pinyin = cols[1].trimmingCharacters(in: .whitespaces)
            var weight = 1
            if cols.count >= 3, let w = Int(cols[2]) { weight = w }
            if word.isEmpty || pinyin.isEmpty {
                result.invalid += 1
                continue
            }
            ingest(word: word, pinyin: pinyin, weight: weight,
                   policy: policy, result: &result)
        }
        return result
    }

    // MARK: - 官方备份 JSON

    private struct BackupFile: Decodable {
        struct Phrase: Decodable {
            let surface: String
            let compactPinyin: String?
            let spacedPinyin: String?
            let jianpin: String?
            let useCount: Int?
            let isCustom: Bool?
        }
        struct Bigram: Decodable {
            let prev: String
            let next: String
            let count: Int?
        }
        let format: String?
        let appVersion: String?
        let phrases: [Phrase]?
        let bigrams: [Bigram]?
    }

    private func importBackup(_ data: Data, policy: ImportConflictPolicy) -> ImportResult {
        var result = ImportResult(format: .lokeyBackup)

        let decoder = JSONDecoder()
        guard let backup = try? decoder.decode(BackupFile.self, from: data) else {
            // 可能是自定义结构的 JSON，尝试宽松解析
            return importLooseJSON(data, policy: policy)
        }

        if let fmt = backup.format, !fmt.isEmpty,
           !fmt.contains("lokey-personal-backup") {
            result.errors.append("Unsupported LokeyPersonalBackup format: \(fmt)")
            return result
        }

        if policy == .replace { store.clearAll() }

        for p in backup.phrases ?? [] {
            let spaced = p.spacedPinyin ?? ""
            let pinyin = spaced.isEmpty ? (p.compactPinyin ?? "") : spaced
            ingest(word: p.surface, pinyin: pinyin,
                   weight: p.useCount ?? 1, policy: policy, result: &result)
        }

        // bigram 直接写入
        for b in backup.bigrams ?? [] {
            store.recordBigram(previous: b.prev, next: b.next)
        }

        return result
    }

    /// 宽松 JSON：接受 [{word, pinyin}] 或 {"phrases": [...]}
    private func importLooseJSON(_ data: Data, policy: ImportConflictPolicy) -> ImportResult {
        var result = ImportResult(format: .lokeyBackup)
        if policy == .replace { store.clearAll() }

        guard let obj = try? JSONSerialization.jsonObject(with: data) else {
            result.errors.append("JSON 解析失败")
            return result
        }

        var list: [[String: Any]] = []
        if let arr = obj as? [[String: Any]] {
            list = arr
        } else if let dict = obj as? [String: Any] {
            if let arr = dict["phrases"] as? [[String: Any]] {
                list = arr
            } else {
                result.errors.append("JSON 里没有 phrases 数组")
                return result
            }
        }

        for item in list {
            let word = (item["surface"] as? String)
                ?? (item["word"] as? String)
                ?? (item["text"] as? String) ?? ""
            let pinyin = (item["spacedPinyin"] as? String)
                ?? (item["pinyin"] as? String)
                ?? (item["compactPinyin"] as? String) ?? ""
            let weight = (item["useCount"] as? Int) ?? (item["weight"] as? Int) ?? 1
            if word.isEmpty || pinyin.isEmpty {
                result.invalid += 1
                continue
            }
            ingest(word: word, pinyin: pinyin, weight: weight,
                   policy: policy, result: &result)
        }
        return result
    }

    // MARK: - 单条写入

    private func ingest(word: String, pinyin: String, weight: Int,
                        policy: ImportConflictPolicy, result: inout ImportResult) {
        let compact = pinyin.replacingOccurrences(of: " ", with: "").lowercased()
        guard !compact.isEmpty else {
            result.invalid += 1
            return
        }
        let keys = T9Map.keys(for: compact)
        guard !keys.isEmpty else {
            result.invalid += 1
            return
        }

        let existed = store.weight(for: word) > 0

        if existed && policy == .skipExisting {
            result.skipped += 1
            return
        }

        let ok = store.addCustom(surface: word, pinyin: pinyin.contains(" ") ? pinyin : compact, keys: keys)
        if !ok {
            result.invalid += 1
            return
        }

        // 用 weight 追加额外权重（addCustom 默认给 1）
        if weight > 1 {
            for _ in 1..<min(weight, 50) {
                store.boost(surface: word, keys: keys, pinyin: pinyin)
            }
        }

        if existed {
            result.updated += 1
        } else {
            result.added += 1
        }
    }

    // MARK: - 导出

    /// 导出为 Rime custom_phrase 兼容格式
    public func exportRime() -> String {
        var out = """
        # Rime custom_phrase compatible table exported by 狐狸
        # format: text<TAB>pinyin<TAB>weight
        # encoding: utf-8

        """
        for p in store.allPhrases() {
            let pinyin = p.spacedPinyin.isEmpty ? p.compactPinyin : p.spacedPinyin
            out += "\(p.surface)\t\(pinyin)\t\(p.useCount)\n"
        }
        return out
    }

    /// 导出为官方 .lokeybackup 结构
    public func exportBackup(version: String = "1.0.0") -> Data? {
        var phrases: [[String: Any]] = []
        for p in store.allPhrases() {
            phrases.append([
                "surface": p.surface,
                "compactPinyin": p.compactPinyin,
                "spacedPinyin": p.spacedPinyin,
                "jianpin": p.jianpin,
                "useCount": p.useCount,
                "isCustom": p.isCustom,
            ])
        }
        let dict: [String: Any] = [
            "format": "lokey-personal-backup-v1",
            "appVersion": version,
            "phrases": phrases,
        ]
        return try? JSONSerialization.data(withJSONObject: dict,
                                           options: [.prettyPrinted, .sortedKeys])
    }

    /// 导出为纯文本短语表
    public func exportPlainText() -> String {
        var out = ""
        for p in store.allPhrases() {
            let pinyin = p.spacedPinyin.isEmpty ? p.compactPinyin : p.spacedPinyin
            out += "\(p.surface)\t\(pinyin)\t\(p.useCount)\n"
        }
        return out
    }
}

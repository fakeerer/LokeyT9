//
//  ImportView.swift
//  LokeyT9
//
//  词库导入页。
//
//  支持：
//    · 从「文件」App 选择 .txt / .yaml / .lokeybackup
//    · 粘贴文本直接导入
//    · 查看/删除已导入的词
//    · 导出为 Rime 兼容格式
//
//  宿主 App 与键盘扩展通过 App Group 共享 user_store.sqlite，
//  所以这里导入的词，键盘下次唤起就能用。
//

import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {

    @State private var showFilePicker = false
    @State private var showPasteSheet = false
    @State private var pasteText = ""
    @State private var policy: ImportConflictPolicyUI = .merge
    @State private var lastResult: ImportResult?
    @State private var statusMessage: String?
    @State private var phraseCount = 0
    @State private var showingPhrases = false
    @State private var phrases: [UserPhrase] = []
    @State private var exportedURL: URL?

    private var store: UserStore? { makeStore() }
    private var importer: LexiconImporter? {
        guard let s = store else { return nil }
        return LexiconImporter(store: s)
    }

    var body: some View {
        Form {
            Section {
                Button {
                    showFilePicker = true
                } label: {
                    Label("从文件导入", systemImage: "doc.badge.plus")
                }

                Button {
                    pasteText = ""
                    showPasteSheet = true
                } label: {
                    Label("粘贴文本导入", systemImage: "doc.on.clipboard")
                }
            } header: {
                Text("导入词库")
            } footer: {
                Text("""
                支持三种格式：
                · Rime 词表：词 <Tab> 拼音 <Tab> 权重
                · Rime 主词库 .dict.yaml
                · Lokey 备份 .lokeybackup
                """)
            }

            Section {
                Picker("冲突处理", selection: $policy) {
                    ForEach(ImportConflictPolicyUI.allCases, id: \.self) { p in
                        Text(p.title).tag(p)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("冲突处理")
            } footer: {
                Text(policy.detail)
            }

            if let r = lastResult {
                Section {
                    LabeledContent("格式", value: r.format.rawValue)
                    LabeledContent("新增", value: "\(r.added)")
                    LabeledContent("更新", value: "\(r.updated)")
                    LabeledContent("跳过", value: "\(r.skipped)")
                    LabeledContent("无效行", value: "\(r.invalid)")
                    if !r.errors.isEmpty {
                        ForEach(r.errors, id: \.self) { e in
                            Text(e).font(.caption).foregroundStyle(.red)
                        }
                    }
                } header: {
                    Text("上次导入结果")
                }
            }

            Section {
                LabeledContent("已学词条", value: "\(phraseCount)")
                Button {
                    loadPhrases()
                    showingPhrases = true
                } label: {
                    Label("查看与删除", systemImage: "list.bullet")
                }
                .disabled(phraseCount == 0)

                Button {
                    exportRime()
                } label: {
                    Label("导出为 Rime 词表", systemImage: "square.and.arrow.up")
                }
                .disabled(phraseCount == 0)

                if let url = exportedURL {
                    ShareLink(item: url) {
                        Label("分享导出文件", systemImage: "paperplane")
                    }
                }
            } header: {
                Text("管理")
            }

            if let msg = statusMessage {
                Section {
                    Text(msg).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("词库")
        .onAppear { refreshCount() }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: allowedTypes,
            allowsMultipleSelection: false
        ) { result in
            handleFilePick(result)
        }
        .sheet(isPresented: $showPasteSheet) {
            PasteImportSheet(text: $pasteText) { doImportPaste() }
        }
        .sheet(isPresented: $showingPhrases) {
            PhraseListView(phrases: $phrases) { word in
                store?.deletePhrase(surface: word)
                loadPhrases()
                refreshCount()
            }
        }
    }

    // MARK: - 类型白名单

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.plainText, .text, .json, .data]
        if let yaml = UTType(filenameExtension: "yaml") { types.append(yaml) }
        if let yml = UTType(filenameExtension: "yml") { types.append(yml) }
        if let pack = UTType(filenameExtension: "lokeypack") { types.append(pack) }
        if let backup = UTType(filenameExtension: "lokeybackup") { types.append(backup) }
        return types
    }

    // MARK: - 动作

    private func makeStore() -> UserStore? {
        let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: KeyboardSettings.Keys.appGroupID)
        return UserStore(containerURL: container)
    }

    private func refreshCount() {
        phraseCount = makeStore()?.phraseCount ?? 0
    }

    private func loadPhrases() {
        phrases = makeStore()?.allPhrases() ?? []
    }

    private func handleFilePick(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            // 沙盒外的文件需要先申请访问
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            guard let imp = importer else {
                statusMessage = "无法打开词库存储"
                return
            }
            let r = imp.importFile(at: url, policy: policy.value)
            lastResult = r
            refreshCount()
            statusMessage = r.summary

        case .failure(let err):
            statusMessage = "选择文件失败：\(err.localizedDescription)"
        }
    }

    private func doImportPaste() {
        guard let imp = importer else { return }
        guard let data = pasteText.data(using: .utf8), !pasteText.isEmpty else {
            statusMessage = "内容为空"
            return
        }
        let r = imp.importData(data, filename: "pasted.txt", policy: policy.value)
        lastResult = r
        refreshCount()
        statusMessage = r.summary
        showPasteSheet = false
    }

    private func exportRime() {
        guard let imp = importer else { return }
        let text = imp.exportRime()
        let name = "lokey-user-phrases-\(Int(Date().timeIntervalSince1970)).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            exportedURL = url
            statusMessage = "已导出 \(phraseCount) 条到 \(name)"
        } catch {
            statusMessage = "导出失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 冲突策略的 UI 包装

enum ImportConflictPolicyUI: CaseIterable {
    case merge
    case replace
    case skipExisting

    var title: String {
        switch self {
        case .merge: return "合并（保留较高词频）"
        case .replace: return "覆盖（先清空）"
        case .skipExisting: return "跳过已有词"
        }
    }

    var detail: String {
        switch self {
        case .merge: return "导入的词与本地已有词合并，使用次数取较大值。"
        case .replace: return "清空当前所有用户词条后导入。"
        case .skipExisting: return "只导入本地没有的词，已有词保持不变。"
        }
    }

    var value: ImportConflictPolicy {
        switch self {
        case .merge: return .merge
        case .replace: return .replace
        case .skipExisting: return .skipExisting
        }
    }
}

// MARK: - 粘贴导入

private struct PasteImportSheet: View {
    @Binding var text: String
    let onImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("每行一条，格式：词 <Tab> 拼音 [<Tab> 权重]")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)

                TextEditor(text: $text)
                    .font(.system(.body, design: .monospaced))
                    .padding(8)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal)
            }
            .padding(.vertical)
            .navigationTitle("粘贴词表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("导入") { onImport() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 词条列表

private struct PhraseListView: View {
    @Binding var phrases: [UserPhrase]
    let onDelete: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(phrases, id: \.surface) { p in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(p.surface).font(.body)
                            Spacer()
                            Text("×\(p.useCount)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        HStack(spacing: 6) {
                            if !p.spacedPinyin.isEmpty {
                                Text(p.spacedPinyin)
                            } else {
                                Text(p.compactPinyin)
                            }
                            if !p.jianpin.isEmpty {
                                Text("· \(p.jianpin)")
                            }
                            if p.isCustom {
                                Text("自造").font(.caption2)
                                    .padding(.horizontal, 4)
                                    .background(Color.accentColor.opacity(0.15))
                                    .clipShape(Capsule())
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .onDelete { indexSet in
                    for i in indexSet {
                        onDelete(phrases[i].surface)
                    }
                    phrases.remove(atOffsets: indexSet)
                }
            }
            .navigationTitle("已学词条 \(phrases.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

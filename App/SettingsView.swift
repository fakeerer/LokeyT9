//
//  SettingsView.swift
//  LokeyT9
//
//  设置页：所有开关直接写 App Group，键盘扩展实时读取。
//

import SwiftUI

struct SettingsView: View {
    @State private var enableJianpin: Bool
    @State private var enableFuzzy: Bool
    @State private var enableTraditional: Bool
    @State private var enableHaptics: Bool
    @State private var hapticStrength: Double
    @State private var showNumberRow: Bool
    @State private var periodOnDoubleSpace: Bool
    @State private var shortcuts: [String: String]
    @State private var newTrigger: String = ""
    @State private var newExpansion: String = ""

    private let settings = KeyboardSettings()

    init() {
        let s = KeyboardSettings()
        _enableJianpin = State(initialValue: s.enableJianpin)
        _enableFuzzy = State(initialValue: s.enableFuzzy)
        _enableTraditional = State(initialValue: s.enableTraditional)
        _enableHaptics = State(initialValue: s.enableHaptics)
        _hapticStrength = State(initialValue: s.hapticStrength)
        _showNumberRow = State(initialValue: s.showNumberRow)
        _periodOnDoubleSpace = State(initialValue: s.periodOnDoubleSpace)
        _shortcuts = State(initialValue: s.shortcuts)
    }

    var body: some View {
        Form {
            // 输入方式
            Section {
                Toggle("简拼输入（zg → 中国）", isOn: $enableJianpin)
                    .onChange(of: enableJianpin) { _, v in settings.enableJianpin = v }

                Toggle("模糊音（zh/z、n/l、an/ang）", isOn: $enableFuzzy)
                    .onChange(of: enableFuzzy) { _, v in settings.enableFuzzy = v }

                Toggle("繁体输出", isOn: $enableTraditional)
                    .onChange(of: enableTraditional) { _, v in settings.enableTraditional = v }
            } header: {
                Text("输入方式")
            }

            // 键盘行为
            Section {
                Toggle("显示数字行", isOn: $showNumberRow)
                    .onChange(of: showNumberRow) { _, v in settings.showNumberRow = v }

                Toggle("双击空格输入句号", isOn: $periodOnDoubleSpace)
                    .onChange(of: periodOnDoubleSpace) { _, v in settings.periodOnDoubleSpace = v }
            } header: {
                Text("键盘行为")
            }

            // 震动
            Section {
                Toggle("按键震动", isOn: $enableHaptics)
                    .onChange(of: enableHaptics) { _, v in settings.enableHaptics = v }

                if enableHaptics {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("强度")
                            Spacer()
                            Text("\(Int(hapticStrength * 100))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $hapticStrength, in: 0...1, step: 0.05)
                            .onChange(of: hapticStrength) { _, v in settings.hapticStrength = v }
                    }
                }
            } header: {
                Text("触感反馈")
            }

            // 快捷短语
            Section {
                ForEach(Array(shortcuts.keys).sorted(), id: \.self) { key in
                    HStack {
                        Text(key)
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Text(shortcuts[key] ?? "")
                            .lineLimit(1)
                        Spacer()
                    }
                }
                .onDelete { indexSet in
                    let keys = Array(shortcuts.keys).sorted()
                    for i in indexSet {
                        shortcuts.removeValue(forKey: keys[i])
                    }
                    settings.shortcuts = shortcuts
                }

                HStack {
                    TextField("触发", text: $newTrigger)
                        .frame(width: 70)
                    TextField("替换为", text: $newExpansion)
                    Button {
                        guard !newTrigger.isEmpty else { return }
                        shortcuts[newTrigger] = newExpansion
                        settings.shortcuts = shortcuts
                        newTrigger = ""
                        newExpansion = ""
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .disabled(newTrigger.isEmpty)
                }
            } header: {
                Text("快捷短语")
            } footer: {
                Text("内置：rq → 日期，sj → 时间，xq → 星期")
            }

            // 关于
            Section {
                LabeledContent("版本", value: "1.0.0")
                LabeledContent("词库", value: "\(Lexicon().entryCount) 条")
            } header: {
                Text("关于")
            }
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }
}

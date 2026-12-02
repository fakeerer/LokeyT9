//
//  SettingsView.swift
//  LokeyT9
//
//  设置页：所有开关直接写 App Group，键盘扩展实时读取。
//
//  说明：这里不用 .onChange(of:) —— 双参数闭包是 iOS 17+ 才有的签名，
//  本 App 部署目标 16.0。改为「自定义 Binding」，设值当刻就落盘，
//  既兼容 iOS 16，也比 onChange 少一层状态同步。
//

import SwiftUI

struct SettingsView: View {
    private let settings = KeyboardSettings()

    @State private var shortcuts: [String: String]
    @State private var newTrigger: String = ""
    @State private var newExpansion: String = ""

    // 有震动的本地镜像，用于显示/隐藏强度滑杆（不落盘，只影响这一屏的 UI）
    @State private var enableHapticsMirror: Bool = false

    init() {
        let s = KeyboardSettings()
        _shortcuts = State(initialValue: s.shortcuts)
        _enableHapticsMirror = State(initialValue: s.enableHaptics)
    }

    // MARK: - 即时落盘的 Binding 工厂

    /// 读：每次从 App Group 取最新值；写：立刻写回 App Group。
    private func binding(_ keyPath: ReferenceWritableKeyPath<KeyboardSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }

    private var hapticStrengthBinding: Binding<Double> {
        Binding(
            get: { settings.hapticStrength },
            set: { settings.hapticStrength = $0 }
        )
    }

    var body: some View {
        Form {
            // 词库（导入 / 导出 / 查看自造词）—— 放最上面，这是本输入法最核心的差异点
            Section {
                NavigationLink {
                    ImportView()
                } label: {
                    Label("词库管理", systemImage: "books.vertical")
                }
            } header: {
                Text("词库")
            } footer: {
                Text("导入 Rime 自定义词组表、拼音词库、纯文本词表，或本 App 导出的备份。导入后键盘立即可用。")
            }

            // 输入方式
            Section {
                Toggle("简拼输入（zg → 中国）", isOn: binding(\KeyboardSettings.enableJianpin))
                Toggle("模糊音（zh/z、n/l、an/ang）", isOn: binding(\KeyboardSettings.enableFuzzy))
                Toggle("繁体输出", isOn: binding(\KeyboardSettings.enableTraditional))
            } header: {
                Text("输入方式")
            }

            // 键盘行为
            Section {
                Toggle("显示数字行", isOn: binding(\KeyboardSettings.showNumberRow))
                Toggle("双击空格输入句号", isOn: binding(\KeyboardSettings.periodOnDoubleSpace))
            } header: {
                Text("键盘行为")
            }

            // 震动
            Section {
                Toggle("按键震动", isOn: Binding(
                    get: { settings.enableHaptics },
                    set: { newValue in
                        settings.enableHaptics = newValue
                        enableHapticsMirror = newValue
                    }
                ))

                if enableHapticsMirror {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("强度")
                            Spacer()
                            Text("\(Int(settings.hapticStrength * 100))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: hapticStrengthBinding, in: 0...1, step: 0.05)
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
                Text("输入触发词后按空格，会自动替换成右边的文本。支持 {date}、{time}、{weekday}。")
            }
        }
        .navigationTitle("设置")
    }
}

#Preview {
    NavigationStack { SettingsView() }
}

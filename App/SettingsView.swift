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
    private let haptics = Haptics()

    @State private var shortcuts: [String: String]
    @State private var newTrigger: String = ""
    @State private var newExpansion: String = ""

    // 有震动的本地镜像，用于显示/隐藏强度滑杆（不落盘，只影响这一屏的 UI）
    @State private var enableHapticsMirror: Bool = false
    @State private var enableFuzzyMirror: Bool = false

    init() {
        let s = KeyboardSettings()
        _shortcuts = State(initialValue: s.shortcuts)
        _enableHapticsMirror = State(initialValue: s.enableHaptics)
        _enableFuzzyMirror = State(initialValue: s.enableFuzzy)
    }

    // MARK: - 即时落盘的 Binding 工厂

    /// 读：每次从 App Group 取最新值；写：立刻写回 App Group。
    private func binding(_ keyPath: ReferenceWritableKeyPath<KeyboardSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }

    /// 功能 8：调到哪就「感受到」哪。
    /// 拖动滑杆的每一格都触发一次真实震动，用户当场就知道这个强度合不合适。
    private var hapticStrengthBinding: Binding<Double> {
        Binding(
            get: { settings.hapticStrength },
            set: { newValue in
                settings.hapticStrength = newValue
                haptics.preview(strength: Float(newValue))
            }
        )
    }

    private var keySoundVolumeBinding: Binding<Double> {
        Binding(
            get: { settings.keySoundVolume },
            set: { newValue in
                settings.keySoundVolume = newValue
                KeySoundPreview.play(volume: Float(newValue))
            }
        )
    }

    var body: some View {
        Form {
            // ── 词库 ──────────────────────────────────────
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

            // ── 输入方式 ──────────────────────────────────
            Section {
                Toggle("简拼输入（zg → 中国）",
                       isOn: binding(\KeyboardSettings.enableJianpin))
                Toggle("中英混输（候选里带英文词）",
                       isOn: binding(\KeyboardSettings.enableMixedInput))
                Toggle("长句预测（自动拼出更长的词组合）",
                       isOn: binding(\KeyboardSettings.enableSentencePredict))
                Toggle("上下文联想（根据上一个词推荐）",
                       isOn: binding(\KeyboardSettings.enableContextBoost))
                Toggle("繁体输出",
                       isOn: binding(\KeyboardSettings.enableTraditional))
            } header: {
                Text("输入方式")
            }

            // ── 英文大小写 ────────────────────────────────
            Section {
                Picker("英文大小写", selection: Binding(
                    get: { settings.englishCaseMode },
                    set: { settings.englishCaseMode = $0 }
                )) {
                    Text("首字母大写").tag(0)
                    Text("全部大写").tag(1)
                    Text("全部小写").tag(2)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("英文")
            } footer: {
                Text("只影响中英混输时出现的英文候选。")
            }

            // ── 模糊音（功能 9：逐项可选）─────────────────
            Section {
                Toggle("启用模糊音", isOn: Binding(
                    get: { settings.enableFuzzy },
                    set: { newValue in
                        settings.enableFuzzy = newValue
                        enableFuzzyMirror = newValue
                    }
                ))

                if enableFuzzyMirror {
                    Toggle("zh / z", isOn: binding(\KeyboardSettings.fuzzyZhZ))
                    Toggle("ch / c", isOn: binding(\KeyboardSettings.fuzzyChC))
                    Toggle("sh / s", isOn: binding(\KeyboardSettings.fuzzyShS))
                    Toggle("n / l", isOn: binding(\KeyboardSettings.fuzzyNL))
                    Toggle("an / ang", isOn: binding(\KeyboardSettings.fuzzyAnAng))
                    Toggle("en / eng", isOn: binding(\KeyboardSettings.fuzzyEnEng))
                    Toggle("in / ing", isOn: binding(\KeyboardSettings.fuzzyInIng))
                    Toggle("fen / feng", isOn: binding(\KeyboardSettings.fuzzyFenFeng))
                }
            } header: {
                Text("模糊音")
            } footer: {
                Text("按自己的口音逐项勾选。比如只会平翘舌不分，就只勾 zh/z、ch/c、sh/s。")
            }

            // ── 键盘行为 ──────────────────────────────────
            Section {
                Toggle("显示数字行", isOn: binding(\KeyboardSettings.showNumberRow))
                Toggle("双击空格输入句号",
                       isOn: binding(\KeyboardSettings.periodOnDoubleSpace))
                Toggle("字母键上滑输入数字",
                       isOn: binding(\KeyboardSettings.enableSlideNumbers))
                Toggle("空格左右滑动移动光标",
                       isOn: binding(\KeyboardSettings.enableSpaceCursor))
            } header: {
                Text("键盘行为")
            } footer: {
                Text("上滑：按住字母键往上推，直接输入该键的数字。\n空格滑动：按住空格键左右推移，光标跟着走。")
            }

            // ── 触感反馈（功能 8）─────────────────────────
            Section {
                Toggle("按键震动", isOn: Binding(
                    get: { settings.enableHaptics },
                    set: { newValue in
                        settings.enableHaptics = newValue
                        enableHapticsMirror = newValue
                        if newValue { haptics.preview(strength: Float(settings.hapticStrength)) }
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
            } footer: {
                Text("拖动滑杆时手机会真实震动，边拖边试，找到合适的力度。")
            }

            // ── 按键音效（功能 7）─────────────────────────
            Section {
                Toggle("按键音效", isOn: Binding(
                    get: { settings.enableKeySound },
                    set: { newValue in
                        settings.enableKeySound = newValue
                        if newValue {
                            KeySoundPreview.play(volume: Float(settings.keySoundVolume))
                        }
                    }
                ))

                if settings.enableKeySound {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("音量")
                            Spacer()
                            Text("\(Int(settings.keySoundVolume * 100))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: keySoundVolumeBinding, in: 0...1, step: 0.05)
                    }
                }
            } header: {
                Text("按键音效")
            } footer: {
                Text("音量调到 50% 时使用系统原生按键音（手感最接近 iOS 原生），偏离 50% 后换成可调音量的合成音。")
            }

            // ── 表情联想（功能 4）─────────────────────────
            Section {
                Toggle("智能表情联想",
                       isOn: binding(\KeyboardSettings.enableEmojiPredict))
                if settings.enableEmojiPredict {
                    Stepper("推荐数量：\(settings.emojiSuggestionCount)",
                            value: Binding(
                                get: { settings.emojiSuggestionCount },
                                set: { settings.emojiSuggestionCount = max(1, min(10, $0)) }
                            ),
                            in: 1...10)
                }
            } header: {
                Text("表情")
            } footer: {
                Text("输入「哈哈」后候选栏出现 😄😂🤣，用的是 iPhone 自带的苹果表情，不需要另装资源。")
            }

            // ── 日期时间（功能 10）───────────────────────
            Section {
                Toggle("日期时间快捷候选",
                       isOn: binding(\KeyboardSettings.enableDateTimeCandidates))
                if settings.enableDateTimeCandidates {
                    Picker("日期格式", selection: Binding(
                        get: { settings.dateFormatPreset },
                        set: { settings.dateFormatPreset = $0 }
                    )) {
                        Text("2026-12-02").tag(0)
                        Text("2026年12月2日").tag(1)
                        Text("12月2日").tag(2)
                        Text("周三").tag(3)
                    }
                }
            } header: {
                Text("日期与时间")
            } footer: {
                Text("在键盘上输入 rq / sj / xq / mr / zt / nz，候选栏直接给出真实日期时间。")
            }

            // ── 学习与记忆（功能 11）─────────────────────
            Section {
                Toggle("词组自动修正记忆",
                       isOn: binding(\KeyboardSettings.enablePhraseHealing))
            } header: {
                Text("学习")
            } footer: {
                Text("输入一组词 → 删掉其中几个字 → 重新输入并选一个新字，键盘会记住「你真正想要的那组词」。\n下次输入同样的拼音，改过的词会排在最前面。")
            }

            // ── 诊断 ──────────────────────────────────────
            Section {
                NavigationLink {
                    StartupLogView()
                } label: {
                    Label("键盘启动日志", systemImage: "doc.text.magnifyingglass")
                }
            } header: {
                Text("诊断")
            } footer: {
                Text("如果键盘切不出来，先来这里看日志。日志会显示扩展执行到了哪一步。")
            }

            // ── 快捷短语 ──────────────────────────────────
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

// MARK: - 音效试听

/// 设置页用的音效试听（不依赖键盘扩展的 KeySound 单例状态）
private enum KeySoundPreview {
    static func play(volume: Float) {
        KeySound.shared.preview(volume: volume)
    }
}

#Preview {
    NavigationStack { SettingsView() }
}

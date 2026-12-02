//
//  KeyboardSettings.swift
//  LokeyT9 Keyboard
//
//  键盘设置。存在 App Group 共享容器里，宿主 App 和键盘扩展都能读写。
//  所有开关都通过 UserDefaults(suiteName:) 同步。
//

import Foundation

public final class KeyboardSettings {

    public enum Keys {
        public static let appGroupID        = "group.com.lokeyt9.keyboard"
        public static let enableJianpin     = "enableJianpin"
        public static let enableFuzzy       = "enableFuzzy"
        public static let enableTraditional = "enableTraditional"
        public static let enableHaptics     = "enableHaptics"
        public static let hapticStrength    = "hapticStrength"
        public static let maxCandidates     = "maxCandidates"
        public static let keyboardHeight    = "keyboardHeight"
        public static let showNumberRow     = "showNumberRow"
        public static let autoCapitalize    = "autoCapitalize"
        public static let periodOnDoubleSpace = "periodOnDoubleSpace"
        public static let enableContextBoost = "enableContextBoost"
        public static let shortcutTable     = "shortcutTable"
    }

    private let defaults: UserDefaults

    public init() {
        self.defaults = UserDefaults(suiteName: Keys.appGroupID) ?? .standard
        registerDefaults()
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.enableJianpin: true,
            Keys.enableFuzzy: false,
            Keys.enableTraditional: false,
            Keys.enableHaptics: true,
            Keys.hapticStrength: 0.6,
            Keys.maxCandidates: 50,
            Keys.keyboardHeight: 260.0,
            Keys.showNumberRow: false,
            Keys.autoCapitalize: true,
            Keys.periodOnDoubleSpace: true,
            Keys.enableContextBoost: true,
        ])
    }

    // MARK: - 属性

    public var enableJianpin: Bool {
        get { defaults.bool(forKey: Keys.enableJianpin) }
        set { defaults.set(newValue, forKey: Keys.enableJianpin) }
    }

    public var enableFuzzy: Bool {
        get { defaults.bool(forKey: Keys.enableFuzzy) }
        set { defaults.set(newValue, forKey: Keys.enableFuzzy) }
    }

    public var enableTraditional: Bool {
        get { defaults.bool(forKey: Keys.enableTraditional) }
        set { defaults.set(newValue, forKey: Keys.enableTraditional) }
    }

    public var enableHaptics: Bool {
        get { defaults.bool(forKey: Keys.enableHaptics) }
        set { defaults.set(newValue, forKey: Keys.enableHaptics) }
    }

    public var hapticStrength: Double {
        get { defaults.double(forKey: Keys.hapticStrength) }
        set { defaults.set(newValue, forKey: Keys.hapticStrength) }
    }

    public var maxCandidates: Int {
        get { defaults.integer(forKey: Keys.maxCandidates) }
        set { defaults.set(newValue, forKey: Keys.maxCandidates) }
    }

    public var keyboardHeight: Double {
        get { defaults.double(forKey: Keys.keyboardHeight) }
        set { defaults.set(newValue, forKey: Keys.keyboardHeight) }
    }

    public var showNumberRow: Bool {
        get { defaults.bool(forKey: Keys.showNumberRow) }
        set { defaults.set(newValue, forKey: Keys.showNumberRow) }
    }

    public var autoCapitalize: Bool {
        get { defaults.bool(forKey: Keys.autoCapitalize) }
        set { defaults.set(newValue, forKey: Keys.autoCapitalize) }
    }

    public var periodOnDoubleSpace: Bool {
        get { defaults.bool(forKey: Keys.periodOnDoubleSpace) }
        set { defaults.set(newValue, forKey: Keys.periodOnDoubleSpace) }
    }

    /// 上下文联想：把上一次上屏词的常见后继提前
    public var enableContextBoost: Bool {
        get { defaults.bool(forKey: Keys.enableContextBoost) }
        set { defaults.set(newValue, forKey: Keys.enableContextBoost) }
    }

    // MARK: - 快捷短语

    /// 快捷短语表：输入 key 自动替换为 value
    /// 例：{"rq": "2026-12-01", "sj": "23:05"}
    public var shortcuts: [String: String] {
        get { defaults.dictionary(forKey: Keys.shortcutTable) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Keys.shortcutTable) }
    }

    /// 动态快捷短语的处理
    public func resolveShortcut(_ key: String) -> String? {
        // 动态短句
        let now = Date()
        let fmt = DateFormatter()
        switch key.lowercased() {
        case "rq", "date":
            fmt.dateFormat = "yyyy-MM-dd"
            return fmt.string(from: now)
        case "sj", "time":
            fmt.dateFormat = "HH:mm"
            return fmt.string(from: now)
        case "xq", "week":
            fmt.locale = Locale(identifier: "zh_CN")
            fmt.dateFormat = "EEEE"
            return fmt.string(from: now)
        default:
            return shortcuts[key]
        }
    }
}

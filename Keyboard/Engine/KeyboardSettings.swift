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

        // 新增：模糊音细项（功能 9：给使用者选择权）
        public static let fuzzyZhZ         = "fuzzyZhZ"
        public static let fuzzyChC         = "fuzzyChC"
        public static let fuzzyShS         = "fuzzyShS"
        public static let fuzzyNL          = "fuzzyNL"
        public static let fuzzyAnAng       = "fuzzyAnAng"
        public static let fuzzyEnEng       = "fuzzyEnEng"
        public static let fuzzyInIng       = "fuzzyInIng"
        public static let fuzzyFenFeng     = "fuzzyFenFeng"

        // 新增：中英混输（功能 1）
        public static let enableMixedInput  = "enableMixedInput"
        public static let englishCaseMode   = "englishCaseMode"

        // 新增：按键上滑出数字（功能 6）
        public static let enableSlideNumbers = "enableSlideNumbers"

        // 新增：按键音效（功能 7）
        public static let enableKeySound    = "enableKeySound"
        public static let keySoundVolume    = "keySoundVolume"

        // 新增：表情联想（功能 4）
        public static let enableEmojiPredict = "enableEmojiPredict"
        public static let emojiSuggestionCount = "emojiSuggestionCount"

        // 新增：日期时间快捷候选（功能 10）
        public static let enableDateTimeCandidates = "enableDateTimeCandidates"
        public static let dateFormatPreset  = "dateFormatPreset"

        // 新增：空格滑动移光标（功能 5）
        public static let enableSpaceCursor = "enableSpaceCursor"

        // 新增：词组整体记忆（功能 11）
        public static let enablePhraseHealing = "enablePhraseHealing"

        // 新增：长句预测（功能 3）
        public static let enableSentencePredict = "enableSentencePredict"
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

            // 模糊音细项：默认全开，但总开关 enableFuzzy 默认关
            Keys.fuzzyZhZ: true,
            Keys.fuzzyChC: true,
            Keys.fuzzyShS: true,
            Keys.fuzzyNL: true,
            Keys.fuzzyAnAng: true,
            Keys.fuzzyEnEng: true,
            Keys.fuzzyInIng: true,
            Keys.fuzzyFenFeng: true,

            Keys.enableMixedInput: true,
            Keys.englishCaseMode: 0,        // 0=首字母大写 1=全大写 2=全小写
            Keys.enableSlideNumbers: true,
            Keys.enableKeySound: false,
            Keys.keySoundVolume: 0.5,
            Keys.enableEmojiPredict: true,
            Keys.emojiSuggestionCount: 6,
            Keys.enableDateTimeCandidates: true,
            Keys.dateFormatPreset: 0,
            Keys.enableSpaceCursor: true,
            Keys.enablePhraseHealing: true,
            Keys.enableSentencePredict: true,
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

    // MARK: - 模糊音细项（功能 9）

    public var fuzzyZhZ: Bool {
        get { defaults.bool(forKey: Keys.fuzzyZhZ) }
        set { defaults.set(newValue, forKey: Keys.fuzzyZhZ) }
    }
    public var fuzzyChC: Bool {
        get { defaults.bool(forKey: Keys.fuzzyChC) }
        set { defaults.set(newValue, forKey: Keys.fuzzyChC) }
    }
    public var fuzzyShS: Bool {
        get { defaults.bool(forKey: Keys.fuzzyShS) }
        set { defaults.set(newValue, forKey: Keys.fuzzyShS) }
    }
    public var fuzzyNL: Bool {
        get { defaults.bool(forKey: Keys.fuzzyNL) }
        set { defaults.set(newValue, forKey: Keys.fuzzyNL) }
    }
    public var fuzzyAnAng: Bool {
        get { defaults.bool(forKey: Keys.fuzzyAnAng) }
        set { defaults.set(newValue, forKey: Keys.fuzzyAnAng) }
    }
    public var fuzzyEnEng: Bool {
        get { defaults.bool(forKey: Keys.fuzzyEnEng) }
        set { defaults.set(newValue, forKey: Keys.fuzzyEnEng) }
    }
    public var fuzzyInIng: Bool {
        get { defaults.bool(forKey: Keys.fuzzyInIng) }
        set { defaults.set(newValue, forKey: Keys.fuzzyInIng) }
    }
    public var fuzzyFenFeng: Bool {
        get { defaults.bool(forKey: Keys.fuzzyFenFeng) }
        set { defaults.set(newValue, forKey: Keys.fuzzyFenFeng) }
    }

    /// 当前启用的模糊规则集合（供 FuzzyPinyin 使用）
    public var fuzzyRuleSet: FuzzyRuleSet {
        FuzzyRuleSet(
            zhZ: enableFuzzy && fuzzyZhZ,
            chC: enableFuzzy && fuzzyChC,
            shS: enableFuzzy && fuzzyShS,
            nL: enableFuzzy && fuzzyNL,
            anAng: enableFuzzy && fuzzyAnAng,
            enEng: enableFuzzy && fuzzyEnEng,
            inIng: enableFuzzy && fuzzyInIng,
            fenFeng: enableFuzzy && fuzzyFenFeng
        )
    }

    // MARK: - 中英混输（功能 1）

    /// 九键里同时出中文候选与英文候选
    public var enableMixedInput: Bool {
        get { defaults.bool(forKey: Keys.enableMixedInput) }
        set { defaults.set(newValue, forKey: Keys.enableMixedInput) }
    }

    /// 0=首字母大写 1=全大写 2=全小写
    public var englishCaseMode: Int {
        get { defaults.integer(forKey: Keys.englishCaseMode) }
        set { defaults.set(newValue, forKey: Keys.englishCaseMode) }
    }

    // MARK: - 按键上滑出数字（功能 6）

    public var enableSlideNumbers: Bool {
        get { defaults.bool(forKey: Keys.enableSlideNumbers) }
        set { defaults.set(newValue, forKey: Keys.enableSlideNumbers) }
    }

    // MARK: - 按键音效（功能 7）

    public var enableKeySound: Bool {
        get { defaults.bool(forKey: Keys.enableKeySound) }
        set { defaults.set(newValue, forKey: Keys.enableKeySound) }
    }

    public var keySoundVolume: Double {
        get { defaults.double(forKey: Keys.keySoundVolume) }
        set { defaults.set(newValue, forKey: Keys.keySoundVolume) }
    }

    // MARK: - 表情联想（功能 4）

    public var enableEmojiPredict: Bool {
        get { defaults.bool(forKey: Keys.enableEmojiPredict) }
        set { defaults.set(newValue, forKey: Keys.enableEmojiPredict) }
    }

    public var emojiSuggestionCount: Int {
        get { defaults.integer(forKey: Keys.emojiSuggestionCount) }
        set { defaults.set(newValue, forKey: Keys.emojiSuggestionCount) }
    }

    // MARK: - 日期时间候选（功能 10）

    public var enableDateTimeCandidates: Bool {
        get { defaults.bool(forKey: Keys.enableDateTimeCandidates) }
        set { defaults.set(newValue, forKey: Keys.enableDateTimeCandidates) }
    }

    /// 0=2026-12-02 1=2026年12月2日 2=12月2日 3=周三
    public var dateFormatPreset: Int {
        get { defaults.integer(forKey: Keys.dateFormatPreset) }
        set { defaults.set(newValue, forKey: Keys.dateFormatPreset) }
    }

    // MARK: - 空格滑动移光标（功能 5）

    public var enableSpaceCursor: Bool {
        get { defaults.bool(forKey: Keys.enableSpaceCursor) }
        set { defaults.set(newValue, forKey: Keys.enableSpaceCursor) }
    }

    // MARK: - 词组整体记忆（功能 11）

    public var enablePhraseHealing: Bool {
        get { defaults.bool(forKey: Keys.enablePhraseHealing) }
        set { defaults.set(newValue, forKey: Keys.enablePhraseHealing) }
    }

    // MARK: - 长句预测（功能 3）

    public var enableSentencePredict: Bool {
        get { defaults.bool(forKey: Keys.enableSentencePredict) }
        set { defaults.set(newValue, forKey: Keys.enableSentencePredict) }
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

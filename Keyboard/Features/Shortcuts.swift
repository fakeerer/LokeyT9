//
//  Shortcuts.swift
//  LokeyT9 Keyboard
//
//  快捷短语：输入特定按键组合后自动替换。
//  例如按 "77"（rr）再按空格 → 日期；"75"（sj）→ 时间。
//
//  实现上挂在输入引擎的"提交"环节：
//  上屏前先检查候选文本是否命中短语表。
//

import Foundation

public struct ShortcutRule {
    public let trigger: String      // 触发拼音（"rq"）
    public let replacement: String  // 替换内容，支持占位符

    public init(trigger: String, replacement: String) {
        self.trigger = trigger
        self.replacement = replacement
    }
}

public enum ShortcutResolver {

    /// 内置动态短语
    public static let builtins: [ShortcutRule] = [
        ShortcutRule(trigger: "rq", replacement: "{date}"),
        ShortcutRule(trigger: "sj", replacement: "{time}"),
        ShortcutRule(trigger: "xq", replacement: "{weekday}"),
        ShortcutRule(trigger: "jintian", replacement: "{date}"),
        ShortcutRule(trigger: "xianzai", replacement: "{time}"),
    ]

    /// 展开占位符
    public static func expand(_ template: String, now: Date = Date()) -> String {
        var out = template
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")

        if out.contains("{date}") {
            fmt.dateFormat = "yyyy-MM-dd"
            out = out.replacingOccurrences(of: "{date}", with: fmt.string(from: now))
        }
        if out.contains("{time}") {
            fmt.dateFormat = "HH:mm"
            out = out.replacingOccurrences(of: "{time}", with: fmt.string(from: now))
        }
        if out.contains("{weekday}") {
            fmt.dateFormat = "EEEE"
            out = out.replacingOccurrences(of: "{weekday}", with: fmt.string(from: now))
        }
        if out.contains("{datetime}") {
            fmt.dateFormat = "yyyy-MM-dd HH:mm"
            out = out.replacingOccurrences(of: "{datetime}", with: fmt.string(from: now))
        }
        return out
    }

    /// 尝试把用户输入的拼音解析为短语
    public static func resolve(pinyin: String, customRules: [ShortcutRule]) -> String? {
        let candidates = (customRules + builtins)

        // 精确匹配
        for rule in candidates where rule.trigger == pinyin {
            return expand(rule.replacement)
        }
        // 前缀匹配（用户可能只打了一半就点空格）
        for rule in candidates where rule.trigger.hasPrefix(pinyin) && pinyin.count >= 2 {
            return expand(rule.replacement)
        }
        return nil
    }
}

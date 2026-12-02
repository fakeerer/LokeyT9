//
//  DateTimeCandidates.swift
//  LokeyT9 Keyboard
//
//  日期与时间快捷候选（功能 10）。
//
//  用户输入「rq」「jt」「xq」这类触发码时，候选栏直接给出真实日期/时间。
//  与快捷短语的区别：这些是动态生成的，随着时钟走，不需要用户预先设置。
//
//  触发码（拼音首字母）：
//    rq / date  → 今天日期
//    jt / time  → 当前时间
//    xq / week  → 星期
//    nz         → 今年（2026年）
//    xz         → 现在（月日 + 时分）
//    mr         → 明天
//    zt         → 昨天
//

import Foundation

public enum DateTimeCandidates {

    /// 判断输入是否是日期时间触发码
    public static func isTrigger(_ input: String) -> Bool {
        return candidates(for: input, preset: 0) != nil
    }

    /// 生成候选列表
    /// - Parameters:
    ///   - input: 用户输入的字母串（小写比较）
    ///   - preset: 日期格式预设 0=2026-12-02 1=2026年12月2日 2=12月2日 3=周三
    /// - Returns: 候选数组；不是触发码时返回 nil
    public static func candidates(for input: String, preset: Int) -> [String]? {
        let key = input.lowercased()
        let now = Date()
        let cal = Calendar(identifier: .gregorian)

        func fmt(_ pattern: String) -> String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = pattern
            return f.string(from: now)
        }

        switch key {
        case "rq", "date", "jintian", "jt":
            var out: [String] = []
            switch preset {
            case 1: out = [fmt("yyyy年M月d日"), fmt("yyyy-MM-dd"), fmt("M月d日")]
            case 2: out = [fmt("M月d日"), fmt("M月d日 EEEE"), fmt("yyyy-MM-dd")]
            case 3: out = [fmt("EEEE"), fmt("M月d日 EEEE"), fmt("yyyy-MM-dd")]
            default: out = [fmt("yyyy-MM-dd"), fmt("yyyy年M月d日"), fmt("M月d日")]
            }
            return out

        case "sj", "time", "xianzai":
            var out = [fmt("HH:mm"), fmt("HH:mm:ss")]
            // 加一句自然语言时间
            let hour = cal.component(.hour, from: now)
            let period: String
            switch hour {
            case 5..<9:   period = "早上"
            case 9..<12:  period = "上午"
            case 12..<14: period = "中午"
            case 14..<18: period = "下午"
            case 18..<23: period = "晚上"
            default:      period = "深夜"
            }
            out.append("\(period)\(fmt("h点mm分"))")
            return out

        case "xq", "week", "xingqi":
            return [fmt("EEEE"), fmt("EEE"), fmt("yyyy年M月d日 EEEE")]

        case "mr", "mingtian":
            let d = cal.date(byAdding: .day, value: 1, to: now) ?? now
            return [format(d, "M月d日"), format(d, "yyyy-MM-dd"), format(d, "EEEE")]

        case "zt", "zuotian":
            let d = cal.date(byAdding: .day, value: -1, to: now) ?? now
            return [format(d, "M月d日"), format(d, "yyyy-MM-dd"), format(d, "EEEE")]

        case "nz", "nian":
            return [fmt("yyyy年"), fmt("yyyy")]

        default:
            return nil
        }
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = pattern
        return f.string(from: date)
    }
}

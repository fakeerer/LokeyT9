//
//  QWERTYLayout.swift
//  LokeyT9 Keyboard
//
//  全键盘布局，严格按参考图还原。
//
//  参考图（1320x1174）实际结构：
//
//   Row 1:  [123]  [,。?!]  [ABC]  [DEF]        [⌫]
//   Row 2:  [#@¥]  [GHI]    [JKL]  [MNO]        [⇧]
//   Row 3:  [ABC]  [PQRS]   [TUV]  [WXYZ]       [🔍]  ← 搜索键跨两行
//   Row 4:  [😀]   [选拼音]  [空格]              [   ]
//   底部:   [🌐]                                    [🎤]
//
//  视觉特征：
//    · 键帽独立大圆角（约 17pt），键间隙约 11pt
//    · 深色底 + 中灰半透明键帽
//    · 搜索键高度 = 两行 + 行间隙
//    · 地球/麦克风是裸图标，无键帽背景
//

import Foundation

/// 一个键的定义
public struct KeyboardKey {
    public enum Kind {
        case character      // 输出字符
        case letterGroup    // 字母组（ABC / DEF ...）
        case shift
        case delete
        case modeSwitch     // 123 / ABC
        case symbolSwitch   // #@¥
        case space
        case ret
        case emoji
        case pinyinSelect
        case globe
        case search
        case mic
        case placeholder
    }

    public let kind: Kind
    public let label: String
    public let output: String
    /// 宽度权重
    public let width: CGFloat
    /// SF Symbol 名（优先于 label）
    public let icon: String?
    /// 是否竖直跨两行
    public let tall: Bool

    public init(kind: Kind,
                label: String = "",
                output: String = "",
                width: CGFloat = 1,
                icon: String? = nil,
                tall: Bool = false) {
        self.kind = kind
        self.label = label
        self.output = output
        self.width = width
        self.icon = icon
        self.tall = tall
    }
}

public enum QWERTYLayout {

    // MARK: - 主布局（参考图 1:1）

    /// 第 1 行
    public static let row0: [KeyboardKey] = [
        KeyboardKey(kind: .modeSwitch, label: "123", width: 1.0),
        KeyboardKey(kind: .character, label: ",。?!", output: "，", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "ABC", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "DEF", width: 1.0),
        KeyboardKey(kind: .delete, width: 1.0, icon: "delete.left"),
    ]

    /// 第 2 行
    public static let row1: [KeyboardKey] = [
        KeyboardKey(kind: .symbolSwitch, label: "#@¥", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "GHI", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "JKL", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "MNO", width: 1.0),
        KeyboardKey(kind: .shift, width: 1.0, icon: "shift"),
    ]

    /// 第 3 行（最后一格是跨两行的搜索键）
    public static let row2: [KeyboardKey] = [
        KeyboardKey(kind: .modeSwitch, label: "ABC", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "PQRS", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "TUV", width: 1.0),
        KeyboardKey(kind: .letterGroup, label: "WXYZ", width: 1.0),
        KeyboardKey(kind: .search, width: 1.0, icon: "magnifyingglass", tall: true),
    ]

    /// 第 4 行
    public static let row3: [KeyboardKey] = [
        KeyboardKey(kind: .emoji, width: 1.0, icon: "face.smiling"),
        KeyboardKey(kind: .pinyinSelect, label: "选拼音", width: 1.25),
        KeyboardKey(kind: .space, label: "空格", width: 2.75),
        KeyboardKey(kind: .placeholder, width: 1.0),
    ]

    /// 底部裸图标条（图里地球在左、麦克风在右）
    public static let bottomBar: [KeyboardKey] = [
        KeyboardKey(kind: .globe, width: 1.0, icon: "globe"),
        KeyboardKey(kind: .mic, width: 1.0, icon: "mic"),
    ]

    public static var rows: [[KeyboardKey]] {
        [row0, row1, row2, row3]
    }

    // MARK: - 数字页

    public static let numberRows: [[KeyboardKey]] = [
        [
            KeyboardKey(kind: .character, label: "1", output: "1"),
            KeyboardKey(kind: .character, label: "2", output: "2"),
            KeyboardKey(kind: .character, label: "3", output: "3"),
            KeyboardKey(kind: .delete, width: 1.0, icon: "delete.left"),
        ],
        [
            KeyboardKey(kind: .character, label: "4", output: "4"),
            KeyboardKey(kind: .character, label: "5", output: "5"),
            KeyboardKey(kind: .character, label: "6", output: "6"),
            KeyboardKey(kind: .modeSwitch, label: "ABC"),
        ],
        [
            KeyboardKey(kind: .character, label: "7", output: "7"),
            KeyboardKey(kind: .character, label: "8", output: "8"),
            KeyboardKey(kind: .character, label: "9", output: "9"),
            KeyboardKey(kind: .symbolSwitch, label: "#+="),
        ],
        [
            KeyboardKey(kind: .symbolSwitch, label: "#+="),
            KeyboardKey(kind: .character, label: "0", output: "0"),
            KeyboardKey(kind: .space, label: "空格", width: 2.0),
        ],
    ]

    // MARK: - 符号页

    public static let symbolRows: [[KeyboardKey]] = [
        makeRow(["，", "。", "？", "！", "、", "：", "；", "“"]),
        makeRow(["”", "（", "）", "《", "》", "【", "】", "…"]),
        makeRow(["@", "#", "¥", "$", "%", "&", "*", "+"]),
        [
            KeyboardKey(kind: .modeSwitch, label: "123", width: 1.4),
            KeyboardKey(kind: .character, label: "=", output: "="),
            KeyboardKey(kind: .character, label: "/", output: "/"),
            KeyboardKey(kind: .character, label: "\\", output: "\\"),
            KeyboardKey(kind: .character, label: "|", output: "|"),
            KeyboardKey(kind: .delete, width: 1.4, icon: "delete.left"),
        ],
    ]

    private static func makeRow(_ symbols: [String]) -> [KeyboardKey] {
        symbols.map { KeyboardKey(kind: .character, label: $0, output: $0) }
    }

    // MARK: - 26 键 QWERTY（备用，逐字母）

    public static let typingRows: [[KeyboardKey]] = [
        "qwertyuiop".map { charKey($0) },
        "asdfghjkl".map { charKey($0) },
        "zxcvbnm".map { charKey($0) },
    ]

    private static func charKey(_ c: Character) -> KeyboardKey {
        KeyboardKey(kind: .character, label: String(c), output: String(c))
    }
}

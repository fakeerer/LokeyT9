//
//  T9GridView.swift
//  LokeyT9 Keyboard
//
//  九宫格主体，严格对齐 iOS 原生中文九键。
//
//  ┌─────────────────────────────────────┐
//  │  1  ,   2 abc   3 def   │ ← 第一行（1 是标点）
//  │  4 ghi  5 jkl   6 mno   │
//  │  7 pqrs 8 tuv   9 wxyz  │
//  ├─────────────────────────────────────┤
//  │ 123  │ ⌨︎(地球) │ 空格(拼音串) │ 换行 │ ⌫ │
//  └─────────────────────────────────────┘
//
//  与原生一致的行为：
//   - 1 键在拼音态是常用标点（，。？），长按出更多
//   - 空格键上会显示当前输入的拼音（"zhong"），点击上屏首候选
//   - 换行键独立存在，形状与删除键对称
//   - 地球键位在左下角（仅当系统有多个键盘时显示）
//

import UIKit

public final class T9GridView: UIView {

    public enum Mode {
        case pinyin    // 拼音九键
        case number    // 数字键盘
        case symbol    // 符号页
    }

    public var onKeyTap: ((String) -> Void)?
    public var onDelete: (() -> Void)?
    public var onSpace: (() -> Void)?
    public var onReturn: (() -> Void)?
    public var onModeSwitch: (() -> Void)?
    public var onDismiss: (() -> Void)?
    public var onGlobe: (() -> Void)?
    public var onPunctuation: ((String) -> Void)?

    private var keyViews: [String: KeyButton] = [:]
    private var currentMode: Mode = .pinyin
    private var appearance: UIUserInterfaceStyle = .light

    private let gridContainer = UIView()
    private let bottomContainer = UIView()

    // 九宫格定义：(数字, 字母, 是否为可用拼音键)
    private static let grid: [(String, String, Bool)] = [
        ("1", "，。？", false),   // 标点键
        ("2", "abc", true),
        ("3", "def", true),
        ("4", "ghi", true),
        ("5", "jkl", true),
        ("6", "mno", true),
        ("7", "pqrs", true),
        ("8", "tuv", true),
        ("9", "wxyz", true),
    ]

    // 符号页映射
    private static let symbolMap: [String: String] = [
        "1": "，", "2": "。", "3": "？",
        "4": "！", "5": "、", "6": "：",
        "7": "；", "8": "“", "9": "”",
    ]

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    // MARK: - 布局

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        gridContainer.translatesAutoresizingMaskIntoConstraints = false
        bottomContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(gridContainer)
        addSubview(bottomContainer)

        let pad = KeyboardTheme.keyboardPadding

        NSLayoutConstraint.activate([
            gridContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
            gridContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
            gridContainer.topAnchor.constraint(equalTo: topAnchor, constant: KeyboardTheme.keySpacing),
            gridContainer.bottomAnchor.constraint(equalTo: bottomContainer.topAnchor,
                                                  constant: -KeyboardTheme.keySpacing),

            bottomContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
            bottomContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
            bottomContainer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            bottomContainer.heightAnchor.constraint(equalToConstant: KeyboardTheme.bottomRowHeight),
        ])

        buildGrid()
        buildBottomRow()
        applyAppearance(appearance, mode: currentMode)
    }

    private func buildGrid() {
        var rows: [[(String, String, Bool)]] = []
        var current: [(String, String, Bool)] = []
        for item in Self.grid {
            current.append(item)
            if current.count == 3 {
                rows.append(current)
                current = []
            }
        }

        var previousRow: UIView?
        for row in rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = KeyboardTheme.keySpacing
            rowStack.distribution = .fillEqually
            rowStack.translatesAutoresizingMaskIntoConstraints = false
            gridContainer.addSubview(rowStack)

            NSLayoutConstraint.activate([
                rowStack.leadingAnchor.constraint(equalTo: gridContainer.leadingAnchor),
                rowStack.trailingAnchor.constraint(equalTo: gridContainer.trailingAnchor),
                rowStack.heightAnchor.constraint(equalToConstant: KeyboardTheme.gridRowHeight),
            ])
            if let prev = previousRow {
                rowStack.topAnchor.constraint(equalTo: prev.bottomAnchor,
                                              constant: KeyboardTheme.keySpacing).isActive = true
            } else {
                rowStack.topAnchor.constraint(equalTo: gridContainer.topAnchor).isActive = true
            }
            previousRow = rowStack

            for (digit, letters, isPinyin) in row {
                let btn = KeyButton()
                btn.translatesAutoresizingMaskIntoConstraints = false
                btn.configure(letter: letters, digit: digit,
                              style: isPinyin ? .letter : .letter,
                              appearance: appearance)
                btn.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
                btn.accessibilityIdentifier = "key_\(digit)"
                rowStack.addArrangedSubview(btn)
                keyViews[digit] = btn
            }
        }

        if let last = previousRow {
            last.bottomAnchor.constraint(equalTo: gridContainer.bottomAnchor).isActive = true
        }
    }

    /// 底部行：与原生九键一致的结构
    /// [123] [地球] [空格] [换行] [删除]
    private func buildBottomRow() {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = KeyboardTheme.keySpacing
        stack.distribution = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        bottomContainer.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bottomContainer.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bottomContainer.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bottomContainer.topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomContainer.bottomAnchor),
        ])

        // 1) 123 切换
        let modeBtn = KeyButton()
        modeBtn.configure(text: "123", style: .function, appearance: appearance)
        modeBtn.addTarget(self, action: #selector(modeTapped), for: .touchUpInside)
        modeBtn.translatesAutoresizingMaskIntoConstraints = false
        modeBtn.widthAnchor.constraint(equalToConstant: 46).isActive = true
        stack.addArrangedSubview(modeBtn)
        keyViews["mode"] = modeBtn

        // 2) 地球（切换输入法）
        let globeBtn = KeyButton()
        globeBtn.configure(symbol: UIImage(systemName: "globe"), style: .function, appearance: appearance)
        globeBtn.addTarget(self, action: #selector(globeTapped), for: .touchUpInside)
        globeBtn.translatesAutoresizingMaskIntoConstraints = false
        globeBtn.widthAnchor.constraint(equalToConstant: 46).isActive = true
        stack.addArrangedSubview(globeBtn)
        keyViews["globe"] = globeBtn

        // 3) 空格（弹性宽度，显示拼音串）
        let spaceBtn = KeyButton()
        spaceBtn.configure(letter: "空格", digit: nil, style: .letter, appearance: appearance)
        spaceBtn.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)
        stack.addArrangedSubview(spaceBtn)
        keyViews["space"] = spaceBtn

        // 4) 换行
        let returnBtn = KeyButton()
        returnBtn.configure(symbol: UIImage(systemName: "return"), style: .function, appearance: appearance)
        returnBtn.addTarget(self, action: #selector(returnTapped), for: .touchUpInside)
        returnBtn.translatesAutoresizingMaskIntoConstraints = false
        returnBtn.widthAnchor.constraint(equalToConstant: 46).isActive = true
        stack.addArrangedSubview(returnBtn)
        keyViews["return"] = returnBtn

        // 5) 删除
        let deleteBtn = KeyButton()
        deleteBtn.configure(symbol: UIImage(systemName: "delete.left"), style: .function, appearance: appearance)
        deleteBtn.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        deleteBtn.translatesAutoresizingMaskIntoConstraints = false
        deleteBtn.widthAnchor.constraint(equalToConstant: 46).isActive = true
        stack.addArrangedSubview(deleteBtn)
        keyViews["delete"] = deleteBtn
    }

    // MARK: - 对外接口

    /// 空格键上显示的拼音串（原生行为：显示当前输入）
    public func updateSpaceKeyDisplay(_ text: String) {
        guard currentMode == .pinyin else { return }
        let show = text.isEmpty ? "空格" : text
        keyViews["space"]?.configure(letter: show, digit: nil, style: .letter, appearance: appearance)
    }

    public func applyAppearance(_ style: UIUserInterfaceStyle, mode: Mode) {
        appearance = style
        currentMode = mode
        backgroundColor = KeyboardTheme.keyboardBackground(for: style)
        for (_, btn) in keyViews {
            btn.setAppearance(style)
        }
        updateModeDisplay()
    }

    private func updateModeDisplay() {
        switch currentMode {
        case .pinyin:
            for (digit, letters, _) in Self.grid {
                keyViews[digit]?.configure(letter: letters, digit: digit,
                                           style: .letter, appearance: appearance)
            }
            keyViews["space"]?.configure(letter: "空格", digit: nil, style: .letter, appearance: appearance)
            keyViews["mode"]?.configure(text: "123", style: .function, appearance: appearance)

        case .number:
            for (digit, _, _) in Self.grid {
                keyViews[digit]?.configure(text: digit, style: .letter, appearance: appearance)
            }
            keyViews["space"]?.configure(text: "空格", style: .letter, appearance: appearance)
            keyViews["mode"]?.configure(text: "拼音", style: .function, appearance: appearance)

        case .symbol:
            for (digit, _, _) in Self.grid {
                let sym = Self.symbolMap[digit] ?? ""
                keyViews[digit]?.configure(text: sym, style: .letter, appearance: appearance)
            }
            keyViews["space"]?.configure(text: "空格", style: .letter, appearance: appearance)
            keyViews["mode"]?.configure(text: "拼音", style: .function, appearance: appearance)
        }
    }

    // MARK: - 事件

    @objc private func keyTapped(_ sender: KeyButton) {
        guard let id = sender.accessibilityIdentifier,
              let digit = id.split(separator: "_").last.map(String.init) else { return }

        switch currentMode {
        case .pinyin:
            if digit == "1" {
                // 1 键在拼音态是标点
                onPunctuation?("，")
            } else {
                onKeyTap?(digit)
            }
        case .number:
            onKeyTap?(digit)
        case .symbol:
            if let sym = Self.symbolMap[digit] { onPunctuation?(sym) }
        }
    }

    @objc private func modeTapped() { onModeSwitch?() }
    @objc private func spaceTapped() { onSpace?() }
    @objc private func deleteTapped() { onDelete?() }
    @objc private func returnTapped() { onReturn?() }
    @objc private func globeTapped() { onGlobe?() }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        return index >= 0 && index < count ? self[index] : nil
    }
}

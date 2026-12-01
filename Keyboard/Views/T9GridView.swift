//
//  T9GridView.swift
//  LokeyT9 Keyboard
//
//  九宫格主体。
//
//  布局（与 iOS 系统九键一致）：
//
//      ┌───┬───┬───┐
//      │ 1 │ 2 │ 3 │     ← 数字页时显示符号；拼音页时 1-9 是字母
//      ├───┼───┼───┤
//      │ 4 │ 5 │ 6 │
//      ├───┼───┼───┤
//      │ 7 │ 8 │ 9 │
//      ├───┴───┴───┤
//      │ 🌐 0 ⌫ │     ← 底部功能行
//      └───────────┘
//
//  拼音状态下：
//      2=abc  3=def
//      4=ghi  5=jkl  6=mno
//      7=pqrs 8=tuv  9=wxyz
//      1=标点，0=空格
//

import UIKit

public final class T9GridView: UIView {

    public enum Mode {
        case pinyin    // 拼音九键
        case number    // 数字键盘
        case symbol    // 符号页
    }

    public var onKeyTap: ((String) -> Void)?      // 字母/数字
    public var onDelete: (() -> Void)?
    public var onSpace: (() -> Void)?
    public var onReturn: (() -> Void)?
    public var onModeSwitch: (() -> Void)?        // 切换 ABC / 123 / #
    public var onDismiss: (() -> Void)?           // 收起键盘
    public var onPunctuation: ((String) -> Void)?

    private var keyViews: [String: KeyButton] = [:]
    private var currentMode: Mode = .pinyin
    private var appearance: UIUserInterfaceStyle = .light

    private let gridContainer = UIView()
    private let bottomContainer = UIView()

    // 九宫格定义：(数字, 字母)
    private static let grid: [(String, String)] = [
        ("1", ""), ("2", "abc"), ("3", "def"),
        ("4", "ghi"), ("5", "jkl"), ("6", "mno"),
        ("7", "pqrs"), ("8", "tuv"), ("9", "wxyz"),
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

        NSLayoutConstraint.activate([
            gridContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            gridContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            gridContainer.topAnchor.constraint(equalTo: topAnchor),
            gridContainer.bottomAnchor.constraint(equalTo: bottomContainer.topAnchor, constant: -KeyboardTheme.keySpacing),

            bottomContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            bottomContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            bottomContainer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            bottomContainer.heightAnchor.constraint(equalToConstant: KeyboardTheme.bottomRowHeight),
        ])

        buildGrid()
        buildBottomRow()
        applyAppearance(appearance, mode: currentMode)
    }

    private func buildGrid() {
        var rows: [[String]] = []
        var current: [String] = []

        for (digit, _) in Self.grid {
            current.append(digit)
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

            for digit in row {
                let btn = KeyButton()
                btn.translatesAutoresizingMaskIntoConstraints = false
                let letters = Self.grid.first { $0.0 == digit }?.1 ?? ""
                btn.configure(letter: letters, digit: digit, style: .letter, appearance: appearance)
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

    private func buildBottomRow() {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = KeyboardTheme.keySpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        bottomContainer.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bottomContainer.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bottomContainer.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bottomContainer.topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomContainer.bottomAnchor),
        ])

        // 左：切换符号/数字
        let modeBtn = KeyButton()
        modeBtn.configure(text: "123", style: .function, appearance: appearance)
        modeBtn.addTarget(self, action: #selector(modeTapped), for: .touchUpInside)
        modeBtn.translatesAutoresizingMaskIntoConstraints = false
        modeBtn.widthAnchor.constraint(equalToConstant: 52).isActive = true
        stack.addArrangedSubview(modeBtn)
        keyViews["mode"] = modeBtn

        // 中：0 / 空格
        let zeroBtn = KeyButton()
        zeroBtn.configure(letter: "空格", digit: nil, style: .letter, appearance: appearance)
        zeroBtn.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)
        stack.addArrangedSubview(zeroBtn)
        keyViews["space"] = zeroBtn

        // 右：删除
        let deleteBtn = KeyButton()
        let delImage = UIImage(systemName: "delete.left")
        deleteBtn.configure(symbol: delImage, style: .function, appearance: appearance)
        deleteBtn.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        deleteBtn.translatesAutoresizingMaskIntoConstraints = false
        deleteBtn.widthAnchor.constraint(equalToConstant: 52).isActive = true
        stack.addArrangedSubview(deleteBtn)
        keyViews["delete"] = deleteBtn

        // 最右：收起键盘
        let dismissBtn = KeyButton()
        let downImage = UIImage(systemName: "keyboard.chevron.compact.down")
        dismissBtn.configure(symbol: downImage, style: .function, appearance: appearance)
        dismissBtn.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)
        dismissBtn.translatesAutoresizingMaskIntoConstraints = false
        dismissBtn.widthAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(dismissBtn)
        keyViews["dismiss"] = dismissBtn
    }

    // MARK: - 外观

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
            for (digit, letters) in Self.grid {
                keyViews[digit]?.configure(letter: letters, digit: digit, style: .letter, appearance: appearance)
            }
            keyViews["space"]?.configure(letter: "空格", digit: nil, style: .letter, appearance: appearance)
            keyViews["mode"]?.configure(text: "123", style: .function, appearance: appearance)
        case .number:
            let numbers: [(String, String)] = [
                ("1", ""), ("2", ""), ("3", ""),
                ("4", ""), ("5", ""), ("6", ""),
                ("7", ""), ("8", ""), ("9", ""),
            ]
            for (digit, _) in numbers {
                keyViews[digit]?.configure(text: digit, style: .letter, appearance: appearance)
            }
            keyViews["space"]?.configure(text: "空格", style: .letter, appearance: appearance)
            keyViews["mode"]?.configure(text: "拼音", style: .function, appearance: appearance)
        case .symbol:
            let symbols: [(String, String)] = [
                (",", ""), (".", ""), ("?", ""),
                ("!", ""), ("'", ""), ("\"", ""),
                (":", ""), (";", ""), ("@", ""),
            ]
            for (idx, (digit, _)) in Self.grid.enumerated() {
                let sym = symbols[safe: idx]?.0 ?? ""
                keyViews[digit]?.configure(text: sym, style: .letter, appearance: appearance)
            }
        }
    }

    // MARK: - 事件

    @objc private func keyTapped(_ sender: KeyButton) {
        guard let id = sender.accessibilityIdentifier,
              let digit = id.split(separator: "_").last.map(String.init) else { return }
        switch currentMode {
        case .pinyin:
            onKeyTap?(digit)
        case .number:
            onKeyTap?(digit)
        case .symbol:
            let map: [String: String] = [
                "1": ",", "2": ".", "3": "?",
                "4": "!", "5": "'", "6": "\"",
                "7": ":", "8": ";", "9": "@",
            ]
            if let sym = map[digit] { onPunctuation?(sym) }
        }
    }

    @objc private func modeTapped() {
        onModeSwitch?()
    }

    @objc private func spaceTapped() {
        onSpace?()
    }

    @objc private func deleteTapped() {
        onDelete?()
    }

    @objc private func dismissTapped() {
        onDismiss?()
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        return index >= 0 && index < count ? self[index] : nil
    }
}

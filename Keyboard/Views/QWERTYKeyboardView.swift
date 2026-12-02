//
//  QWERTYKeyboardView.swift
//  LokeyT9 Keyboard
//
//  全键盘视图，按参考图还原。
//
//  布局：
//    4 行键帽 + 1 行底部裸图标
//    搜索键竖直跨第 3、4 行
//
//  视觉：
//    深色底盘，键帽中灰半透明，独立大圆角（17pt），
//    键间隙 11pt，键帽高度约 82pt（图中比例）。
//

import UIKit

public final class QWERTYKeyboardView: UIView {

    // MARK: - 回调

    public var onKey: ((KeyboardKey) -> Void)?
    public var onLetterGroup: ((String) -> Void)?
    public var onDelete: (() -> Void)?
    public var onDeleteLongPress: (() -> Void)?
    public var onSpace: (() -> Void)?
    public var onReturn: (() -> Void)?
    public var onModeSwitch: (() -> Void)?
    public var onSymbolSwitch: (() -> Void)?
    public var onShift: (() -> Void)?
    public var onEmoji: (() -> Void)?
    public var onPinyinSelect: (() -> Void)?
    public var onGlobe: (() -> Void)?
    public var onSearch: (() -> Void)?
    public var onMic: (() -> Void)?
    /// 空格滑动移动光标
    public var onCursorMove: ((Int) -> Void)?

    // MARK: - 状态

    public enum Page {
        case letters
        case numbers
        case symbols
        case typing     // 26 键逐字母
    }

    public private(set) var page: Page = .letters
    private var appearance: UIUserInterfaceStyle = .dark
    private var shiftOn = false
    private var spaceCursorEnabled = true

    // MARK: - 子视图

    private let contentStack = UIStackView()
    private var spaceButton: KeyButton?
    private var lastPanX: CGFloat = 0

    // MARK: - 尺寸

    private struct Metrics {
        static let keyHeight: CGFloat = 82
        static let rowGap: CGFloat = 11
        static let sidePad: CGFloat = 11
        static let keyCorner: CGFloat = 17
        static let bottomBarHeight: CGFloat = 52
        static let fontSize: CGFloat = 26
    }

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = Theme.keyboardBackground(for: appearance)

        contentStack.axis = .vertical
        contentStack.spacing = Metrics.rowGap
        contentStack.distribution = .fill
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor,
                                                  constant: Metrics.sidePad),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor,
                                                   constant: -Metrics.sidePad),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor,
                                                 constant: -4),
        ])

        // 跟随系统外观
        observeTraitChanges()
        rebuild()
    }

    // MARK: - 自动跟随白天/黑夜

    private func observeTraitChanges() {
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                (view: QWERTYKeyboardView, _) in
                view.applyAppearance(view.traitCollection.userInterfaceStyle)
            }
        }
        // iOS 16 及以下走 traitCollectionDidChange
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard #unavailable(iOS 17.0) else { return }
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyAppearance(traitCollection.userInterfaceStyle)
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            // 首次上屏时按当前系统外观定色
            applyAppearance(traitCollection.userInterfaceStyle)
        }
    }

    // MARK: - 构建

    private func rebuild() {
        contentStack.arrangedSubviews.forEach {
            contentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        spaceButton = nil

        switch page {
        case .letters:
            buildLetterPage()
        case .typing:
            buildTypingPage()
        case .numbers:
            buildGridPage(QWERTYLayout.numberRows, minHeight: Metrics.keyHeight)
        case .symbols:
            buildGridPage(QWERTYLayout.symbolRows, minHeight: 62)
        }
    }

    /// 参考图主页面：4 行键 + 底部裸图标
    private func buildLetterPage() {
        let rows = QWERTYLayout.rows

        // 记录搜索键所在行（第 3 行），需要跨到第 4 行
        var searchButton: KeyButton?
        var rowStacks: [UIStackView] = []

        for (rowIndex, keys) in rows.enumerated() {
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.spacing = Metrics.rowGap
            stack.distribution = .fill
            stack.translatesAutoresizingMaskIntoConstraints = false

            for key in keys {
                // 跨行键在本行先占位，稍后单独约束
                if key.tall {
                    let spacer = UIView()
                    spacer.translatesAutoresizingMaskIntoConstraints = false
                    stack.addArrangedSubview(spacer)
                    spacer.widthAnchor.constraint(
                        equalTo: stack.widthAnchor,
                        multiplier: weightRatio(key.width, in: keys)
                    ).isActive = true
                    continue
                }

                let btn = makeButton(for: key)
                stack.addArrangedSubview(btn)
                if key.kind != .placeholder {
                    btn.widthAnchor.constraint(
                        equalTo: stack.widthAnchor,
                        multiplier: weightRatio(key.width, in: keys)
                    ).isActive = true
                } else {
                    btn.widthAnchor.constraint(
                        equalTo: stack.widthAnchor,
                        multiplier: weightRatio(key.width, in: keys)
                    ).isActive = true
                }
                if key.kind == .space { spaceButton = btn }
                if key.kind == .search { searchButton = btn }
            }

            contentStack.addArrangedSubview(stack)
            stack.heightAnchor.constraint(equalToConstant: Metrics.keyHeight).isActive = true
            rowStacks.append(stack)

            // 搜索键：在第 3 行创建，跨到第 4 行
            if let searchKey = keys.first(where: { $0.tall }), rowIndex == 2 {
                let btn = makeButton(for: searchKey)
                btn.translatesAutoresizingMaskIntoConstraints = false
                addSubview(btn)
                // 定位到第 3 行右侧，高度 = 两行 + 间隙
                NSLayoutConstraint.activate([
                    btn.trailingAnchor.constraint(equalTo: contentStack.trailingAnchor),
                    btn.leadingAnchor.constraint(
                        equalTo: contentStack.trailingAnchor,
                        constant: -(contentStack.bounds.width * weightRatio(searchKey.width, in: keys))
                    ),
                    btn.topAnchor.constraint(equalTo: stack.topAnchor),
                    btn.heightAnchor.constraint(
                        equalToConstant: Metrics.keyHeight * 2 + Metrics.rowGap
                    ),
                ])
                searchButton = btn
            }
        }

        // 底部裸图标条
        let bar = UIStackView()
        bar.axis = .horizontal
        bar.distribution = .equalSpacing
        bar.translatesAutoresizingMaskIntoConstraints = false

        for key in QWERTYLayout.bottomBar {
            let btn = UIButton(type: .system)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.tintColor = .white
            if let icon = key.icon {
                btn.setImage(UIImage(systemName: icon,
                                     withConfiguration: UIImage.SymbolConfiguration(
                                        pointSize: 26, weight: .regular)), for: .normal)
            }
            btn.addAction(UIAction { [weak self] _ in
                self?.handleBottomBar(key)
            }, for: .touchUpInside)
            // 加大点击区
            btn.widthAnchor.constraint(equalToConstant: 60).isActive = true
            btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
            bar.addArrangedSubview(btn)
        }

        contentStack.addArrangedSubview(bar)
        bar.heightAnchor.constraint(equalToConstant: Metrics.bottomBarHeight).isActive = true
    }

    /// 26 键逐字母页
    private func buildTypingPage() {
        for (i, keys) in QWERTYLayout.typingRows.enumerated() {
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.spacing = 6
            stack.distribution = .fillEqually
            stack.translatesAutoresizingMaskIntoConstraints = false

            // 第 2、3 行左右留白，模仿真机 QWERTY
            if i == 1 {
                stack.layoutMargins = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
                stack.isLayoutMarginsRelativeArrangement = true
            } else if i == 2 {
                stack.layoutMargins = UIEdgeInsets(top: 0, left: 40, bottom: 0, right: 40)
                stack.isLayoutMarginsRelativeArrangement = true
            }

            for key in keys {
                let btn = makeButton(for: key)
                stack.addArrangedSubview(btn)
            }
            contentStack.addArrangedSubview(stack)
            stack.heightAnchor.constraint(equalToConstant: Metrics.keyHeight).isActive = true
        }

        // 最后一行：ABC + 空格 + 删除
        let last = UIStackView()
        last.axis = .horizontal
        last.spacing = 6
        last.distribution = .fill
        last.translatesAutoresizingMaskIntoConstraints = false

        let modeBtn = makeButton(for: KeyboardKey(kind: .modeSwitch, label: "ABC", width: 1))
        last.addArrangedSubview(modeBtn)
        modeBtn.widthAnchor.constraint(equalTo: last.widthAnchor, multiplier: 0.22).isActive = true

        let space = makeButton(for: KeyboardKey(kind: .space, label: "空格", width: 1))
        last.addArrangedSubview(space)
        spaceButton = space

        let del = makeButton(for: KeyboardKey(kind: .delete, width: 1, icon: "delete.left"))
        last.addArrangedSubview(del)
        del.widthAnchor.constraint(equalTo: last.widthAnchor, multiplier: 0.22).isActive = true

        contentStack.addArrangedSubview(last)
        last.heightAnchor.constraint(equalToConstant: Metrics.keyHeight).isActive = true

        let bar = UIStackView()
        bar.axis = .horizontal
        bar.distribution = .equalSpacing
        bar.translatesAutoresizingMaskIntoConstraints = false
        for key in QWERTYLayout.bottomBar {
            let btn = UIButton(type: .system)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.tintColor = .white
            if let icon = key.icon {
                btn.setImage(UIImage(systemName: icon,
                                     withConfiguration: UIImage.SymbolConfiguration(
                                        pointSize: 26, weight: .regular)), for: .normal)
            }
            btn.addAction(UIAction { [weak self] _ in
                self?.handleBottomBar(key)
            }, for: .touchUpInside)
            btn.widthAnchor.constraint(equalToConstant: 60).isActive = true
            btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
            bar.addArrangedSubview(btn)
        }
        contentStack.addArrangedSubview(bar)
        bar.heightAnchor.constraint(equalToConstant: Metrics.bottomBarHeight).isActive = true
    }

    /// 数字 / 符号页
    private func buildGridPage(_ rows: [[KeyboardKey]], minHeight: CGFloat) {
        for keys in rows {
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.spacing = Metrics.rowGap
            stack.distribution = .fillEqually
            stack.translatesAutoresizingMaskIntoConstraints = false

            for key in keys {
                let btn = makeButton(for: key)
                stack.addArrangedSubview(btn)
                if key.kind == .space { spaceButton = btn }
            }
            contentStack.addArrangedSubview(stack)
            stack.heightAnchor.constraint(equalToConstant: minHeight).isActive = true
        }
    }

    // MARK: - 按键工厂

    private func weightRatio(_ w: CGFloat, in keys: [KeyboardKey]) -> CGFloat {
        let total = keys.reduce(0) { $0 + $1.width }
        guard total > 0 else { return 0 }
        return w / total
    }

    private func makeButton(for key: KeyboardKey) -> KeyButton {
        let btn = KeyButton()
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.qwertyStyle = true
        btn.setQWERTYAppearance(appearance)

        if let icon = key.icon {
            btn.setQWERTYIcon(UIImage(systemName: icon,
                                      withConfiguration: UIImage.SymbolConfiguration(
                                        pointSize: 24, weight: .regular)))
        } else {
            btn.setQWERTYTitle(key.label, fontSize: fontFor(key))
        }

        btn.accessibilityIdentifier = "qk_\(key.label)"

        // 点击
        btn.addAction(UIAction { [weak self] _ in
            self?.dispatch(key)
        }, for: .touchUpInside)

        // 删除长按连续删
        if key.kind == .delete {
            let lp = UILongPressGestureRecognizer(target: self, action: #selector(deleteLongPressed(_:)))
            lp.minimumPressDuration = 0.35
            btn.addGestureRecognizer(lp)
        }

        // 空格左右滑动移光标
        if key.kind == .space {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(spacePanned(_:)))
            pan.maximumNumberOfTouches = 1
            pan.cancelsTouchesInView = false
            btn.addGestureRecognizer(pan)
        }

        return btn
    }

    private func fontFor(_ key: KeyboardKey) -> CGFloat {
        switch key.kind {
        case .letterGroup, .character:
            return key.label.count >= 4 ? 20 : Metrics.fontSize
        case .space, .pinyinSelect:
            return 20
        default:
            return 18
        }
    }

    private func handleBottomBar(_ key: KeyboardKey) {
        switch key.kind {
        case .globe: onGlobe?()
        case .mic:   onMic?()
        default: break
        }
    }

    private func dispatch(_ key: KeyboardKey) {
        switch key.kind {
        case .letterGroup:
            onLetterGroup?(key.label)
        case .character:
            onKey?(key)
        case .delete:
            onDelete?()
        case .space:
            onSpace?()
        case .ret:
            onReturn?()
        case .modeSwitch:
            onModeSwitch?()
        case .symbolSwitch:
            onSymbolSwitch?()
        case .shift:
            toggleShift()
        case .emoji:
            onEmoji?()
        case .pinyinSelect:
            onPinyinSelect?()
        case .globe:
            onGlobe?()
        case .search:
            onSearch?()
        case .mic:
            onMic?()
        case .placeholder:
            break
        }
    }

    private func toggleShift() {
        shiftOn.toggle()
        onShift?()
    }

    // MARK: - 手势

    private static let pointsPerChar: CGFloat = 9

    @objc private func spacePanned(_ g: UIPanGestureRecognizer) {
        guard spaceCursorEnabled else { return }
        switch g.state {
        case .began:
            lastPanX = 0
        case .changed:
            let tx = g.translation(in: self).x
            let steps = Int((tx - lastPanX) / Self.pointsPerChar)
            if steps != 0 {
                lastPanX += CGFloat(steps) * Self.pointsPerChar
                onCursorMove?(steps)
            }
        default:
            lastPanX = 0
        }
    }

    @objc private func deleteLongPressed(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        onDeleteLongPress?()
    }

    // MARK: - 对外

    public func setPage(_ p: Page) {
        page = p
        rebuild()
    }

    public func setShiftState(_ on: Bool) {
        shiftOn = on
    }

    public func setSpaceCursorEnabled(_ enabled: Bool) {
        spaceCursorEnabled = enabled
    }

    public func applyAppearance(_ style: UIUserInterfaceStyle) {
        appearance = style
        backgroundColor = Theme.keyboardBackground(for: style)

        // 遍历所有层级的 KeyButton
        applyAppearance(to: self, style: style)
    }

    private func applyAppearance(to view: UIView, style: UIUserInterfaceStyle) {
        if let btn = view as? KeyButton {
            btn.setQWERTYAppearance(style)
        }
        for sub in view.subviews {
            applyAppearance(to: sub, style: style)
        }
    }
}

// MARK: - 主题色（苹果官方键盘双套色）
//
// 取色依据：iOS 系统键盘实测值。
//   元素        深色        浅色
//   底盘        #1C1C1E     #D1D3D9
//   字母键      #636366     #FFFFFF
//   功能键      #404042     #ADAFB5
//   字色        #FFFFFF     #000000
//
// 参考图是深色模式，浅色列是按同一套语义推出的官方对应色。

enum Theme {
    /// 键盘底盘
    static func keyboardBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1.0)   // #1C1C1E
        default:
            return UIColor(red: 0.82, green: 0.83, blue: 0.85, alpha: 1.0)   // #D1D3D9
        }
    }

    /// 字母 / 数字键帽
    static func keyBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.39, green: 0.39, blue: 0.40, alpha: 1.0)   // #636366
        default:
            return .white
        }
    }

    /// 功能键帽（删除、切换、回车）
    static func functionKeyBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.25, green: 0.25, blue: 0.26, alpha: 1.0)   // #404042
        default:
            return UIColor(red: 0.68, green: 0.69, blue: 0.71, alpha: 1.0)   // #ADAFB5
        }
    }

    /// 按键文字 / 图标
    static func title(for style: UIUserInterfaceStyle) -> UIColor {
        style == .dark ? .white : .black
    }

    /// 按下高亮
    static func highlight(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.52, green: 0.52, blue: 0.54, alpha: 1.0)
        default:
            return UIColor(white: 0.80, alpha: 1.0)
        }
    }
}

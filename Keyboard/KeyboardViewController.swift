//
//  KeyboardViewController.swift
//  LokeyT9 Keyboard
//
//  键盘扩展主入口。
//  职责：
//    1. 建立视图层级（候选栏 + 九宫格）
//    2. 把按键事件转给 T9Engine
//    3. 把候选结果上屏到宿主 App（textDocumentProxy）
//    4. 处理布局、外观、高度
//

import UIKit

public final class KeyboardViewController: UIInputViewController {

    // MARK: - 依赖

    private var engine: T9Engine!
    private var settings: KeyboardSettings!
    private var userLexicon: UserLexicon!
    private var lexicon: Lexicon!

    // MARK: - 视图

    private let candidateBar = CandidateBar()
    private let gridView = T9GridView()
    private let rootView = UIStackView()

    // MARK: - 状态

    private var currentMode: T9GridView.Mode = .pinyin
    private var heightConstraint: NSLayoutConstraint?
    private var lastSpaceTime: TimeInterval = 0
    /// 上一次上屏的词，用于上下文搭配记录
    private var lastCommittedWord: String = ""

    // MARK: - 生命周期

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupDependencies()
        setupViews()
        observeAppearance()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyAppearance()
        gridView.applyAppearance(traitCollection.userInterfaceStyle, mode: currentMode)
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateHeight()
    }

    // MARK: - 依赖初始化

    private func setupDependencies() {
        settings = KeyboardSettings()

        let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: KeyboardSettings.Keys.appGroupID)
        userLexicon = UserLexicon(containerURL: container)

        lexicon = Lexicon()
        loadLexicon()

        engine = T9Engine(lexicon: lexicon, userLexicon: userLexicon, settings: settings)
        engine.onCandidatesChanged = { [weak self] in
            self?.refreshCandidates()
        }
    }

    private func loadLexicon() {
        // 1. 优先加载打包在扩展里的 sqlite 词库
        if let url = Bundle.main.url(forResource: "lexicon", withExtension: "sqlite") {
            do {
                try lexicon.load(databaseURL: url)
                return
            } catch {
                // 落到内置小词库
            }
        }
        // 2. 回退：内置常用词（保证键盘永远可用）
        lexicon.load(entries: BuiltinLexicon.entries)
    }

    // MARK: - 视图搭建

    private func setupViews() {
        view.backgroundColor = KeyboardTheme.keyboardBackground(for: traitCollection.userInterfaceStyle)

        rootView.axis = .vertical
        rootView.spacing = 0
        rootView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(rootView)

        NSLayoutConstraint.activate([
            rootView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            rootView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            rootView.topAnchor.constraint(equalTo: view.topAnchor),
            rootView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])

        rootView.addArrangedSubview(candidateBar)
        rootView.addArrangedSubview(gridView)

        // 事件绑定
        candidateBar.onSelect = { [weak self] index in
            self?.commitCandidate(at: index)
        }
        candidateBar.onSelectPinyin = { [weak self] in
            self?.commitRawInput()
        }

        gridView.onKeyTap = { [weak self] digit in
            self?.handleDigit(digit)
        }
        gridView.onDelete = { [weak self] in
            self?.handleDelete()
        }
        gridView.onSpace = { [weak self] in
            self?.handleSpace()
        }
        gridView.onReturn = { [weak self] in
            self?.handleReturn()
        }
        gridView.onModeSwitch = { [weak self] in
            self?.cycleMode()
        }
        gridView.onGlobe = { [weak self] in
            self?.advanceToNextInputMode()
        }
        gridView.onDismiss = { [weak self] in
            self?.hideKeyboard()
        }
        gridView.onPunctuation = { [weak self] symbol in
            self?.handlePunctuation(symbol)
        }

        refreshCandidates()
    }

    private func observeAppearance() {
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: KeyboardViewController, _) in
                vc.applyAppearance()
                vc.gridView.applyAppearance(vc.traitCollection.userInterfaceStyle, mode: vc.currentMode)
            }
        }
        // iOS 16 及以下：traitCollectionDidChange 里处理
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard #unavailable(iOS 17.0) else { return }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyAppearance()
            gridView.applyAppearance(traitCollection.userInterfaceStyle, mode: currentMode)
        }
    }

    private func applyAppearance() {
        view.backgroundColor = KeyboardTheme.keyboardBackground(for: traitCollection.userInterfaceStyle)
        if let height = settings?.keyboardHeight {
            heightConstraint?.constant = CGFloat(height)
        }
    }

    private func updateHeight() {
        if heightConstraint == nil {
            let h = view.heightAnchor.constraint(equalToConstant: KeyboardTheme.totalHeight)
            h.priority = .defaultHigh
            h.isActive = true
            heightConstraint = h
        }
        heightConstraint?.constant = max(216, KeyboardTheme.totalHeight)
    }

    // MARK: - 输入处理

    private func handleDigit(_ digit: String) {
        guard let ch = digit.first else { return }
        engine.input(digit: ch)
    }

    private func handleDelete() {
        // 有拼音时先删拼音，否则删宿主 App 里的字符
        if !engine.deleteBackward() {
            textDocumentProxy.deleteBackward()
        }
    }

    private func handleSpace() {
        // 有候选：上屏第一个
        if let text = engine.commitFirstCandidate() {
            commit(text)
            return
        }
        // 没有候选：检查双击空格加句号
        let now = Date().timeIntervalSince1970
        if settings.periodOnDoubleSpace && (now - lastSpaceTime) < 0.5 {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText("。")
            lastSpaceTime = 0
            return
        }
        textDocumentProxy.insertText(" ")
        lastSpaceTime = now
    }

    private func handleReturn() {
        if let text = engine.commitFirstCandidate() {
            commit(text)
        }
        textDocumentProxy.insertText("\n")
    }

    /// 标点：先把待选拼音上屏，再插标点（与原生一致）
    private func handlePunctuation(_ symbol: String) {
        if let text = engine.commitFirstCandidate() {
            commit(text)
        }
        textDocumentProxy.insertText(symbol)
    }

    private func cycleMode() {
        switch currentMode {
        case .pinyin:
            currentMode = .symbol
            gridView.applyAppearance(traitCollection.userInterfaceStyle, mode: .symbol)
        case .symbol:
            currentMode = .number
            gridView.applyAppearance(traitCollection.userInterfaceStyle, mode: .number)
        case .number:
            currentMode = .pinyin
            gridView.applyAppearance(traitCollection.userInterfaceStyle, mode: .pinyin)
        }
    }

    /// 注意：不能叫 dismissKeyboard()，那会和 UIInputViewController 自带方法撞名。
    private func hideKeyboard() {
        advanceToNextInputMode()
    }

    // MARK: - 上屏

    private func commitCandidate(at index: Int) {
        guard let text = engine.selectCandidate(at: index) else { return }
        commit(text)
    }

    private func commitRawInput() {
        // 点击拼音串：直接把当前拼音原始字母上屏
        let raw = engine.currentKeys
        guard !raw.isEmpty else { return }
        engine.clear()
        textDocumentProxy.insertText(raw)
    }

    private func commit(_ text: String) {
        var output = text

        // 简繁转换
        if settings.enableTraditional {
            output = ScriptConverter.toTraditional(output)
        }

        // 记录上下文搭配：上一次上屏词 → 本次词
        if !lastCommittedWord.isEmpty {
            userLexicon.recordContext(previous: lastCommittedWord, next: output)
        }
        lastCommittedWord = output

        textDocumentProxy.insertText(output)
    }

    // MARK: - 候选刷新

    private func refreshCandidates() {
        let displayPinyin = makeDisplayPinyin(engine.currentKeys)
        let texts = engine.candidates.map { $0.text }
        candidateBar.update(
            pinyin: displayPinyin,
            candidates: texts,
            appearance: traitCollection.userInterfaceStyle
        )
        // 空格键显示当前拼音串（原生行为）
        gridView.updateSpaceKeyDisplay(displayPinyin)
    }

    /// 把数字串显示成「可能的拼音」，给用户确认感
    private func makeDisplayPinyin(_ keys: String) -> String {
        guard !keys.isEmpty else { return "" }
        if let best = PinyinSegmenter.bestFullPinyin(keys: keys) {
            return best
        }
        // 未完成时显示候选首字母序列
        var out = ""
        for d in keys {
            if let letters = T9Map.digitToLetters[d], let first = letters.first {
                out.append(first)
            }
        }
        return out
    }
}

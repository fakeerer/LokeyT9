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
    private var userStore: UserStore!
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

    // MARK: - 功能 11：词组记忆
    //
    // 用户输入一整个词组 → 上屏 → 删掉末尾几个字 → 重新输入 → 得到新词组。
    // 这里记住「这一轮上屏过什么」，等用户改完后，把前后两个版本配对记录下来。
    /// 本次编辑会话里，最近一次上屏的完整词组
    private var pendingOriginalWord: String?
    /// 那次上屏对应的按键串
    private var pendingOriginalKeys: String = ""
    /// 上屏后用户删了几次
    private var deleteCountAfterCommit: Int = 0
    /// 本次编辑会话是否已经完成过一次配对（避免重复记录）
    private var healRecorded = false

    // MARK: - 功能 10：光标位置的宿主状态
    private var lastKeyboardInputMode: String = ""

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
        // 用户在 App 里改了设置，回到键盘时立刻生效
        applyGestureSettings()
        KeySound.shared.configure(enabled: settings.enableKeySound,
                                  volume: Float(settings.keySoundVolume))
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
        userStore = UserStore(containerURL: container)

        lexicon = Lexicon()
        loadLexicon()

        engine = T9Engine(lexicon: lexicon, userStore: userStore, settings: settings)
        engine.onCandidatesChanged = { [weak self] in
            self?.refreshCandidates()
        }

        // 功能 7：按键音效
        KeySound.shared.configure(enabled: settings.enableKeySound,
                                  volume: Float(settings.keySoundVolume))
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

        // 功能 6：上滑出数字
        gridView.onSlideDigit = { [weak self] digit in
            self?.handleSlideDigit(digit)
        }
        // 功能 5：空格滑动移光标
        gridView.onCursorMove = { [weak self] steps in
            self?.moveCursor(by: steps)
        }

        // 手势开关（设置可能随时变，这里读一次；viewWillAppear 里会再同步）
        applyGestureSettings()

        refreshCandidates()
    }

    /// 功能 5 / 6 的开关同步
    private func applyGestureSettings() {
        gridView.setGestureOptions(slideNumbers: settings.enableSlideNumbers,
                                   spaceCursor: settings.enableSpaceCursor)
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
        KeySound.shared.tap()
        engine.input(digit: ch)
    }

    /// 功能 6：上滑出数字
    private func handleSlideDigit(_ digit: String) {
        KeySound.shared.tap()
        // 上滑时若有待选拼音，先把它上屏，再输入数字（与原生一致）
        if engine.hasCandidates, let text = engine.commitFirstCandidate() {
            commit(text)
        }
        textDocumentProxy.insertText(digit)
    }

    /// 功能 5：空格左右滑动移光标
    private func moveCursor(by steps: Int) {
        guard steps != 0 else { return }
        if steps > 0 {
            for _ in 0..<steps { textDocumentProxy.adjustTextPosition(byCharacterOffset: 1) }
        } else {
            for _ in 0..<(-steps) { textDocumentProxy.adjustTextPosition(byCharacterOffset: -1) }
        }
    }

    private func handleDelete() {
        KeySound.shared.tap()
        // 有拼音时先删拼音，否则删宿主 App 里的字符
        if !engine.deleteBackward() {
            textDocumentProxy.deleteBackward()
            // 功能 11：记录上屏后用户删了几次
            if pendingOriginalWord != nil {
                deleteCountAfterCommit += 1
            }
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
        // 换行视为一轮输入结束
        resetHealSession()
    }

    /// 标点：先把待选拼音上屏，再插标点（与原生一致）
    private func handlePunctuation(_ symbol: String) {
        if let text = engine.commitFirstCandidate() {
            commit(text)
        }
        textDocumentProxy.insertText(symbol)
        // 标点通常意味着一句话结束
        if "。！？".contains(symbol) {
            resetHealSession()
        }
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
        // 捕获上屏前的按键串（clear 之后就没了）
        let committedKeys = engine.currentKeys

        // 简繁转换
        if settings.enableTraditional {
            output = ScriptConverter.toTraditional(output)
        }

        // 记录上下文搭配：上一次上屏词 → 本次词
        if !lastCommittedWord.isEmpty {
            userStore.recordBigram(previous: lastCommittedWord, next: output)
        }
        lastCommittedWord = output

        textDocumentProxy.insertText(output)

        // ── 功能 11：词组记忆 ──────────────────────────────────
        // 表情和纯数字不该参与词组配对
        if Self.isEmojiOrDigitOnly(output) {
            resetHealSession()
        } else {
            handleHealTracking(committed: output, keys: committedKeys)
        }

        // ── 功能 4：表情联想 ──────────────────────────────────
        if settings.enableEmojiPredict {
            let emojis = engine.predictAfterCommit(output)
            if !emojis.isEmpty {
                // 上屏后立刻把表情放进候选栏，等用户上屏或直接打下一个字就消失
                engine.showCandidates(emojis)
            }
        }
    }

    // MARK: - 功能 11：词组记忆的核心逻辑
    //
    // 场景还原：
    //   1. 用户输入「今天天气」的拼音 → 上屏「今天天气」  → 记下 original
    //   2. 用户按删除键删掉「气」                        → deleteCountAfterCommit = 1
    //   3. 用户重新输入「qi」的拼音，选了「晴」→ 上屏「晴」
    //   4. 此刻我们认为：用户想要的其实是「今天天晴」，而不是「今天天气」
    //   5. 记录 (original=今天天气, healed=今天天晴)，下次输入同样拼音时「今天天晴」置顶
    //
    private func handleHealTracking(committed text: String, keys: String) {
        guard settings.enablePhraseHealing else { return }

        // 情况 A：刚上屏了一个词，作为「原始词组」的候选
        if pendingOriginalWord == nil {
            guard text.count >= 2, !keys.isEmpty else { return }
            pendingOriginalWord = text
            pendingOriginalKeys = keys
            deleteCountAfterCommit = 0
            healRecorded = false
            return
        }

        // 情况 B：已经有过原始词组，且用户删过字 → 这次上屏是「修补」
        guard let original = pendingOriginalWord else { return }
        guard deleteCountAfterCommit > 0 else {
            // 没删过字，说明是连续输入，把原始词组延长
            let extended = original + text
            if extended.count <= 12 {
                pendingOriginalWord = extended
            }
            return
        }
        guard !healRecorded else { return }

        // 构造修补后的词组：原始词组去掉被删的尾部，再接上新上屏的内容
        let keep = max(0, original.count - deleteCountAfterCommit)
        let head = String(original.prefix(keep))
        let healed = head + text

        if healed != original, healed.count >= 2 {
            let healedKeys = T9Map.keys(for: healed)
            userStore.recordHeal(original: original,
                                 originalKeys: pendingOriginalKeys,
                                 healed: healed,
                                 healedKeys: healedKeys)
            // 同时把新词组登记为用户词，这样即使按键串对不上也能预测到
            _ = userStore.addCustom(surface: healed,
                                    pinyin: "",
                                    keys: healedKeys)
            healRecorded = true
        }

        // 新一轮会话：把当前结果当作新的基准
        pendingOriginalWord = healed.count >= 2 ? healed : nil
        pendingOriginalKeys = T9Map.keys(for: healed)
        deleteCountAfterCommit = 0
    }

    /// 一轮输入结束（换行/句号），清空配对状态
    private func resetHealSession() {
        pendingOriginalWord = nil
        pendingOriginalKeys = ""
        deleteCountAfterCommit = 0
        healRecorded = false
    }

    /// 判断这次上屏的内容是否只是表情或数字（这类不该参与词组记忆）
    private static func isEmojiOrDigitOnly(_ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        for ch in text {
            // 数字
            if ch.isNumber { continue }
            // 空白
            if ch.isWhitespace { continue }
            // 表情：Unicode 标量落在 emoji 范围
            if let scalar = ch.unicodeScalars.first,
               scalar.properties.isEmojiPresentation || scalar.properties.isEmoji {
                continue
            }
            // 出现了普通字符（汉字/字母/标点）
            return false
        }
        return true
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

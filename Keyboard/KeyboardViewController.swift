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
    // 全键盘与表情面板改为 lazy：键盘扩展启动有严格时间预算，
    // 在 viewDidLoad 前同步构造三个键盘视图（表情要建 1400+ 项的数组）
    // 会拖慢启动，超时后系统直接杀掉扩展，表现为「键盘切不出来」。
    private lazy var qwertyView = QWERTYKeyboardView()
    private lazy var emojiView = EmojiKeyboardView()

    /// 已创建标记：用于避免 lazy 视图被无意义地实例化
    private var qwertyCreated = false
    private var emojiCreated = false
    private let rootView = UIStackView()

    /// 当前主键盘形态：九键 / 全键盘 / 表情
    private enum MainKeyboard {
        case t9
        case qwerty
        case emoji
    }
    private var mainKeyboard: MainKeyboard = .t9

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

        // 启动诊断：把每一步写进共享容器里的日志文件。
        // 扩展崩溃时 os_log 常常来不及落盘，但直接写文件可靠。
        KLog.mark("viewDidLoad.begin")

        // 先给一个可见的兜底背景。
        view.backgroundColor = KeyboardTheme.keyboardBackground(for: traitCollection.userInterfaceStyle)
        KLog.mark("background.set")

        setupDependencies()
        KLog.mark("dependencies.done")

        setupViews()
        KLog.mark("views.done")

        // 启动时就把高度约束建好，别等到第一次布局才建：
        // 首次布局时系统要立刻拿到输入视图的高度，晚一步就会被当成 0 高度。
        updateHeight()
        KLog.mark("height.set")

        observeAppearance()
        KLog.mark("viewDidLoad.end")
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyAppearanceAll()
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
        KLog.mark("dep.settings")

        // App Group 容器可能因重签名而不可用，此步失败也必须继续。
        let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: KeyboardSettings.Keys.appGroupID)
        KLog.mark("dep.container=\(container == nil ? "nil" : "ok")")

        userStore = UserStore(containerURL: container)
        KLog.mark("dep.userStore")

        lexicon = Lexicon()
        // 先用内置小词库让键盘立刻可用。
        // 完整词库（64k 条 / 6MB）在后台异步加载，加载完再替换。
        // 关键：键盘扩展的启动时间预算只有 1~2 秒，
        // 在 viewDidLoad 里同步读 6 万条 sqlite 会超时被杀。
        lexicon.load(entries: BuiltinLexicon.entries)
        KLog.mark("dep.builtinLexicon=\(lexicon.entryCount)")

        engine = T9Engine(lexicon: lexicon, userStore: userStore, settings: settings)
        engine.onCandidatesChanged = { [weak self] in
            self?.refreshCandidates()
        }
        KLog.mark("dep.engine")

        // 功能 7：按键音效
        KeySound.shared.configure(enabled: settings.enableKeySound,
                                  volume: Float(settings.keySoundVolume))
        KLog.mark("dep.keySound")

        // 后台加载完整词库
        loadFullLexiconInBackground()
    }

    /// 后台加载 sqlite 词库，完成后热替换并刷新候选
    private func loadFullLexiconInBackground() {
        guard let url = Bundle.main.url(forResource: "lexicon", withExtension: "sqlite") else {
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // 先在后台线程把整张表读进来（这一步最耗时）
            let full = Lexicon()
            do {
                try full.load(databaseURL: url)
            } catch {
                return
            }
            // 回主线程替换
            DispatchQueue.main.async {
                guard let self = self else { return }
                // 直接换掉引擎持有的词库引用
                self.lexicon.adopt(from: full)
                // 若有正在输入的拼音，重算候选
                if !self.engine.currentKeys.isEmpty {
                    self.engine.refreshCandidates()
                }
            }
        }
    }

    // MARK: - 视图搭建

    private func setupViews() {
        view.backgroundColor = KeyboardTheme.keyboardBackground(for: traitCollection.userInterfaceStyle)
        KLog.mark("views.bg")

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
        KLog.mark("views.rootConstraints")

        rootView.addArrangedSubview(candidateBar)
        // 只装当前形态的键盘视图；其余按需在 showKeyboard 里挂载，
        // 避免多个键盘视图的固定高度约束互相冲突导致键盘无法显示。
        rootView.addArrangedSubview(gridView)
        KLog.mark("views.arrangedSubviews")

        candidateBar.setContentHuggingPriority(.required, for: .vertical)
        candidateBar.setContentCompressionResistancePriority(.required, for: .vertical)
        gridView.setContentHuggingPriority(.defaultLow, for: .vertical)
        gridView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        bindGridEvents()
        KLog.mark("views.bound")
        // qwertyView / emojiView 的绑定推迟到首次创建时（见 attachIfNeeded），
        // 否则这里的访问会立刻实例化两个 lazy 视图，启动开销又回来了。

        // 手势开关（设置可能随时变，这里读一次；viewWillAppear 里会再同步）
        applyGestureSettings()

        refreshCandidates()
    }

    // MARK: - 九键事件

    private func bindGridEvents() {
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
    }

    // MARK: - 全键盘事件

    private func bindQWERTYEvents() {
        qwertyView.onKey = { [weak self] key in
            self?.handleQWERTYKey(key)
        }
        qwertyView.onLetterGroup = { [weak self] group in
            self?.handleLetterGroup(group)
        }
        qwertyView.onDelete = { [weak self] in
            self?.handleDelete()
        }
        qwertyView.onDeleteLongPress = { [weak self] in
            self?.handleLongDelete()
        }
        qwertyView.onSpace = { [weak self] in
            self?.handleSpace()
        }
        qwertyView.onReturn = { [weak self] in
            self?.handleReturn()
        }
        qwertyView.onModeSwitch = { [weak self] in
            self?.toggleQWERTYPage()
        }
        qwertyView.onSymbolSwitch = { [weak self] in
            self?.qwertyView.setPage(.symbols)
        }
        qwertyView.onEmoji = { [weak self] in
            self?.showEmojiKeyboard()
        }
        qwertyView.onPinyinSelect = { [weak self] in
            self?.commitRawInput()
        }
        qwertyView.onGlobe = { [weak self] in
            self?.advanceToNextInputMode()
        }
        qwertyView.onSearch = { [weak self] in
            self?.handleReturn()
        }
        qwertyView.onMic = { [weak self] in
            // 麦克风：交给系统听写（键盘扩展内直接唤起输入视图）
            self?.textDocumentProxy.insertText("")
        }
        qwertyView.onCursorMove = { [weak self] steps in
            self?.moveCursor(by: steps)
        }
    }

    // MARK: - 表情面板事件

    private func bindEmojiEvents() {
        emojiView.onEmojiSelected = { [weak self] emoji in
            guard let self = self else { return }
            // 有拼音先上屏
            if let text = self.engine.commitFirstCandidate() {
                self.commit(text)
            }
            self.textDocumentProxy.insertText(emoji)
            self.resetHealSession()
        }
        emojiView.onDelete = { [weak self] in
            self?.handleDelete()
        }
        emojiView.onBackToKeyboard = { [weak self] in
            self?.showKeyboard(.t9)
        }
    }

    // MARK: - 键盘形态切换

    private func showKeyboard(_ target: MainKeyboard) {
        guard target != mainKeyboard else { return }
        mainKeyboard = target

        // 只保留当前键盘视图在层级里。
        // 若三个视图同时挂在 stack 上，各自的固定高度约束会互相冲突，
        // 导致 view 高度算不出来，系统会拒绝显示键盘。
        // 注意：这里不能用数组遍历，否则会立即实例化 lazy 视图。
        func detach(_ v: UIView) {
            v.isHidden = true
            if v.superview === rootView {
                rootView.removeArrangedSubview(v)
                v.removeFromSuperview()
            }
        }

        switch target {
        case .t9:
            if qwertyCreated { detach(qwertyView) }
            if emojiCreated { detach(emojiView) }
            attachIfNeeded(gridView)

        case .qwerty:
            detach(gridView)
            if emojiCreated { detach(emojiView) }
            if !qwertyCreated {
                qwertyCreated = true
                bindQWERTYEvents()          // 首次创建时才绑定
                qwertyView.applyAppearance(traitCollection.userInterfaceStyle)
            }
            attachIfNeeded(qwertyView)

        case .emoji:
            detach(gridView)
            if qwertyCreated { detach(qwertyView) }
            if !emojiCreated {
                emojiCreated = true
                bindEmojiEvents()           // 首次创建时才绑定
                emojiView.applyAppearance(traitCollection.userInterfaceStyle)
            }
            attachIfNeeded(emojiView)
        }

        // 候选栏在表情面板下隐藏
        candidateBar.isHidden = target == .emoji

        rootView.setNeedsLayout()
        view.setNeedsLayout()
        mainKeyboardHeightChanged()
    }

    private func attachIfNeeded(_ v: UIView) {
        v.isHidden = false
        if v.superview == nil {
            rootView.addArrangedSubview(v)
        }
        v.setContentHuggingPriority(.defaultLow, for: .vertical)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    }

    private func showEmojiKeyboard() {
        showKeyboard(.emoji)
    }

    private func toggleQWERTYPage() {
        guard qwertyCreated else { return }
        switch qwertyView.page {
        case .letters, .typing:
            qwertyView.setPage(.numbers)
        case .numbers, .symbols:
            qwertyView.setPage(.letters)
        }
    }

    private func handleQWERTYKey(_ key: KeyboardKey) {
        guard key.kind == .character else { return }
        KeySound.shared.tap()
        // 有拼音待选时先上屏
        if engine.hasCandidates, let text = engine.commitFirstCandidate() {
            commit(text)
        }
        textDocumentProxy.insertText(key.output)
    }

    /// 点击字母组（ABC/DEF...）→ 切到九键并输入对应数字
    private func handleLetterGroup(_ group: String) {
        KeySound.shared.tap()
        // ABC→2, DEF→3, GHI→4, JKL→5, MNO→6, PQRS→7, TUV→8, WXYZ→9
        let map: [String: String] = [
            "ABC": "2", "DEF": "3", "GHI": "4", "JKL": "5",
            "MNO": "6", "PQRS": "7", "TUV": "8", "WXYZ": "9",
        ]
        if let digit = map[group] {
            engine.input(digit: Character(digit))
        }
    }

    /// 长按删除：连续删
    private func handleLongDelete() {
        var removed = 0
        while !engine.deleteBackward() && removed < 20 {
            textDocumentProxy.deleteBackward()
            removed += 1
        }
    }

    /// 功能 5 / 6 的开关同步
    private func applyGestureSettings() {
        gridView.setGestureOptions(slideNumbers: settings.enableSlideNumbers,
                                   spaceCursor: settings.enableSpaceCursor)
    }

    private func observeAppearance() {
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: KeyboardViewController, _) in
                vc.applyAppearanceAll()
            }
        }
        // iOS 16 及以下：traitCollectionDidChange 里处理
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard #unavailable(iOS 17.0) else { return }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyAppearanceAll()
        }
    }

    /// 外观变化时，所有子键盘一起换色（白天/黑夜自动跟随系统）
    private func applyAppearanceAll() {
        let style = traitCollection.userInterfaceStyle
        applyAppearance()
        gridView.applyAppearance(style, mode: currentMode)
        if qwertyCreated { qwertyView.applyAppearance(style) }
        if emojiCreated { emojiView.applyAppearance(style) }
        refreshCandidates()
    }

    /// 不同键盘形态的高度不同
    private func mainKeyboardHeightChanged() {
        updateHeight()
    }

    private func applyAppearance() {
        view.backgroundColor = KeyboardTheme.keyboardBackground(for: traitCollection.userInterfaceStyle)
    }

    /// 各形态的总高度（含候选栏）
    private var requiredHeight: CGFloat {
        switch mainKeyboard {
        case .t9:
            return KeyboardTheme.totalHeight
        case .qwerty:
            // 与 QWERTYKeyboardView 内部约束精确对齐：
            // 候选栏 44 + 4 行 x82 + 3 个间隙 x11 + 底部条 52 + 上 6 下 4
            return KeyboardTheme.candidateBarHeight
                + 82 * 4 + 11 * 3 + 52 + 6 + 4
        case .emoji:
            // 分类条 36 + 间隔 2 + 网格 4 行(由剩余空间决定) + 页码 18 + 上下 10
            return 36 + 2 + 18 + 10 + 82 * 4
        }
    }

    private func updateHeight() {
        if heightConstraint == nil {
            let h = view.heightAnchor.constraint(equalToConstant: requiredHeight)
            // 用 999 而不是 .defaultHigh(750)：系统给键盘的候选高度优先级高于 750 时，
            // 750 的约束会被直接放弃，view 高度算不出来，表现就是「点了输入框不出键盘」。
            h.priority = UILayoutPriority(999)
            h.isActive = true
            heightConstraint = h
        }
        heightConstraint?.constant = max(216, requiredHeight)
        view.setNeedsLayout()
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

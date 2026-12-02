//
//  EmojiKeyboardView.swift
//  LokeyT9 Keyboard
//
//  表情面板（功能扩展）。
//
//  参考逆向出的 EmojiKeyboardView + LokeyRecentEmojis：
//    · 分页展示完整 Emoji 集
//    · 顶部分类切换（最近 / 笑脸 / 人物 / 动物 / 食物 / 活动 / 旅行 / 物品 / 符号 / 旗帜）
//    · 记录最近使用，最多 32 个
//    · 点击即上屏，长按无操作
//
//  说明：所有字符都是 Unicode Emoji，
//  用 Apple Color Emoji 字体渲染，也就是苹果官方表情，
//  不需要任何图片资源。
//
//  布局：与键盘同高点阵，6 列 × 4 行 = 24 个/页，
//  宽度自适应，格子正方形（上限 40pt）。
//

import UIKit

public final class EmojiKeyboardView: UIView {

    // MARK: - 回调

    /// 选中一个表情
    public var onEmojiSelected: ((String) -> Void)?
    /// 退格
    public var onDelete: (() -> Void)?
    /// 切回拼音键盘
    public var onBackToKeyboard: (() -> Void)?

    // MARK: - 数据

    /// 分类定义：(标识, 图标, 表情数组)
    private struct Category {
        let id: String
        let icon: String
        let emojis: [String]
    }

    private var categories: [Category] = []
    /// 最近使用（存在 App Group）
    private var recent: [String] = []
    /// 当前分类索引
    private var currentCategory = 0
    /// 当前页（在分类内分页）
    private var currentPage = 0

    private static let columnCount = 6
    private static let rowCount = 4
    private static var pageSize: Int { columnCount * rowCount }
    private static let recentLimit = 32
    private static let recentKey = "lokey.recentEmojis.v1"

    // MARK: - 子视图

    private let categoryBar = UIScrollView()
    private let categoryStack = UIStackView()
    private let collectionView: UICollectionView
    private let pageControl = UIPageControl()

    private var appearance: UIUserInterfaceStyle = .light
    private var categoryButtons: [UIButton] = []

    // MARK: - 初始化

    public override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        layout.scrollDirection = .horizontal
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        layout.scrollDirection = .horizontal
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(coder: coder)
        setup()
    }

    // MARK: - 搭建

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = KeyboardTheme.keyboardBackground(for: appearance)

        buildCategories()
        loadRecent()

        // ── 分类条 ──
        categoryBar.showsHorizontalScrollIndicator = false
        categoryBar.translatesAutoresizingMaskIntoConstraints = false
        categoryBar.backgroundColor = KeyboardTheme.candidateBarBackground(for: appearance)
        addSubview(categoryBar)

        categoryStack.axis = .horizontal
        categoryStack.spacing = 0
        categoryStack.distribution = .fillEqually
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryBar.addSubview(categoryStack)

        // ── 表情网格 ──
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.isPagingEnabled = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        addSubview(collectionView)

        // ── 页码 ──
        pageControl.translatesAutoresizingMaskIntoConstraints = false
        pageControl.hidesForSinglePage = true
        pageControl.currentPageIndicatorTintColor = KeyboardTheme.keyTitleColor(for: appearance)
        pageControl.pageIndicatorTintColor = KeyboardTheme.keyTitleColor(for: appearance)
            .withAlphaComponent(0.25)
        pageControl.addTarget(self, action: #selector(pageChanged), for: .valueChanged)
        addSubview(pageControl)

        let pad = KeyboardTheme.keyboardPadding

        NSLayoutConstraint.activate([
            categoryBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            categoryBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            categoryBar.topAnchor.constraint(equalTo: topAnchor),
            categoryBar.heightAnchor.constraint(equalToConstant: 36),

            categoryStack.leadingAnchor.constraint(equalTo: categoryBar.leadingAnchor),
            categoryStack.trailingAnchor.constraint(equalTo: categoryBar.trailingAnchor),
            categoryStack.topAnchor.constraint(equalTo: categoryBar.topAnchor),
            categoryStack.heightAnchor.constraint(equalTo: categoryBar.heightAnchor),

            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
            collectionView.topAnchor.constraint(equalTo: categoryBar.bottomAnchor, constant: 2),

            pageControl.leadingAnchor.constraint(equalTo: leadingAnchor),
            pageControl.trailingAnchor.constraint(equalTo: trailingAnchor),
            pageControl.topAnchor.constraint(equalTo: collectionView.bottomAnchor),
            pageControl.bottomAnchor.constraint(equalTo: bottomAnchor),
            pageControl.heightAnchor.constraint(equalToConstant: 18),
        ])

        buildCategoryButtons()
        refresh()
    }

    private func buildCategoryButtons() {
        for btn in categoryButtons { btn.removeFromSuperview() }
        categoryButtons.removeAll()

        for (i, cat) in categories.enumerated() {
            let btn = UIButton(type: .system)
            btn.setTitle(cat.icon, for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 20)
            btn.tag = i
            btn.addTarget(self, action: #selector(categoryTapped(_:)), for: .touchUpInside)
            btn.translatesAutoresizingMaskIntoConstraints = false
            categoryStack.addArrangedSubview(btn)
            categoryButtons.append(btn)
        }
        updateCategoryHighlight()
    }

    private func updateCategoryHighlight() {
        for (i, btn) in categoryButtons.enumerated() {
            let active = i == currentCategory
            btn.backgroundColor = active
                ? KeyboardTheme.keyTitleColor(for: appearance).withAlphaComponent(0.12)
                : .clear
            btn.layer.cornerRadius = 6
        }
    }

    // MARK: - 分类数据

    private func buildCategories() {
        var list: [Category] = []

        // 最近使用（动态填充）
        list.append(Category(id: "recent", icon: "🕘", emojis: []))

        list.append(Category(id: "smileys", icon: "😀", emojis: Self.smileys))
        list.append(Category(id: "people", icon: "👋", emojis: Self.people))
        list.append(Category(id: "animals", icon: "🐱", emojis: Self.animals))
        list.append(Category(id: "food", icon: "🍔", emojis: Self.food))
        list.append(Category(id: "activity", icon: "⚽️", emojis: Self.activity))
        list.append(Category(id: "travel", icon: "🚗", emojis: Self.travel))
        list.append(Category(id: "objects", icon: "💡", emojis: Self.objects))
        list.append(Category(id: "symbols", icon: "❤️", emojis: Self.symbols))
        list.append(Category(id: "flags", icon: "🏳️", emojis: Self.flags))

        categories = list
    }

    // MARK: - 最近使用

    private func loadRecent() {
        let defaults = UserDefaults(suiteName: KeyboardSettings.Keys.appGroupID) ?? .standard
        recent = defaults.stringArray(forKey: Self.recentKey) ?? []
        if !categories.isEmpty {
            categories[0] = Category(id: "recent", icon: "🕘", emojis: recent)
        }
    }

    private func pushRecent(_ emoji: String) {
        recent.removeAll { $0 == emoji }
        recent.insert(emoji, at: 0)
        if recent.count > Self.recentLimit {
            recent = Array(recent.prefix(Self.recentLimit))
        }
        let defaults = UserDefaults(suiteName: KeyboardSettings.Keys.appGroupID) ?? .standard
        defaults.set(recent, forKey: Self.recentKey)
        if !categories.isEmpty {
            categories[0] = Category(id: "recent", icon: "🕘", emojis: recent)
        }
    }

    // MARK: - 数据访问

    private var currentEmojis: [String] {
        guard currentCategory < categories.count else { return [] }
        return categories[currentCategory].emojis
    }

    private var pageCount: Int {
        let n = currentEmojis.count
        guard n > 0 else { return 1 }
        return (n + Self.pageSize - 1) / Self.pageSize
    }

    /// 第 page 页的表情
    private func emojis(on page: Int) -> [String] {
        let all = currentEmojis
        let start = page * Self.pageSize
        guard start < all.count else { return [] }
        let end = min(start + Self.pageSize, all.count)
        return Array(all[start..<end])
    }

    // MARK: - 刷新

    private func refresh() {
        currentPage = 0
        pageControl.numberOfPages = pageCount
        pageControl.currentPage = 0
        updateCategoryHighlight()
        collectionView.reloadData()
        collectionView.setContentOffset(.zero, animated: false)
    }

    // MARK: - 交互

    @objc private func categoryTapped(_ sender: UIButton) {
        let idx = sender.tag
        guard idx < categories.count else { return }
        // 最近分类为空时不允许切过去
        if idx == 0 && categories[0].emojis.isEmpty {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        currentCategory = idx
        refresh()
    }

    @objc private func pageChanged() {
        let x = CGFloat(pageControl.currentPage) * collectionView.bounds.width
        collectionView.setContentOffset(CGPoint(x: x, y: 0), animated: true)
        currentPage = pageControl.currentPage
    }

    // MARK: - 外观

    public func applyAppearance(_ style: UIUserInterfaceStyle) {
        appearance = style
        backgroundColor = KeyboardTheme.keyboardBackground(for: style)
        categoryBar.backgroundColor = KeyboardTheme.candidateBarBackground(for: style)
        pageControl.currentPageIndicatorTintColor = KeyboardTheme.keyTitleColor(for: style)
        pageControl.pageIndicatorTintColor = KeyboardTheme.keyTitleColor(for: style)
            .withAlphaComponent(0.25)
        updateCategoryHighlight()
        collectionView.reloadData()
    }
}

// MARK: - CollectionView

extension EmojiKeyboardView: UICollectionViewDataSource, UICollectionViewDelegate,
                             UICollectionViewDelegateFlowLayout {

    public func numberOfSections(in collectionView: UICollectionView) -> Int {
        return pageCount
    }

    public func collectionView(_ collectionView: UICollectionView,
                               numberOfItemsInSection section: Int) -> Int {
        return Self.pageSize
    }

    public func collectionView(_ collectionView: UICollectionView,
                               cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: "emoji", for: indexPath) as! EmojiCell
        let page = indexPath.section
        let list = emojis(on: page)
        if indexPath.item < list.count {
            cell.configure(emoji: list[indexPath.item], appearance: appearance)
        } else {
            cell.configure(emoji: "", appearance: appearance)
        }
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView,
                               layout collectionViewLayout: UICollectionViewLayout,
                               sizeForItemAt indexPath: IndexPath) -> CGSize {
        let cols = CGFloat(Self.columnCount)
        let rows = CGFloat(Self.rowCount)
        let w = collectionView.bounds.width / cols
        let h = max(1, (collectionView.bounds.height) / rows)
        return CGSize(width: max(1, w), height: max(1, h))
    }

    public func collectionView(_ collectionView: UICollectionView,
                               didSelectItemAt indexPath: IndexPath) {
        let page = indexPath.section
        let list = emojis(on: page)
        guard indexPath.item < list.count else { return }
        let emoji = list[indexPath.item]
        guard !emoji.isEmpty else { return }

        pushRecent(emoji)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onEmojiSelected?(emoji)

        // 正在看「最近」时，列表会变，刷新一下
        if currentCategory == 0 {
            refresh()
        }
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView === collectionView else { return }
        let w = collectionView.bounds.width
        guard w > 0 else { return }
        let page = Int(round(scrollView.contentOffset.x / w))
        currentPage = page
        pageControl.currentPage = page
    }
}

// MARK: - 表情 Cell

final class EmojiCell: UICollectionViewCell {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 30)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor, constant: -2),
            label.heightAnchor.constraint(lessThanOrEqualTo: contentView.heightAnchor, constant: -2),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet {
            contentView.backgroundColor = isHighlighted
                ? UIColor.systemGray.withAlphaComponent(0.18)
                : .clear
            contentView.layer.cornerRadius = 6
        }
    }

    func configure(emoji: String, appearance: UIUserInterfaceStyle) {
        label.text = emoji
        label.isHidden = emoji.isEmpty
    }
}

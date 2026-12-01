//
//  CandidateBar.swift
//  LokeyT9 Keyboard
//
//  候选栏。Apple 键盘的候选栏特点：
//    - 横向滚动，最多显示约 6 个候选，可滑动
//    - 左侧显示当前拼音串（透明灰字）
//    - 每个候选之间有小竖线分隔
//    - 高度 44pt
//    - 点按选词，长按可展开候选页
//

import UIKit

public final class CandidateBar: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    public var onSelect: ((Int) -> Void)?
    public var onSelectPinyin: (() -> Void)?

    private let pinyinLabel = UILabel()
    private let separator = UIView()
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        layout.estimatedItemSize = CGSize(width: 60, height: KeyboardTheme.candidateBarHeight)
        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.showsHorizontalScrollIndicator = false
        cv.delegate = self
        cv.dataSource = self
        cv.register(CandidateCell.self, forCellWithReuseIdentifier: "cand")
        return cv
    }()

    private var candidates: [String] = []
    private var appearance: UIUserInterfaceStyle = .light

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

        pinyinLabel.font = .systemFont(ofSize: 15, weight: .regular)
        pinyinLabel.textAlignment = .center
        pinyinLabel.translatesAutoresizingMaskIntoConstraints = false
        pinyinLabel.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(pinyinTapped))
        pinyinLabel.addGestureRecognizer(tap)
        addSubview(pinyinLabel)

        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = UIColor.separator.withAlphaComponent(0.3)
        addSubview(separator)

        addSubview(collectionView)
        collectionView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            pinyinLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            pinyinLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinyinLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),

            separator.leadingAnchor.constraint(equalTo: pinyinLabel.trailingAnchor, constant: 8),
            separator.widthAnchor.constraint(equalToConstant: 0.5),
            separator.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),

            collectionView.leadingAnchor.constraint(equalTo: separator.trailingAnchor, constant: 4),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.topAnchor.constraint(equalTo: topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: KeyboardTheme.candidateBarHeight),
        ])
    }

    // MARK: - 更新

    public func update(pinyin: String, candidates: [String], appearance: UIUserInterfaceStyle) {
        self.candidates = candidates
        self.appearance = appearance
        backgroundColor = KeyboardTheme.candidateBarBackground(for: appearance)

        let color = KeyboardTheme.keyTitleColor(for: appearance)
        pinyinLabel.text = pinyin
        pinyinLabel.textColor = color.withAlphaComponent(0.5)
        pinyinLabel.isHidden = pinyin.isEmpty
        separator.isHidden = pinyin.isEmpty

        collectionView.reloadData()
        if !candidates.isEmpty {
            collectionView.setContentOffset(.zero, animated: false)
        }
    }

    @objc private func pinyinTapped() {
        onSelectPinyin?()
    }

    // MARK: - CollectionView

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return candidates.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cand", for: indexPath) as! CandidateCell
        let isFirst = indexPath.item == 0
        cell.configure(
            text: candidates[indexPath.item],
            appearance: appearance,
            emphasized: isFirst
        )
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(indexPath.item)
    }

    public func collectionView(_ collectionView: UICollectionView,
                               layout collectionViewLayout: UICollectionViewLayout,
                               sizeForItemAt indexPath: IndexPath) -> CGSize {
        let text = candidates[indexPath.item]
        let font = UIFont.systemFont(
            ofSize: KeyboardTheme.candidateFontSize,
            weight: indexPath.item == 0 ? .medium : .regular
        )
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        return CGSize(width: max(44, width + 24), height: KeyboardTheme.candidateBarHeight)
    }
}

// MARK: - 候选 Cell

final class CandidateCell: UICollectionViewCell {
    private let label = UILabel()
    private let divider = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)

        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = UIColor.separator.withAlphaComponent(0.25)
        contentView.addSubview(divider)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 8),

            divider.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            divider.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            divider.widthAnchor.constraint(equalToConstant: 0.5),
            divider.heightAnchor.constraint(equalToConstant: 18),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(text: String, appearance: UIUserInterfaceStyle, emphasized: Bool) {
        label.text = text
        label.font = .systemFont(
            ofSize: KeyboardTheme.candidateFontSize,
            weight: emphasized ? .medium : .regular
        )
        label.textColor = KeyboardTheme.keyTitleColor(for: appearance)
    }
}

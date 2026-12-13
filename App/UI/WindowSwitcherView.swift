import AppKit
import SwiftUI

/// ウィンドウの切り替えの一覧で、候補と選んでいる番号を持つ。
@MainActor
final class WindowSwitcherModel: ObservableObject {
    @Published var items: [SwitcherItem] = []
    @Published var selectedIndex = 0
    @Published var columns = 1
    /// ウィンドウ番号ごとの縮小画像。撮れたものから入る
    @Published var thumbnails: [UInt32: NSImage] = [:]
    @Published var canCapture = true
    @Published var canRaiseWindows = true
    /// 下に出すキーの説明(「⌥⇥」など)。割り当てがなければ nil
    @Published var nextKey: String?
    @Published var previousKey: String?
}

/// ⌥⇥ で開くウィンドウの一覧。同じアプリの複数のウィンドウは、別々の候補として並べる。
struct WindowSwitcherView: View {
    static let itemWidth: CGFloat = 200
    static let thumbnailHeight: CGFloat = 120
    static let spacing: CGFloat = 10
    static let padding: CGFloat = 16
    /// 1 項目の高さ(縮小画像 + 名前の 2 行 + 余白)
    static let itemHeight: CGFloat = thumbnailHeight + 52
    private static let footerHeight: CGFloat = 22
    private static let noticeHeight: CGFloat = 44
    /// 許可の案内を出すときの、パネルの最小の幅。候補が少なくても案内が 2 行に収まるようにする
    private static let minimumWidthWithNotices: CGFloat = 620

    /// 候補の数と列の数から、パネルの中身の大きさを決める。画面に収まらない分は、パネルを開くときに縮めてスクロールさせる
    static func contentSize(count: Int, columns: Int, notices: Int) -> CGSize {
        let columns = max(columns, 1)
        let rows = max(1, (count + columns - 1) / columns)
        let gridWidth = CGFloat(columns) * itemWidth + CGFloat(columns - 1) * spacing + padding * 2
        let width = notices > 0 ? max(gridWidth, minimumWidthWithNotices) : gridWidth
        let height = CGFloat(rows) * itemHeight + CGFloat(rows - 1) * spacing + padding * 2
            + spacing + footerHeight + CGFloat(notices) * (noticeHeight + spacing)
        return CGSize(width: width, height: height)
    }

    @ObservedObject var model: WindowSwitcherModel
    /// 項目を押したとき
    let onPick: @MainActor (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            if !model.canRaiseWindows {
                notice("アクセシビリティが未許可のため、ウィンドウを選んでもアプリ単位で前面に出します。")
            }
            if !model.canCapture {
                notice("プレビューを出すには、システム設定 › プライバシーとセキュリティ › 画面収録とシステムオーディオ録音 で許可してください。")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(Self.itemWidth), spacing: Self.spacing), count: max(model.columns, 1)),
                        spacing: Self.spacing
                    ) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            card(item, isSelected: index == model.selectedIndex)
                                .id(item.id)
                                .onTapGesture { onPick(index) }
                        }
                    }
                }
                .scrollIndicators(.never)
                // 矢印キーや ⌥⇥ で選んだ項目が見えるように動かす
                .onChange(of: model.selectedIndex) { _, index in
                    guard model.items.indices.contains(index) else { return }
                    proxy.scrollTo(model.items[index].id)
                }
            }
            footer
        }
        .padding(Self.padding)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.15)))
    }

    private func card(_ item: SwitcherItem, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            preview(item)
                .frame(width: Self.itemWidth - 12, height: Self.thumbnailHeight)
                .overlay(alignment: .bottomTrailing) { badge(item) }
            HStack(spacing: 6) {
                appIcon(item, size: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title.isEmpty ? item.appName : item.title)
                        .font(.system(size: 12, weight: .semibold))
                    Text(item.appName)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .truncationMode(.tail)
            }
        }
        .padding(6)
        .frame(width: Self.itemWidth, height: Self.itemHeight, alignment: .top)
        .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    @ViewBuilder
    private func preview(_ item: SwitcherItem) -> some View {
        if let image = model.thumbnails[item.id] {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 2, y: 1)
        } else {
            // 画面収録の許可がない、またはまだ撮れていない、撮れないウィンドウはアイコンで代用する
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.06))
                .overlay { appIcon(item, size: 56) }
        }
    }

    @ViewBuilder
    private func badge(_ item: SwitcherItem) -> some View {
        if let text = badgeText(item) {
            Text(text)
                .font(.system(size: 10))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 4))
                .padding(4)
        }
    }

    /// 見えていないウィンドウの印。最小化 → アプリを隠している → それ以外(ほかのデスクトップなど)の順に決める
    private func badgeText(_ item: SwitcherItem) -> String? {
        if item.isMinimized { return "最小化" }
        if item.isAppHidden { return "非表示" }
        return item.isOnScreen ? nil : "別のデスクトップ"
    }

    @ViewBuilder
    private func appIcon(_ item: SwitcherItem, size: CGFloat) -> some View {
        if let icon = item.appIcon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: Self.noticeHeight, alignment: .leading)
            .padding(.horizontal, 10)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if let key = model.nextKey { hint(key, "次へ") }
            if let key = model.previousKey { hint(key, "前へ") }
            hint("修飾キーを離す", "切り替え")
            hint("esc", "閉じる")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(height: Self.footerHeight)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).fontWeight(.semibold)
            Text(label)
        }
    }
}

import NovelCore
import SwiftUI

/// Sidebar picture panel list (PLAN ch.19 #8): thumbnail + name + episodes that use it. Built only while the panel is open,
/// and the index runs only while this view exists. Click goes to the first place the picture is used.
struct ImagePanel: View {
  let index: ImageUsageIndex
  let project: ProjectLayout
  let inset: CGFloat
  /// Bodies to read instead of files when opening (unsaved text, the open episode).
  let texts: () -> [EpisodeID: String]
  let episodes: [EpisodeID]
  let names: [ImageMeta]
  let onReveal: (ImageUsage.FirstUse) -> Void

  @State private var selected: String?
  @State private var cache = ImageThumbnailCache()

  var body: some View {
    Group {
      if index.rows.isEmpty {
        Text(index.isScanning ? "" : "본문에 그림을 넣으면 여기에 모여요.")
          .font(.system(size: 12))
          .foregroundStyle(Color.inkMuted)
          .padding(.horizontal, inset)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(.top, 6)
      } else {
        List(index.rows) { row in
          ImagePanelRow(
            row: row, url: project.imageFile(named: row.fileName), cache: cache,
            isSelected: selected == row.fileName, inset: inset)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .onTapGesture { choose(row) }
            .accessibilityAction { choose(row) }
        }
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
      }
    }
    .onAppear { index.activate(episodes: episodes, names: names, texts: texts()) }
    .onDisappear { index.deactivate() }
    .onChange(of: episodes) { index.listChanged(episodes: episodes, names: names) }
    .onChange(of: names) { index.listChanged(episodes: episodes, names: names) }
  }
}

extension ImagePanel {
  private func choose(_ row: ImageUsage.Row) {
    selected = row.fileName
    if let first = row.firstUse { onReveal(first) }
  }
}

private struct ImagePanelRow: View {
  let row: ImageUsage.Row
  let url: URL
  let cache: ImageThumbnailCache
  let isSelected: Bool
  let inset: CGFloat

  var body: some View {
    HStack(spacing: 8) {
      ImageThumbnail(url: url, isMissing: row.isMissing, cache: cache)
      VStack(alignment: .leading, spacing: 1) {
        Text(row.name)
          .font(.system(size: 13))
          .lineLimit(1)
        if row.isMissing {
          Text("찾을 수 없음")
            .font(.system(size: 11))
            .foregroundStyle(Color.error)
        }
      }
      Spacer(minLength: 4)
      Text(row.usageLabel)
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(Color.inkMuted)
    }
    .padding(.horizontal, inset)
    .padding(.vertical, 4)
    .frame(maxWidth: .infinity, alignment: .leading)
    .rowHighlight(isSelected: isSelected)
    .padding(.vertical, 1)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
  }
}

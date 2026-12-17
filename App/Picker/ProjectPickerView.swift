import SwiftUI

/// The project picker shown first on launch (like Obsidian's vault picker, DESIGN.md ch.4).
struct ProjectPickerView: View {
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismissWindow) private var dismissWindow
  @State private var recent: [RecentProject]
  @State private var selection: RecentProject.ID?
  @State private var shownCount = 0
  private let loadsRecentOnAppear: Bool

  /// - Parameter recent: for previews/snapshots. nil reads from app settings.
  init(recent: [RecentProject]? = nil) {
    _recent = State(initialValue: recent ?? [])
    _selection = State(initialValue: recent?.first?.id)
    loadsRecentOnAppear = recent == nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      // Wordmark in the manuscript typeface: the picker is the app's front door (DESIGN.md ch.4).
      Text(AppInfo.name)
        .font(.custom("Pretendard-Regular", size: 26))
        .tracking(-0.78)
        .foregroundStyle(Color.ink)

      Text("최근 작품")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.mutedInk)

      if recent.isEmpty {
        Text("아직 작품이 없어요. 새 작품을 만들어 주세요.")
          .font(.system(size: 13))
          .foregroundStyle(.mutedInk)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        // Row text lines up with the wordmark; the gray rect hangs out into the margin (List inset 16 + row padding 10).
        recentList
          .padding(.horizontal, -26)
      }

      HStack(spacing: 12) {
        Button("새 작품…") { Task { await launcher.createNew() } }
          .keyboardShortcut(recent.isEmpty ? .defaultAction : nil)
        Button("다른 위치에서 열기…") { launcher.openExisting() }
        if !recent.isEmpty {
          // Invisible default button: ↩ opens the chosen project wherever focus is (the list can't be given focus on open).
          // Visible, it would turn blue and read as a third action next to 새 작품.
          Button("선택한 작품 열기") { openSelected() }
            .keyboardShortcut(.defaultAction)
            .disabled(selection == nil)
            .frame(width: 0, height: 0)
            .clipped()
            .accessibilityHidden(true)
        }
      }
    }
    .padding(32)
    .frame(width: 560, height: 420)
    .background(PickerWindowFocus(shownCount: shownCount))
    .onAppear {
      shownCount += 1
      if let url = LaunchProbe.projectToOpen { launcher.open(url) }
      if loadsRecentOnAppear { recent = RecentProjects.load() }
      // The last project is preselected, so ↩ (열기) reopens it straight away.
      // The window is reused by 작품 전환, so this runs again each time it's shown with a freshly ordered list.
      selection = recent.first?.id
    }
    // Double-clicking a .novel in Finder arrives here.
    .onOpenURL { url in
      if url.isFileURL { launcher.open(url) }
    }
  }

  /// Selection is the same custom-drawn gray rect as the workspace sidebar (instead of the system blue, DESIGN.md ch.4).
  /// Single click selects, double click opens; once clicked, ↑↓ move the selection.
  private var recentList: some View {
    List {
      ForEach(recent) { project in
        RecentProjectRow(project: project)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
          .rowHighlight(isSelected: project.id == selection)
          .contentShape(RoundedRectangle(cornerRadius: 6))
          // Single-click selection is handled immediately. Chaining the two gestures makes SwiftUI wait the
          // double-click decision time (~0.3–0.5 s) before selecting, so clicks feel sluggish.
          .onTapGesture(count: 2) { launcher.open(project.url) }
          .simultaneousGesture(TapGesture().onEnded { selection = project.id })
          .contextMenu {
            Button("Finder에서 보기") { SystemDialogs.revealInFinder(project.url) }
            Button("목록에서 빼기") {
              RecentProjects.remove(project)
              recent = RecentProjects.load()
            }
          }
          .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
          .listRowBackground(Color.clear)
          .listRowSeparator(.hidden)
      }
    }
    .scrollContentBackground(.hidden)
    .focusable()
    .focusEffectDisabled()
    .onKeyPress(.upArrow) { move(by: -1) }
    .onKeyPress(.downArrow) { move(by: 1) }
  }

  private func openSelected() {
    guard let project = recent.first(where: { $0.id == selection }) else { return }
    launcher.open(project.url)
  }

  private func move(by offset: Int) -> KeyPress.Result {
    guard !recent.isEmpty else { return .ignored }
    let current = recent.firstIndex { $0.id == selection }
    let next = current.map { min(max($0 + offset, 0), recent.count - 1) } ?? 0
    selection = recent[next].id
    return .handled
  }

  private var launcher: ProjectLauncher {
    ProjectLauncher(openWindow: openWindow, dismissWindow: dismissWindow)
  }
}

/// One recent-project row: title and `212화 · 어제`, folder path below.
private struct RecentProjectRow: View {
  let project: RecentProject

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack {
        Text(project.title)
          .font(.system(size: 13))
          .lineLimit(1)
        Spacer()
        Text("\(project.episodeCount)화 · \(project.lastOpened.formatted(.relative(presentation: .named)))")
          .font(.system(size: 11).monospacedDigit())
          .foregroundStyle(.mutedInk)
      }
      Text(abbreviatedPath)
        .font(.system(size: 11))
        .foregroundStyle(.mutedInk)
        .lineLimit(1)
        .truncationMode(.middle)
    }
    .padding(.vertical, 3)
  }

  /// Shorten the home folder to `~` and drop the trailing `/` of the folder path.
  private var abbreviatedPath: String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
    var path = project.path
    if path.count > 1, path.hasSuffix("/") { path.removeLast() }
    return path.hasPrefix(home) ? "~/" + path.dropFirst(home.count) : path
  }
}

#Preview("빈 목록") {
  ProjectPickerView(recent: [])
}

#Preview("최근 작품") {
  ProjectPickerView(recent: [
    RecentProject(path: "/Users/me/Documents/달빛 아래 검.novel", title: "달빛 아래 검", episodeCount: 212, lastOpened: .now.addingTimeInterval(-86_400)),
    RecentProject(path: "/Users/me/Desktop/시험용 단편.novel", title: "시험용 단편", episodeCount: 3, lastOpened: .now.addingTimeInterval(-86_400 * 8)),
  ])
}

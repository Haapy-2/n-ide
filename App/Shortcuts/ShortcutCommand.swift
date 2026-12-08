import Foundation

/// Menu commands whose shortcuts can be changed in Settings, and their defaults (keep in sync with the DESIGN.md ch.7 table).
/// When adding a menu command, add one line here and read it in the menu with `ShortcutSettings.shortcut(_:)`.
enum ShortcutCommand: String, CaseIterable, Identifiable {
  case newProject, openOther, switchProject, saveNow
  /// Pictures no body or snapshot uses, to the Trash (PLAN ch.19 G2). No default shortcut.
  case cleanUpImages
  /// Episodes as per-episode folders with `[그림 N]` bodies (PLAN ch.19 #5). No default shortcut.
  case serialExport
  /// Snapshot on save. Used only when enabled in Settings; meanwhile the save-now / take-snapshot fields lock.
  case saveWithSnapshot
  case takeSnapshot, showSnapshots
  /// ⌘F opens the same project search, starting from the editor's selected words.
  case find, searchProject
  /// Select next occurrence (⌘D, PLAN ch.16). Works only when the editor has keyboard focus.
  case selectNextOccurrence
  /// Put pictures into the manuscript (PLAN ch.19). No default shortcut.
  case insertImage
  case newEpisode, previousEpisode, nextEpisode, renameEpisode, trashEpisode, episodeGoal
  /// Move the current episode one sidebar row: the keyboard path for dragging (WCAG 2.5.7).
  case moveEpisodeUp, moveEpisodeDown
  /// Episode groups. No default shortcut.
  case groupEpisodes, ungroupEpisodes
  /// Front project's writing / design window (PLAN ch.20 #0).
  case writingWindow, designWindow
  /// Writing window left half, design window right half; choosing it again puts them back.
  case sideBySide
  case newCard, newTextBox, connectObjects
  case zoomIn, zoomOut, actualSize, fitAll

  var id: Self { self }

  /// Menu item name. The menu uses this name too.
  var title: String {
    switch self {
    case .newProject: "새 작품…"
    case .openOther: "다른 위치에서 열기…"
    case .switchProject: "작품 전환…"
    case .saveNow: "지금 저장"
    case .cleanUpImages: "안 쓰는 그림 정리…"
    case .serialExport: "연재용 내보내기…"
    case .saveWithSnapshot: "저장하면서 스냅샷 찍기"
    case .takeSnapshot: "스냅샷 찍기"
    case .showSnapshots: "스냅샷 보기…"
    case .find: "찾기"
    case .searchProject: "작품 전체 검색"
    case .selectNextOccurrence: "같은 말 하나 더 고르기"
    case .insertImage: "그림 넣기…"
    case .newEpisode: "새 회차"
    case .previousEpisode: "이전 회차"
    case .nextEpisode: "다음 회차"
    case .moveEpisodeUp: "위로 옮기기"
    case .moveEpisodeDown: "아래로 옮기기"
    case .renameEpisode: "이름 변경…"
    case .trashEpisode: "휴지통으로 이동…"
    case .episodeGoal: "목표 글자 수…"
    case .groupEpisodes: "묶기…"
    case .ungroupEpisodes: "묶음 풀기"
    case .writingWindow: "집필 창"
    case .designWindow: "설계 창"
    case .sideBySide: "설계 창을 옆에 놓기"
    case .newCard: "새 카드"
    case .newTextBox: "새 글 상자"
    case .connectObjects: "선 잇기…"
    case .zoomIn: "확대"
    case .zoomOut: "축소"
    case .actualSize: "실제 크기"
    case .fitAll: "모두 보기"
    }
  }

  var category: Category {
    switch self {
    case .newProject, .openOther, .switchProject, .saveNow, .saveWithSnapshot, .cleanUpImages, .serialExport: .file
    case .takeSnapshot, .showSnapshots: .snapshot
    case .find, .searchProject, .selectNextOccurrence, .insertImage: .edit
    case .newEpisode, .previousEpisode, .nextEpisode, .moveEpisodeUp, .moveEpisodeDown, .renameEpisode, .trashEpisode, .episodeGoal,
      .groupEpisodes, .ungroupEpisodes:
      .episode
    case .writingWindow, .designWindow, .sideBySide: .window
    case .newCard, .newTextBox, .connectObjects, .zoomIn, .zoomOut, .actualSize, .fitAll: .canvas
    }
  }

  var defaultCombo: KeyCombo? {
    switch self {
    case .newProject: KeyCombo("n", [.command, .shift])
    case .openOther: KeyCombo("o", [.command])
    case .switchProject: KeyCombo("o", [.command, .shift])
    case .saveNow: KeyCombo("s", [.command])
    // Same ⌘S as save now. The two are never active at once, so they don't clash (ShortcutSettings.isActive).
    case .saveWithSnapshot: KeyCombo("s", [.command])
    // ⌥⌘S clashes with the system "Show Sidebar", so ⌃⌘S
    case .takeSnapshot: KeyCombo("s", [.command, .control])
    case .showSnapshots: KeyCombo("s", [.command, .shift])
    case .find: KeyCombo("f", [.command])
    case .searchProject: KeyCombo("f", [.command, .shift])
    case .selectNextOccurrence: KeyCombo("d", [.command])
    case .newEpisode: KeyCombo("n", [.command])
    case .previousEpisode: KeyCombo(.upArrow, [.command, .option])
    case .nextEpisode: KeyCombo(.downArrow, [.command, .option])
    case .moveEpisodeUp: KeyCombo(.upArrow, [.command, .option, .control])
    case .moveEpisodeDown: KeyCombo(.downArrow, [.command, .option, .control])
    case .renameEpisode: KeyCombo("r", [.command, .shift])
    case .trashEpisode: KeyCombo(.delete, [.command, .option])
    case .writingWindow: KeyCombo("1", [.command])
    case .designWindow: KeyCombo("2", [.command])
    case .sideBySide: KeyCombo("2", [.command, .option])
    case .zoomIn: KeyCombo("=", [.command])
    case .zoomOut: KeyCombo("-", [.command])
    case .actualSize: KeyCombo("0", [.command])
    case .episodeGoal, .groupEpisodes, .ungroupEpisodes, .insertImage, .cleanUpImages, .serialExport, .newCard, .newTextBox,
      .connectObjects, .fitAll:
      nil
    }
  }

  enum Category: CaseIterable {
    case file, edit, snapshot, episode, window, canvas

    var title: String {
      switch self {
      case .file: "파일"
      case .edit: "편집"
      case .snapshot: "스냅샷"
      case .episode: "회차"
      case .window: "윈도우"
      case .canvas: "캔버스"
      }
    }

    var commands: [ShortcutCommand] { ShortcutCommand.allCases.filter { $0.category == self } }
  }
}

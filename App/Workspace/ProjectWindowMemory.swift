import Foundation

/// What this Mac remembers about one project's two windows (PLAN ch.20 #0): frames, sidebar state, and the frames from before
/// `설계 창을 옆에 놓기` so choosing it again puts them back (non-nil = side by side).
/// Keyed by the project folder: project.json has no ID, and a moved folder only loses window places.
struct ProjectWindowMemory: Codable, Equatable {
  struct BeforeSideBySide: Codable, Equatable {
    var writingFrame: String?
    var designFrame: String?
    var writingSidebarHidden: Bool
  }

  /// `NSWindow.frameDescriptor` strings: they carry the screen too, so a frame from an unplugged display lands on-screen.
  var writingFrame: String?
  var designFrame: String?
  var writingSidebarHidden: Bool
  var designSidebarHidden: Bool
  var beforeSideBySide: BeforeSideBySide?

  init() {
    writingSidebarHidden = false
    designSidebarHidden = false
  }

  var isSideBySide: Bool { beforeSideBySide != nil }

  func frame(for role: WorkspaceView.Role) -> String? {
    role == .writing ? writingFrame : designFrame
  }

  mutating func setFrame(_ frame: String, for role: WorkspaceView.Role) {
    if role == .writing { writingFrame = frame } else { designFrame = frame }
  }

  func sidebarHidden(for role: WorkspaceView.Role) -> Bool {
    role == .writing ? writingSidebarHidden : designSidebarHidden
  }

  mutating func setSidebarHidden(_ hidden: Bool, for role: WorkspaceView.Role) {
    if role == .writing { writingSidebarHidden = hidden } else { designSidebarHidden = hidden }
  }

  static func key(for folder: URL) -> String { "projectWindows." + folder.path(percentEncoded: false) }

  static func load(for folder: URL, from defaults: UserDefaults = .standard) -> Self {
    guard let data = defaults.data(forKey: key(for: folder)),
      let memory = try? JSONDecoder().decode(Self.self, from: data)
    else { return Self() }
    return memory
  }

  func save(for folder: URL, to defaults: UserDefaults = .standard) {
    guard let data = try? JSONEncoder().encode(self) else { return }
    defaults.set(data, forKey: Self.key(for: folder))
  }

  /// Writing window on the left half, design window on the right. Whole points, so the two meet without a gap.
  static func sideBySideFrames(in visible: CGRect) -> (writing: CGRect, design: CGRect) {
    let left = (visible.width / 2).rounded(.down)
    let writing = CGRect(x: visible.minX, y: visible.minY, width: left, height: visible.height)
    let design = CGRect(x: visible.minX + left, y: visible.minY, width: visible.width - left, height: visible.height)
    return (writing, design)
  }
}

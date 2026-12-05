import AppKit
import SwiftUI

/// Places each project's writing and design windows (PLAN ch.20 #0): puts back the frame this Mac remembers for that project,
/// remembers moves and resizes, and `설계 창을 옆에 놓기` splits the screen's visible area in two (choosing it again restores).
/// SwiftUI has no way to move a window that's already open, hence AppKit here.
@MainActor
final class ProjectWindowPlacement {
  static let shared = ProjectWindowPlacement()

  private let defaults: UserDefaults
  private var probes: [Key: WeakProbe] = [:]
  /// Side by side was chosen before the design window existed: arrange when it joins.
  private var pendingSideBySide: Set<URL> = []
  /// Writing window is closing; its design window follows, and that close must not end side by side.
  private var closingProjects: Set<URL> = []
  /// Frames not yet written: an animated resize reports every step, so moves are written together a moment later.
  private var pendingFrames: [Key: String] = [:]

  private struct Key: Hashable {
    let folder: URL
    let role: WorkspaceView.Role
  }

  private struct WeakProbe {
    weak var probe: WindowPlacementProbe.ProbeView?
  }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // A move just before quitting is still waiting to be written; windows get no close notice at quit.
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.writePendingFrames() }
    }
  }

  func memory(for folder: URL) -> ProjectWindowMemory { .load(for: folder, from: defaults) }

  private func update(_ folder: URL, _ change: (inout ProjectWindowMemory) -> Void) {
    var memory = memory(for: folder)
    change(&memory)
    memory.save(for: folder, to: defaults)
  }

  private func probe(_ folder: URL, _ role: WorkspaceView.Role) -> WindowPlacementProbe.ProbeView? {
    probes[Key(folder: folder, role: role)]?.probe
  }

  func attach(_ probe: WindowPlacementProbe.ProbeView) {
    guard let window = probe.window else { return }
    probes[Key(folder: probe.folder, role: probe.role)] = WeakProbe(probe: probe)
    if probe.role == .writing { closingProjects.remove(probe.folder) }
    if let frame = memory(for: probe.folder).frame(for: probe.role), !window.styleMask.contains(.fullScreen) {
      window.setFrame(from: frame)
    }
    if probe.role == .design, pendingSideBySide.remove(probe.folder) != nil { arrange(probe.folder) }
  }

  func windowMoved(_ probe: WindowPlacementProbe.ProbeView) {
    guard let window = probe.window, !window.styleMask.contains(.fullScreen), !window.inLiveResize,
      self.probe(probe.folder, probe.role) === probe
    else { return }
    let wasEmpty = pendingFrames.isEmpty
    pendingFrames[Key(folder: probe.folder, role: probe.role)] = window.frameDescriptor
    guard wasEmpty else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.writePendingFrames() }
  }

  private func writePendingFrames() {
    let frames = pendingFrames
    pendingFrames = [:]
    for (key, frame) in frames { update(key.folder) { $0.setFrame(frame, for: key.role) } }
  }

  func windowWillClose(_ probe: WindowPlacementProbe.ProbeView) {
    windowMoved(probe)
    writePendingFrames()
    let folder = probe.folder
    if probe.role == .writing {
      closingProjects.insert(folder)
    } else if !closingProjects.contains(folder) {
      // Closing only the design window ends side by side; the writing window stays where it is.
      update(folder) { $0.beforeSideBySide = nil }
    } else {
      closingProjects.remove(folder)
    }
    if self.probe(folder, probe.role) === probe { probes[Key(folder: folder, role: probe.role)] = nil }
  }

  func sidebarChanged(_ hidden: Bool, folder: URL, role: WorkspaceView.Role) {
    update(folder) { $0.setSidebarHidden(hidden, for: role) }
  }

  /// `openDesign` opens (or fronts) the project's design window; arranging waits for it to join.
  func toggleSideBySide(_ folder: URL, openDesign: () -> Void) {
    if let before = memory(for: folder).beforeSideBySide {
      update(folder) { $0.beforeSideBySide = nil }
      restore(folder, before)
      return
    }
    guard let writing = probe(folder, .writing)?.window else { return }
    if writing.styleMask.contains(.fullScreen) || probe(folder, .design)?.window?.styleMask.contains(.fullScreen) == true {
      SystemDialogs.showError(
        "전체 화면에서는 옆에 놓을 수 없어요",
        message: "전체 화면을 끄고 다시 골라 주세요. 전체 화면으로 나란히 쓰려면 초록 버튼에 포인터를 올리고 화면 왼쪽·오른쪽 배치를 고르면 돼요.")
      return
    }
    if probe(folder, .design)?.window != nil {
      arrange(folder)
    } else {
      pendingSideBySide.insert(folder)
    }
    openDesign()
  }

  private func arrange(_ folder: URL) {
    guard let writingProbe = probe(folder, .writing), let writing = writingProbe.window,
      let design = probe(folder, .design)?.window, let screen = writing.screen ?? NSScreen.main
    else { return }
    let before = ProjectWindowMemory.BeforeSideBySide(
      writingFrame: writing.frameDescriptor, designFrame: design.frameDescriptor,
      writingSidebarHidden: writingProbe.sidebarHidden.wrappedValue)
    update(folder) { $0.beforeSideBySide = before }
    // Half a screen is too narrow for the sidebar beside the page (DESIGN ch.3).
    writingProbe.sidebarHidden.wrappedValue = true
    let frames = ProjectWindowMemory.sideBySideFrames(in: screen.visibleFrame)
    writing.setFrame(frames.writing, display: true, animate: true)
    design.setFrame(frames.design, display: true, animate: true)
    design.orderFront(nil)
  }

  private func restore(_ folder: URL, _ before: ProjectWindowMemory.BeforeSideBySide) {
    if let writingProbe = probe(folder, .writing) {
      if let frame = before.writingFrame { writingProbe.window?.setFrame(from: frame) }
      writingProbe.sidebarHidden.wrappedValue = before.writingSidebarHidden
    }
    if let frame = before.designFrame { probe(folder, .design)?.window?.setFrame(from: frame) }
  }
}

/// Joins the hosting window to `ProjectWindowPlacement` and reports its moves, resizes and closing.
struct WindowPlacementProbe: NSViewRepresentable {
  let folder: URL
  let role: WorkspaceView.Role
  @Binding var sidebarHidden: Bool
  var placement: ProjectWindowPlacement = .shared

  func makeNSView(context: Context) -> ProbeView {
    ProbeView(folder: folder, role: role, sidebarHidden: $sidebarHidden, placement: placement)
  }

  func updateNSView(_ nsView: ProbeView, context: Context) {
    nsView.sidebarHidden = $sidebarHidden
  }

  final class ProbeView: NSView {
    let folder: URL
    let role: WorkspaceView.Role
    var sidebarHidden: Binding<Bool>
    private let placement: ProjectWindowPlacement

    init(folder: URL, role: WorkspaceView.Role, sidebarHidden: Binding<Bool>, placement: ProjectWindowPlacement) {
      self.folder = folder
      self.role = role
      self.sidebarHidden = sidebarHidden
      self.placement = placement
      super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      NotificationCenter.default.removeObserver(self)
      guard let window else { return }
      for name in [NSWindow.didMoveNotification, NSWindow.didEndLiveResizeNotification, NSWindow.didResizeNotification] {
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: name, object: window)
      }
      NotificationCenter.default.addObserver(
        self, selector: #selector(willClose), name: NSWindow.willCloseNotification, object: window)
      // Deferred so SwiftUI has applied its own default size first; otherwise it would cover the remembered frame.
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        placement.attach(self)
      }
    }

    @objc private func moved() { placement.windowMoved(self) }

    @objc private func willClose() { placement.windowWillClose(self) }
  }
}

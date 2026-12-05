import AppKit
import SwiftUI

/// Makes the split view's divider line next to the sidebar invisible (card style). SwiftUI has no setting for it, so the
/// system's divider views are masked away. Not removed, and not `alphaValue = 0`: a fully transparent divider still drags
/// but no longer shows the resize cursor.
/// They are private classes matched by name; if a macOS update renames them the line only comes back (SidebarDividerTests).
struct SplitDividerVisibility: NSViewRepresentable {
  let isHidden: Bool

  static let dividerClassNames: Set<String> = ["NSSplitDividerView", "_NSSplitViewShadowView"]

  func makeNSView(context: Context) -> ProbeView { ProbeView() }

  func updateNSView(_ nsView: ProbeView, context: Context) {
    nsView.hidesDivider = isHidden
  }

  final class ProbeView: NSView {
    var hidesDivider = false {
      didSet { scheduleApply() }
    }

    private var splitView: NSSplitView? {
      sequence(first: self as NSView, next: \.superview).lazy.compactMap { $0 as? NSSplitView }.first
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      NotificationCenter.default.removeObserver(self)
      guard window != nil, let splitView else { return }
      // Collapsing and expanding the sidebar can bring in new divider views.
      NotificationCenter.default.addObserver(
        self, selector: #selector(splitViewResized), name: NSSplitView.didResizeSubviewsNotification, object: splitView)
      scheduleApply()
    }

    override func layout() {
      super.layout()
      scheduleApply()
    }

    @objc private func splitViewResized() { scheduleApply() }

    // Deferred so it runs after the split view has finished adding its own subviews.
    private func scheduleApply() {
      DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    private func apply() {
      guard let splitView else { return }
      for view in splitView.subviews where SplitDividerVisibility.dividerClassNames.contains(view.className) {
        view.wantsLayer = true
        guard (view.layer?.mask != nil) != hidesDivider else { continue }
        // An empty mask layer draws nothing of the view.
        view.layer?.mask = hidesDivider ? CALayer() : nil
      }
    }
  }
}

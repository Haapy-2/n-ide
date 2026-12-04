import AppKit
import SwiftUI

/// Opens the split view's sidebar at its ideal width when it comes up narrower than its minimum.
/// SwiftUI ignores `navigationSplitViewColumnWidth` here: a window with no saved split position opens its sidebar at 144pt.
/// A width inside the range (one the user dragged to and the system saved) is left alone.
struct SidebarColumnWidth: NSViewRepresentable {
  let minimum: CGFloat
  let ideal: CGFloat

  func makeNSView(context: Context) -> ProbeView { ProbeView(minimum: minimum, ideal: ideal) }

  func updateNSView(_ nsView: ProbeView, context: Context) {}

  final class ProbeView: NSView {
    private let minimum: CGFloat
    private let ideal: CGFloat

    init(minimum: CGFloat, ideal: CGFloat) {
      self.minimum = minimum
      self.ideal = ideal
      super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard window != nil else { return }
      // Deferred so the split view has applied its restored position first.
      DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    private func apply() {
      guard
        let splitView = sequence(first: self as NSView, next: \.superview).lazy.compactMap({ $0 as? NSSplitView }).first,
        let sidebar = splitView.arrangedSubviews.first, !splitView.isSubviewCollapsed(sidebar)
      else { return }
      let width = sidebar.frame.width
      guard width > 0, width < minimum else { return }
      splitView.setPosition(ideal, ofDividerAt: 0)
    }
  }
}

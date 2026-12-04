import AppKit
import SwiftUI

/// Moves the window's three traffic lights down by `drop` points (card sidebar: the mockup has them lower than the system's
/// toolbar centre). The system puts them back on resize, key changes and the like, so every frame change is answered.
struct TrafficLightDrop: NSViewRepresentable {
  let drop: CGFloat

  func makeNSView(context: Context) -> ProbeView { ProbeView() }

  func updateNSView(_ nsView: ProbeView, context: Context) {
    nsView.drop = drop
  }

  final class ProbeView: NSView {
    var drop: CGFloat = 0 {
      didSet { if drop != oldValue { apply() } }
    }
    private var hasMoved = false
    private static let types: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      NotificationCenter.default.removeObserver(self)
      guard let window else { return }
      for button in Self.types.compactMap({ window.standardWindowButton($0) }) {
        button.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
          self, selector: #selector(windowChanged), name: NSView.frameDidChangeNotification, object: button)
      }
      for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didExitFullScreenNotification] {
        NotificationCenter.default.addObserver(self, selector: #selector(windowChanged), name: name, object: window)
      }
      // The buttons are positioned after this view joins the window.
      windowChanged()
    }

    // Now, so a live resize doesn't flicker, and again afterwards: the system places the buttons one by one and can move a
    // later one without a notification reaching us.
    @objc private func windowChanged() {
      apply()
      DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    // Computed from the system's centred position, not from where the button is now, so repeating it can't drift.
    private func apply() {
      guard let window, !window.styleMask.contains(.fullScreen), drop != 0 || hasMoved else { return }
      hasMoved = drop != 0
      for button in Self.types.compactMap({ window.standardWindowButton($0) }) {
        guard let container = button.superview else { continue }
        let centred = ((container.bounds.height - button.frame.height) / 2).rounded()
        let target = container.isFlipped ? centred + drop : centred - drop
        if button.frame.origin.y != target { button.setFrameOrigin(NSPoint(x: button.frame.origin.x, y: target)) }
      }
    }
  }
}

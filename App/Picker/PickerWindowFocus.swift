import AppKit
import SwiftUI

/// Makes the picker's window the key window each time it is shown.
/// Reopened by 작품 전환 while a workspace window is key, SwiftUI brings the picker to the front but leaves the
/// workspace key, so ↑↓ and ↩ go to the manuscript (B-003). SwiftUI has no way to make a window key (PLAN decision 90).
struct PickerWindowFocus: NSViewRepresentable {
  /// Changes each time the picker appears; the window is reused, so the view itself isn't recreated.
  let shownCount: Int

  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    guard context.coordinator.handledCount != shownCount else { return }
    context.coordinator.handledCount = shownCount
    // On the next turn: the menu or key event that opened the picker hands key status back when it finishes.
    DispatchQueue.main.async {
      guard let window = view.window, window.isVisible, !window.isKeyWindow else { return }
      window.makeKeyAndOrderFront(nil)
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  final class Coordinator {
    var handledCount = -1
  }
}

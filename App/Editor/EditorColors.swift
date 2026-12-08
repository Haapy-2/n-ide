import AppKit

/// Color tokens used by AppKit views (editor, canvas board). Values are in Resources/Colors.xcassets.
nonisolated extension NSColor {
  static let paper = NSColor(named: "paper")!
  static let ink = NSColor(named: "ink")!
  static let inkMuted = NSColor(named: "inkMuted")!
  static let accentToken = NSColor(named: "accent")!
  static let ruleToken = NSColor(named: "rule")!
  static let inkMutedOnTint = NSColor(named: "inkMutedOnTint")!
  static let canvasCard = NSColor(named: "canvasCard")!
  static let canvasLine = NSColor(named: "canvasLine")!

  /// Selection: accent at 18% light, 28% dark (DESIGN.md ch.1).
  static let selectionToken = NSColor(name: nil) { appearance in
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    return NSColor(named: "accent")!.withAlphaComponent(dark ? 0.28 : 0.18)
  }
}

import AppKit
import XCTest

/// Contrast of the color tokens as the app resolves them (docs/DESIGN.md ch.1), in light, dark and both
/// increased-contrast looks, so a color change that breaks a pair fails here instead of in someone's eyes.
final class ColorContrastTests: XCTestCase {
  private static let looks: [NSAppearance.Name] = [
    .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
  ]

  /// WCAG AA for body-size text.
  func testTextPairsReachFourPointFive() {
    let pairs = [
      ("ink", "paper"), ("ink", "sidebar"), ("inkMuted", "paper"), ("inkMuted", "sidebar"),
      ("error", "paper"), ("error", "sidebar"), ("accent", "paper"),
      ("inkMutedOnTint", "diffRemoved"), ("inkMutedOnTint", "diffAdded"),
      ("ink", "diffRemoved"), ("ink", "diffAdded"), ("ink", "diffRemovedStrong"), ("ink", "diffAddedStrong"),
      ("ink", "canvasCard"), ("inkMutedOnTint", "canvasCard"),
    ]
    assertContrast(pairs, atLeast: 4.5)
  }

  /// WCAG non-text contrast: icons, the caret, and the marks left of changed lines.
  func testMarkPairsReachThree() {
    let pairs = [
      ("chromeText", "paper"), ("diffAddedMark", "diffAdded"), ("error", "diffRemoved"),
      ("caretRed", "paper"), ("caretGreen", "paper"), ("caretOrange", "paper"),
      ("canvasLine", "paper"), ("accent", "canvasCard"),
    ]
    assertContrast(pairs, atLeast: 3)
  }

  private func assertContrast(_ pairs: [(String, String)], atLeast minimum: Double, line: UInt = #line) {
    for look in Self.looks {
      for (front, back) in pairs {
        guard let a = luminance(front, look), let b = luminance(back, look) else {
          XCTFail("색 \(front) 또는 \(back)을 \(look.rawValue)에서 읽지 못함", line: line)
          continue
        }
        let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
        XCTAssertGreaterThanOrEqual(
          ratio, minimum, "\(front) / \(back) (\(look.rawValue)): \(String(format: "%.2f", ratio))", line: line)
      }
    }
  }

  /// Relative luminance of the named color resolved for `look`.
  private func luminance(_ name: String, _ look: NSAppearance.Name) -> Double? {
    guard let color = NSColor(named: name), let appearance = NSAppearance(named: look) else { return nil }
    var resolved: NSColor?
    appearance.performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) }
    guard let resolved else { return nil }
    func linear(_ channel: CGFloat) -> Double {
      let c = Double(channel)
      return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(resolved.redComponent) + 0.7152 * linear(resolved.greenComponent)
      + 0.0722 * linear(resolved.blueComponent)
  }
}

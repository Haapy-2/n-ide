import NovelCore
import SwiftUI

/// How one card, text box or unknown object looks (mockup `docs/mockups/jieum.html` "설계 창"). Drawing is provisional until
/// the rendering experiment in 15-3 (undecided 42); sizes come from the object's frame.
struct CanvasObjectView: View {
  static let cardPadding = EdgeInsets(top: 10, leading: 12, bottom: 9, trailing: 12)

  let object: CanvasObject
  let isSelected: Bool
  /// Shown instead of the text while writing.
  var editor: AnyView?

  var body: some View {
    content
      .frame(width: object.frame.width, height: object.frame.height, alignment: .topLeading)
      .background {
        if object.kind == .card {
          RoundedRectangle(cornerRadius: 6).fill(Color.canvasCard)
        } else if !isKnown {
          RoundedRectangle(cornerRadius: 6).strokeBorder(Color.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
      }
      .clipShape(.rect(cornerRadius: 6))
      // After the clip: the ring sits outside the card.
      .overlay {
        if isSelected {
          RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accent, lineWidth: 2).padding(-2)
        }
      }
      .rotationEffect(.degrees(object.rotation))
  }

  private var isKnown: Bool { object.kind == .card || object.kind == .textBox }

  @ViewBuilder
  private var content: some View {
    if let editor {
      editor.padding(object.kind == .card ? Self.cardPadding : EdgeInsets())
    } else if !isKnown {
      Text("이 앱에서 아직 못 보여 주는 물체예요")
        .font(.system(size: 11))
        .foregroundStyle(.mutedInk)
        .padding(8)
    } else {
      let lines = Self.split(object.text)
      VStack(alignment: .leading, spacing: object.kind == .card ? 3 : 2) {
        if !lines.first.isEmpty {
          Text(lines.first)
            .font(.system(size: object.kind == .card ? 12 : 15, weight: .semibold))
            .foregroundStyle(Color.ink)
        }
        if !lines.rest.isEmpty {
          Text(lines.rest)
            .font(.system(size: object.kind == .card ? 12 : 11))
            .foregroundStyle(object.kind == .card ? Color.inkMutedOnTint : Color.inkMuted)
        }
      }
      .lineSpacing(object.kind == .card ? 4 : 2)
      .padding(object.kind == .card ? Self.cardPadding : EdgeInsets())
    }
  }

  /// First line is the title; the rest is the body.
  static func split(_ text: String) -> (first: String, rest: String) {
    guard let newline = text.firstIndex(of: "\n") else { return (text, "") }
    return (String(text[..<newline]), String(text[text.index(after: newline)...]))
  }

  /// What VoiceOver reads for one object: "카드 · 첫 줄" (decision 64).
  static func accessibilityName(_ object: CanvasObject) -> String {
    let kind =
      switch object.kind {
      case .card: "카드"
      case .textBox: "글 상자"
      case .connector: "선"
      default: "모르는 물체"
      }
    let first = split(object.text).first
    return first.isEmpty ? kind : "\(kind) · \(first)"
  }
}

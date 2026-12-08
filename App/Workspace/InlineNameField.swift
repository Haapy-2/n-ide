import SwiftUI

/// Name typed in place of a sidebar row's title (rename, or a new item's name), as in a code editor's file tree.
/// ↩ or clicking elsewhere commits, esc cancels. Focus comes on appear, which selects the whole name.
struct InlineNameField: View {
  let initial: String
  var placeholder = "제목 없음"
  var font: Font = .system(size: 13)
  let onCommit: (String) -> Void
  let onCancel: () -> Void

  @State private var text = ""
  @State private var isDone = false
  @State private var isShown = false
  @FocusState private var isFocused: Bool

  /// The slip reaches this far past the text, then the same negative padding takes it back:
  /// the typed name stays on the line of the other titles and the row keeps its height.
  private static let slipInset = EdgeInsets(top: 3, leading: 6, bottom: 3, trailing: 6)

  var body: some View {
    TextField(placeholder, text: $text)
      .textFieldStyle(.plain)
      .font(font)
      .foregroundStyle(Color.ink)
      .lineLimit(1)
      .focused($isFocused)
      .padding(Self.slipInset)
      // A slip of paper on the sidebar glass (DESIGN ch.9): opaque paper, 1pt rule, the row's 6pt corner.
      // No accent ring: the caret and the selected name already take the accent's one spot.
      .background(Color.paper, in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.rule, lineWidth: 1))
      .padding(EdgeInsets(
        top: -Self.slipInset.top, leading: -Self.slipInset.leading,
        bottom: -Self.slipInset.bottom, trailing: -Self.slipInset.trailing))
      .opacity(isShown ? 1 : 0)
      .onAppear {
        withAnimation(.easeOut(duration: 0.15)) { isShown = true }
        text = initial
        // Focusing in the same turn as the row swap is dropped: the field isn't in the window yet.
        DispatchQueue.main.async { isFocused = true }
      }
      .onSubmit { finish(commit: true) }
      .onExitCommand { finish(commit: false) }
      .onChange(of: isFocused) { _, focused in
        // Losing focus (click elsewhere) commits. The binding takes the last composed Hangul syllable only after
        // the field editor ends editing, so read it one turn later.
        if !focused { DispatchQueue.main.async { finish(commit: true) } }
      }
      .accessibilityLabel("이름")
  }

  private func finish(commit: Bool) {
    guard !isDone else { return }
    isDone = true
    if commit { onCommit(text.trimmingCharacters(in: .whitespacesAndNewlines)) } else { onCancel() }
  }
}

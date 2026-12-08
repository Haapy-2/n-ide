import NovelCore
import SwiftUI

/// `선 잇기…` with one object picked: choose the other end from a list, so a connector can be made without a mouse
/// (decision 64). ↑↓ to choose, ↩ to connect, esc to cancel.
struct CanvasConnectSheet: View {
  let canvas: CanvasFile
  let from: CanvasObjectID?
  let onDone: (CanvasObjectID?) -> Void

  @State private var target: CanvasObjectID?

  private var targets: [CanvasObject] {
    canvas.objects.filter { $0.kind != .connector && $0.id != from }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(from.flatMap { canvas.object($0) }.map { "\(CanvasObjectLayer.accessibilityName($0))에서 선 잇기" } ?? "선 잇기")
        .font(.system(size: 13, weight: .semibold))
      if targets.isEmpty {
        Text("이을 다른 카드나 글 상자가 없어요.")
          .font(.system(size: 12))
          .foregroundStyle(.mutedInk)
      } else {
        List(targets, selection: $target) { object in
          Text(CanvasObjectLayer.accessibilityName(object))
            .lineLimit(1)
            .tag(object.id)
        }
        .frame(minHeight: 160)
      }
      HStack {
        Spacer()
        Button("취소", role: .cancel) { onDone(nil) }
          .keyboardShortcut(.cancelAction)
        Button("잇기") { onDone(target) }
          .keyboardShortcut(.defaultAction)
          .disabled(target == nil)
      }
    }
    .padding(16)
    .frame(width: 320)
    .onAppear { target = targets.first?.id }
  }
}

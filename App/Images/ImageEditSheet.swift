import CoreGraphics
import NovelCore
import SwiftUI

/// Crop and turn window (decision 56). Shows a reduced copy only; the original is decoded once when the copy is written
/// (PLAN ch.19 #4). Drag a corner to crop, drag inside the box to move it, turn a quarter left or right.
struct ImageEditSheet: View {
  let url: URL
  let title: String
  let onCancel: () -> Void
  let onApply: (ImageEdit) -> Void

  @State private var edit = ImageEdit()
  @State private var preview: CGImage?
  /// `preview` turned by `edit.quarterTurns`
  @State private var turned: CGImage?
  @State private var failed = false
  @State private var dragStart: ImageEdit.Box?

  nonisolated private static let previewPixels = 1600
  private static let handle: CGFloat = 12
  /// Room around the picture for a whole handle and its grab area, so corners at the picture's edge aren't clipped.
  private static let margin: CGFloat = 16

  var body: some View {
    VStack(spacing: 14) {
      Text(title)
        .font(.system(size: 13, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
      ZStack {
        Color.ink.opacity(0.06)
        if let turned {
          canvas(turned)
        } else if failed {
          Text("그림을 읽지 못했어요.")
            .font(.system(size: 13))
            .foregroundStyle(Color.inkMuted)
        } else {
          ProgressView().controlSize(.small)
        }
      }
      .frame(width: 600, height: 420)
      .clipShape(RoundedRectangle(cornerRadius: 6))
      HStack(spacing: 8) {
        Button("왼쪽으로 돌리기", systemImage: "rotate.left") { turn(clockwise: false) }
        Button("오른쪽으로 돌리기", systemImage: "rotate.right") { turn(clockwise: true) }
        Button("처음대로") { reset() }
          .disabled(edit.isIdentity)
        Spacer()
        Button("취소", role: .cancel, action: onCancel)
          .keyboardShortcut(.cancelAction)
        Button("적용") { onApply(edit) }
          .keyboardShortcut(.defaultAction)
          .disabled(edit.isIdentity || turned == nil)
      }
      .labelStyle(.iconOnly)
      .disabled(failed)
    }
    .padding(20)
    .task {
      let url = url
      let loaded = await Task.detached(priority: .userInitiated) {
        ImageEditRendering.load(url, maxPixel: Self.previewPixels)
      }.value
      preview = loaded
      turned = loaded
      failed = loaded == nil
    }
  }

  // MARK: - Canvas

  private func canvas(_ image: CGImage) -> some View {
    GeometryReader { geometry in
      let frame = Self.fitted(CGSize(width: image.width, height: image.height), in: geometry.size, margin: Self.margin)
      let box = CGRect(
        x: frame.minX + edit.crop.x * frame.width, y: frame.minY + edit.crop.y * frame.height,
        width: edit.crop.width * frame.width, height: edit.crop.height * frame.height)
      ZStack(alignment: .topLeading) {
        Image(decorative: image, scale: 1)
          .resizable()
          .frame(width: frame.width, height: frame.height)
          .offset(x: frame.minX, y: frame.minY)
        // Dim everything but the box.
        Path { path in
          path.addRect(frame)
          path.addRect(box)
        }
        .fill(Color.scrim, style: FillStyle(eoFill: true))
        Rectangle()
          .strokeBorder(Color.accent, lineWidth: 1.5)
          .frame(width: box.width, height: box.height)
          .contentShape(Rectangle())
          .offset(x: box.minX, y: box.minY)
          .gesture(drag(frame: frame) { start, dx, dy in
            ImageEdit.Box(x: start.x + dx, y: start.y + dy, width: start.width, height: start.height)
          })
        ForEach(Corner.allCases, id: \.self) { corner in
          Circle()
            .fill(Color.accent)
            .frame(width: Self.handle, height: Self.handle)
            .contentShape(Rectangle().inset(by: -6))
            .offset(x: corner.point(in: box).x - Self.handle / 2, y: corner.point(in: box).y - Self.handle / 2)
            .gesture(drag(frame: frame) { start, dx, dy in corner.resize(start, dx: dx, dy: dy) })
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("자를 부분")
  }

  /// Drag in fractions of the picture. Moving keeps the size (clamped inside by `setCrop`); corners resize.
  private func drag(
    frame: CGRect, change: @escaping (ImageEdit.Box, Double, Double) -> ImageEdit.Box
  ) -> some Gesture {
    DragGesture(minimumDistance: 1)
      .onChanged { value in
        let start = dragStart ?? edit.crop
        dragStart = start
        edit.setCrop(change(start, value.translation.width / frame.width, value.translation.height / frame.height))
      }
      .onEnded { _ in dragStart = nil }
  }

  private enum Corner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    func point(in box: CGRect) -> CGPoint {
      switch self {
      case .topLeft: CGPoint(x: box.minX, y: box.minY)
      case .topRight: CGPoint(x: box.maxX, y: box.minY)
      case .bottomLeft: CGPoint(x: box.minX, y: box.maxY)
      case .bottomRight: CGPoint(x: box.maxX, y: box.maxY)
      }
    }

    /// Moves only this corner's two edges, each kept inside the picture and short of the opposite edge.
    func resize(_ start: ImageEdit.Box, dx: Double, dy: Double) -> ImageEdit.Box {
      let side = ImageEdit.minimumSide
      var left = start.x
      var top = start.y
      var right = start.maxX
      var bottom = start.maxY
      switch self {
      case .topLeft, .bottomLeft: left = min(max(start.x + dx, 0), right - side)
      case .topRight, .bottomRight: right = max(min(start.maxX + dx, 1), left + side)
      }
      switch self {
      case .topLeft, .topRight: top = min(max(start.y + dy, 0), bottom - side)
      case .bottomLeft, .bottomRight: bottom = max(min(start.maxY + dy, 1), top + side)
      }
      return ImageEdit.Box(x: left, y: top, width: right - left, height: bottom - top)
    }
  }

  static func fitted(_ size: CGSize, in area: CGSize, margin: CGFloat = 0) -> CGRect {
    let inner = CGSize(width: max(area.width - margin * 2, 1), height: max(area.height - margin * 2, 1))
    let scale = min(inner.width / max(size.width, 1), inner.height / max(size.height, 1))
    let width = size.width * scale
    let height = size.height * scale
    return CGRect(x: (area.width - width) / 2, y: (area.height - height) / 2, width: width, height: height)
  }

  // MARK: - Turning

  private func turn(clockwise: Bool) {
    edit.rotate(clockwise: clockwise)
    redrawTurned()
  }

  private func reset() {
    edit = ImageEdit()
    turned = preview
  }

  private func redrawTurned() {
    guard let preview else { return }
    let turns = edit.quarterTurns
    Task {
      let image = await Task.detached(priority: .userInitiated) {
        ImageEditRendering.rotated(preview, quarterTurns: turns)
      }.value
      // A later turn may have finished first.
      if edit.quarterTurns == turns { turned = image }
    }
  }
}

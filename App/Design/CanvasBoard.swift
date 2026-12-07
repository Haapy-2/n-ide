import NovelCore
import SwiftUI

/// The canvas itself: dot paper, connectors, cards and text boxes (PLAN ch.20 #4, 15-2d). Drawing is provisional until the
/// rendering experiment (15-3); there is no zoom yet, the paper moves by dragging empty space.
/// Mouse: double-click empty space for a card, drag to move, double-click a card to write. Keyboard (decision 64): ⇥/⇧⇥
/// pick, arrows move 8pt (⇧ 40pt), ↩ write, esc deselect. Deleting is the 캔버스 menu's: ⌫ doesn't reach this view (PLAN ch.18).
struct CanvasBoard: View {
  static let cardSize = CGSize(width: 180, height: 100)
  static let textBoxSize = CGSize(width: 220, height: 44)
  static let margin: CGFloat = 40

  let canvas: CanvasFile
  let editable: Bool
  let session: CanvasEditSession
  @Binding var selection: Set<CanvasObjectID>
  @Binding var editing: CanvasObjectID?
  /// View position of canvas point (0, 0).
  @Binding var origin: CGPoint
  @Binding var visibleSize: CGSize
  let onAdd: (CanvasObject.Kind, CGPoint) -> Void
  let onRemove: () -> Void

  @State private var panStart: CGPoint?
  @State private var dragLast: CGSize?
  @FocusState private var focused: Bool

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .topLeading) {
        paper
          .contentShape(Rectangle())
          .gesture(panGesture)
          .onTapGesture(count: 2, coordinateSpace: .local) { location in
            editing = nil
            guard editable else { return }
            onAdd(.card, CGPoint(x: location.x - origin.x, y: location.y - origin.y))
          }
          .onTapGesture {
            editing = nil
            selection = []
            focused = true
          }
          .accessibilityHidden(true)

        ForEach(canvas.objects.filter { $0.kind != .connector }) { object in
          objectView(object)
        }
      }
      .onChange(of: geometry.size, initial: true) { visibleSize = geometry.size }
    }
    .clipped()
    .focusable(editing == nil)
    .focusEffectDisabled()
    .focused($focused)
    // These see keys typed into the card text field too, so each one stands aside while writing.
    .onKeyPress(.tab, phases: .down) { press in
      guard editing == nil else { return .ignored }
      pick(step: press.modifiers.contains(.shift) ? -1 : 1)
      return .handled
    }
    .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
      guard editing == nil else { return .ignored }
      return nudge(press.key, by: press.modifiers.contains(.shift) ? 40 : 8)
    }
    .onKeyPress(.return) {
      guard editing == nil else { return .ignored }
      return beginWriting() ? .handled : .ignored
    }
    .onKeyPress(.escape) {
      guard editing == nil, !selection.isEmpty else { return .ignored }
      selection = []
      return .handled
    }
    .onChange(of: editing) { if editing == nil { focused = true } }
    .onAppear { focused = true }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("캔버스")
  }

  // MARK: - Drawing

  private var paper: some View {
    Canvas { context, size in
      let spacing: CGFloat = 24
      let startX = origin.x.truncatingRemainder(dividingBy: spacing) - spacing
      let startY = origin.y.truncatingRemainder(dividingBy: spacing) - spacing
      var dots = Path()
      var y = startY
      while y < size.height + spacing {
        var x = startX
        while x < size.width + spacing {
          dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
          x += spacing
        }
        y += spacing
      }
      context.fill(dots, with: .color(.rule))

      for connector in canvas.objects where connector.kind == .connector {
        guard let ends = canvas.endpoints(of: connector) else { continue }
        let start = CGPoint(x: ends.start.x + origin.x, y: ends.start.y + origin.y)
        let end = CGPoint(x: ends.end.x + origin.x, y: ends.end.y + origin.y)
        let color: Color = selection.contains(connector.id) ? .accent : .canvasLine
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        context.stroke(line, with: .color(color), lineWidth: selection.contains(connector.id) ? 2 : 1.3)
        context.fill(Self.arrowHead(at: end, from: start), with: .color(color))
      }
    }
    .background(Color.paper)
  }

  static func arrowHead(at tip: CGPoint, from tail: CGPoint) -> Path {
    let angle = atan2(tip.y - tail.y, tip.x - tail.x)
    let length: CGFloat = 7
    let spread: CGFloat = .pi / 7
    var path = Path()
    path.move(to: tip)
    path.addLine(to: CGPoint(x: tip.x - length * cos(angle - spread), y: tip.y - length * sin(angle - spread)))
    path.addLine(to: CGPoint(x: tip.x - length * cos(angle + spread), y: tip.y - length * sin(angle + spread)))
    path.closeSubpath()
    return path
  }

  @ViewBuilder
  private func objectView(_ object: CanvasObject) -> some View {
    if editing == object.id {
      // No gestures here: clicks and drags inside belong to the text field.
      CanvasObjectView(
        object: object, isSelected: true,
        editor: AnyView(
          CardTextEditor(initialText: object.text, fontSize: object.kind == .card ? 12 : 15) { text in
            finishWriting(object.id, text: text)
          })
      )
      .offset(x: object.frame.x + origin.x, y: object.frame.y + origin.y)
    } else {
      CanvasObjectView(object: object, isSelected: selection.contains(object.id))
        .offset(x: object.frame.x + origin.x, y: object.frame.y + origin.y)
        .gesture(moveGesture(object.id), including: editable ? .all : .subviews)
        .onTapGesture(count: 2) {
          selection = [object.id]
          beginWriting()
        }
        .simultaneousGesture(
          TapGesture().modifiers(.shift).onEnded {
            selection.formSymmetricDifference([object.id])
            focused = true
          }
        )
        .onTapGesture {
          editing = nil
          if !selection.contains(object.id) { selection = [object.id] }
          focused = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CanvasObjectView.accessibilityName(object))
        .accessibilityAddTraits(selection.contains(object.id) ? [.isSelected] : [])
        .accessibilityAction(named: "글 쓰기") {
          selection = [object.id]
          beginWriting()
        }
    }
  }

  // MARK: - Mouse

  private var panGesture: some Gesture {
    DragGesture(minimumDistance: 3)
      .onChanged { value in
        let start = panStart ?? origin
        panStart = start
        origin = Self.clamped(CGPoint(x: start.x + value.translation.width, y: start.y + value.translation.height))
      }
      .onEnded { _ in panStart = nil }
  }

  private func moveGesture(_ id: CanvasObjectID) -> some Gesture {
    DragGesture(minimumDistance: 3)
      .onChanged { value in
        if dragLast == nil {
          editing = nil
          if !selection.contains(id) { selection = [id] }
          focused = true
          session.beginGesture()
          dragLast = .zero
        }
        let last = dragLast ?? .zero
        let ids = canvas.withGroups(selection)
        session.updateGesture {
          $0.move(ids, dx: value.translation.width - last.width, dy: value.translation.height - last.height)
        }
        dragLast = value.translation
      }
      .onEnded { _ in
        dragLast = nil
        session.endGesture("옮기기")
      }
  }

  /// Panning stays within the coordinate range so the paper can't be lost far away (C9).
  static func clamped(_ point: CGPoint) -> CGPoint {
    let limit = CanvasFile.coordinateLimit
    return CGPoint(x: min(max(point.x, -limit), limit), y: min(max(point.y, -limit), limit))
  }

  // MARK: - Editing

  private func finishWriting(_ id: CanvasObjectID, text: String) {
    if editing == id { editing = nil }
    session.perform("글 쓰기") { $0.setText(text, of: id) }
  }

  @discardableResult
  private func beginWriting() -> Bool {
    guard editable, selection.count == 1, let id = selection.first, let object = canvas.object(id),
      object.kind == .card || object.kind == .textBox
    else { return false }
    editing = id
    return true
  }

  // MARK: - Keyboard

  /// Back-to-front order, connectors included so they can be picked and deleted without a mouse.
  private func pick(step: Int) {
    let order = canvas.objects.map(\.id)
    guard !order.isEmpty else { return }
    let current = selection.count == 1 ? selection.first.flatMap { order.firstIndex(of: $0) } : nil
    let next = current.map { ($0 + step + order.count) % order.count } ?? (step > 0 ? 0 : order.count - 1)
    selection = [order[next]]
    if let object = canvas.object(order[next]), object.kind != .connector { reveal(object.frame) }
  }

  private func nudge(_ key: KeyEquivalent, by step: Double) -> KeyPress.Result {
    guard editable, !selection.isEmpty else { return .ignored }
    let (dx, dy): (Double, Double) =
      switch key {
      case .upArrow: (0, -step)
      case .downArrow: (0, step)
      case .leftArrow: (-step, 0)
      default: (step, 0)
      }
    let ids = canvas.withGroups(selection)
    session.perform("옮기기") { $0.move(ids, dx: dx, dy: dy) }
    return .handled
  }

  /// Scroll the paper so a picked object is in view.
  private func reveal(_ frame: CanvasRect) {
    guard visibleSize != .zero else { return }
    var next = origin
    let left = frame.x + origin.x
    let top = frame.y + origin.y
    if left < Self.margin { next.x += Self.margin - left }
    if left + frame.width > visibleSize.width - Self.margin {
      next.x -= left + frame.width - (visibleSize.width - Self.margin)
    }
    if top < Self.margin { next.y += Self.margin - top }
    if top + frame.height > visibleSize.height - Self.margin {
      next.y -= top + frame.height - (visibleSize.height - Self.margin)
    }
    origin = Self.clamped(next)
  }

  /// Where the paper starts when a canvas opens: its top-left object a margin away from the corner.
  static func startOrigin(for canvas: CanvasFile) -> CGPoint {
    let frames = canvas.objects.filter { $0.kind != .connector }.map(\.frame)
    guard let minX = frames.map(\.x).min(), let minY = frames.map(\.y).min() else {
      return CGPoint(x: margin, y: margin)
    }
    return clamped(CGPoint(x: margin - minX, y: margin - minY))
  }
}

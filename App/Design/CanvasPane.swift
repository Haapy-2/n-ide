import NovelCore
import SwiftUI

/// The design window's canvas area for the open plot (15-2d): the board, notices about how the file was read, the
/// read-only and conflict states, and the commands the 캔버스 menu sends. Opening and closing the file is the window's job
/// (`WorkspaceView`), so leaving through any path goes through the saver's leave snapshot.
struct CanvasPane: View {
  let saver: CanvasAutosaver
  let plotTitle: String
  let toasts: ToastCenter
  let episodeLinks: CanvasEpisodeLinks
  /// The writing window's episode while 따라가기 is on, nil while it is off.
  let followedEpisode: EpisodeID?
  let onOpenEpisode: (EpisodeID) -> Void

  @Environment(\.undoManager) private var undoManager
  @State private var session: CanvasEditSession?
  @State private var selection: Set<CanvasObjectID> = []
  @State private var editing: CanvasObjectID?
  @State private var viewport = CanvasViewport(originX: CanvasBoard.margin, originY: CanvasBoard.margin)
  @State private var visibleSize: CGSize = .zero
  @State private var connecting = false
  @AppStorage(AppSettingKey.canvasLineDashed) private var lastDashed = false
  @AppStorage(AppSettingKey.canvasLineArrow) private var lastArrow = true
  @AppStorage(AppSettingKey.canvasLineWidth) private var lastWidth = CanvasLineStyle.defaultWidth
  @AppStorage(AppSettingKey.canvasLineRoute) private var lastRoute = CanvasLineRoute.straight.rawValue

  private var editable: Bool { session?.canEdit ?? false }

  var body: some View {
    VStack(spacing: 0) {
      if let reason = saver.readOnlyReason {
        notice("읽기 전용: \(reason)")
      } else if case .failed(let message) = saver.status {
        notice("저장하지 못했어요: \(message)")
      }
      if let session {
        CanvasBoard(
          canvas: saver.canvas, editable: editable, session: session, selection: $selection, editing: $editing,
          viewport: $viewport, visibleSize: $visibleSize, onAdd: { add($0, at: $1) }, onRemove: removeSelection,
          onColor: setColor, onLineStyle: setLineStyle, onConnect: connectSides, onResetShape: resetShape, newLineStyle: newLineStyle,
          episodeLinks: episodeLinks, onToggleEpisode: toggleEpisode, onOpenEpisode: onOpenEpisode
        )
        .overlay(alignment: .bottomTrailing) { zoomLabel }
      } else {
        Color.paper
      }
    }
    .onAppear {
      let session = CanvasEditSession(saver: saver)
      session.undoManager = undoManager
      self.session = session
    }
    .onChange(of: undoManager) { session?.undoManager = undoManager }
    .onChange(of: plotTitle, initial: true) {
      let title = plotTitle
      session?.title = { title }
    }
    .onChange(of: followedEpisode) { follow() }
    .onChange(of: saver.plot) { reset() }
    .onChange(of: saver.reloadCount) { reset() }
    .onChange(of: saver.opened) { announceOpened() }
    .onChange(of: saver.canvas.objects.map(\.id)) {
      let ids = Set(saver.canvas.objects.map(\.id))
      selection.formIntersection(ids)
      if let editing, !ids.contains(editing) { self.editing = nil }
    }
    .alert("캔버스가 바깥에서 바뀌었어요", isPresented: isShowingConflict) {
      Button("이 앱의 내용 쓰기") { Task { await saver.keepAppVersion() } }
      Button("바깥에서 바뀐 내용 쓰기") { saver.useDiskVersion() }
    } message: {
      Text("다른 기기나 앱에서 이 플롯의 캔버스를 고쳤어요. 이 앱의 내용은 스냅샷으로 남겨 두었어요.")
    }
    .sheet(isPresented: $connecting) {
      CanvasConnectSheet(canvas: saver.canvas, from: connectSource) { target in
        connecting = false
        guard let target, let from = connectSource else { return }
        var made: CanvasObjectID?
        let style = newLineStyle
        session?.perform("선 잇기") { made = $0.connect(from, to: target, style: style) }
        if let made { selection = [made] }
      }
    }
    .focusedSceneValue(\.canvasActions, actions)
  }

  private func notice(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11))
      .foregroundStyle(.mutedInk)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 16)
      .padding(.vertical, 6)
      .background(Color.paper)
  }

  // MARK: - State

  /// Another canvas, or this one reloaded from outside: old selection, writing and ⌘Z history don't apply any more.
  private func reset() {
    selection = []
    editing = nil
    connecting = false
    session?.clearHistory()
    viewport = CanvasBoard.startViewport(for: saver.canvas)
  }

  private func announceOpened() {
    switch saver.opened {
    case .fromBackup:
      toasts.show("캔버스 파일이 깨져서 백업으로 열었어요. 깨진 파일은 옆에 남겨 두었어요.", systemImage: Toast.failureImage)
    case .loaded(repaired: true):
      toasts.show("캔버스에서 읽을 수 없는 물체를 빼고 열었어요. 저장하기 전까지 파일은 그대로예요.", systemImage: Toast.failureImage)
    default:
      break
    }
    viewport = CanvasBoard.startViewport(for: saver.canvas)
  }

  private var isShowingConflict: Binding<Bool> {
    Binding(get: { saver.conflict != nil }, set: { _ in })
  }

  // MARK: - Commands

  private var visibleCenter: CGPoint {
    let center = viewport.canvasPoint(CanvasPoint(x: visibleSize.width / 2, y: visibleSize.height / 2))
    return CGPoint(x: center.x, y: center.y)
  }

  /// Shown only away from 100%, so the usual case stays clean.
  @ViewBuilder
  private var zoomLabel: some View {
    if abs(viewport.scale - 1) > 0.001 {
      Text("\(Int((viewport.scale * 100).rounded()))%")
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(.mutedInk)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.paper.opacity(0.9), in: .rect(cornerRadius: 4))
        .padding(10)
        .allowsHitTesting(false)
    }
  }

  private func zoom(to scale: Double) {
    viewport.zoom(to: scale, around: CanvasPoint(x: visibleSize.width / 2, y: visibleSize.height / 2))
  }

  private func add(_ kind: CanvasObject.Kind, at point: CGPoint) {
    let size = kind == .card ? CanvasBoard.cardSize : CanvasBoard.textBoxSize
    let object = CanvasObject(
      kind: kind,
      frame: CanvasRect(
        x: (point.x - size.width / 2).rounded(), y: (point.y - size.height / 2).rounded(), width: size.width,
        height: size.height
      ).clamped())
    guard session?.perform(kind == .card ? "새 카드" : "새 글 상자", { $0.add(object) }) == true else { return }
    selection = [object.id]
    editing = object.id
  }

  private func removeSelection() {
    let ids = selection
    guard session?.perform("지우기", { $0.remove(ids) }) == true else { return }
    selection = []
  }

  private func setColor(_ token: String) {
    let ids = selection
    session?.perform("색 바꾸기") { $0.setColor(token, of: ids) }
  }

  /// New lines look like the last line styled (PLAN ch.21 #7).
  private var newLineStyle: CanvasLineStyle {
    CanvasLineStyle(
      dashed: lastDashed, arrow: lastArrow, width: lastWidth == CanvasLineStyle.defaultWidth ? nil : lastWidth,
      route: CanvasLineRoute(rawValue: lastRoute) ?? .straight)
  }

  private func connectSides(_ from: CanvasObjectID, _ fromSide: CanvasSide, _ to: CanvasObjectID, _ toSide: CanvasSide) {
    let style = newLineStyle
    var made: CanvasObjectID?
    session?.perform("선 잇기") { made = $0.connect(from, side: fromSide, to: to, side: toSide, style: style) }
    if let made { selection = [made] }
  }

  private func setLineStyle(_ change: (inout CanvasLineStyle) -> Void) {
    let ids = selection
    guard session?.perform("선 모양 바꾸기", { $0.setLineStyle(of: ids, change) }) == true,
      let style = saver.canvas.objects.first(where: { ids.contains($0.id) && $0.kind == .connector })?.lineStyle
    else { return }
    lastDashed = style.dashed
    lastArrow = style.arrow
    lastWidth = style.drawnWidth
    lastRoute = style.route.rawValue
  }

  /// 따라가기 (decision 91 ④): pick the top-left card of this plot linked to the episode and bring it into view.
  /// A plot without one stays as it is; it never switches plots.
  private func follow() {
    guard let followedEpisode, editing == nil, visibleSize.width > 0 else { return }
    let linked = Set(saver.canvas.cards(linkedTo: followedEpisode))
    guard let card = saver.canvas.objects.filter({ linked.contains($0.id) })
      .min(by: { ($0.frame.y, $0.frame.x) < ($1.frame.y, $1.frame.x) })
    else { return }
    selection = [card.id]
    let shown = viewport.visibleRect(width: visibleSize.width, height: visibleSize.height)
    let frame = card.frame
    let inView = frame.x >= shown.x && frame.y >= shown.y && frame.x + frame.width <= shown.x + shown.width
      && frame.y + frame.height <= shown.y + shown.height
    guard !inView else { return }
    let center = frame.center
    viewport.set(
      originX: visibleSize.width / 2 - center.x * viewport.scale, originY: visibleSize.height / 2 - center.y * viewport.scale)
  }

  private func toggleEpisode(_ episode: EpisodeID) {
    let ids = selection
    session?.perform("회차 잇기") { $0.toggleEpisode(episode, on: ids) }
  }

  private func resetShape() {
    let ids = selection
    session?.perform("모양 되돌리기") { $0.resetShape(of: ids) }
  }

  private var colorable: Bool {
    selection.contains { saver.canvas.object($0).map { CanvasFile.colorableKinds.contains($0.kind) } == true }
  }

  /// The one picked card or text box a connector starts from.
  private var connectSource: CanvasObjectID? {
    guard selection.count == 1, let id = selection.first, saver.canvas.object(id)?.kind != .connector else { return nil }
    return id
  }

  private var lineChoices: CanvasLineChoices? { CanvasLineChoices(saver.canvas, selection) }

  private var actions: CanvasActions? {
    guard session != nil else { return nil }
    let canEdit = editable && editing == nil
    let pickedTwo = selection.count == 2 && selection.allSatisfy { saver.canvas.object($0)?.kind != .connector }
    return CanvasActions(
      newCard: canEdit ? { add(.card, at: visibleCenter) } : nil,
      newTextBox: canEdit ? { add(.textBox, at: visibleCenter) } : nil,
      connect: canEdit && (pickedTwo || connectSource != nil)
        ? {
          if pickedTwo {
            let pair = saver.canvas.objects.map(\.id).filter(selection.contains)
            var made: CanvasObjectID?
            let style = newLineStyle
            session?.perform("선 잇기") { made = $0.connect(pair[0], to: pair[1], style: style) }
            if let made { selection = [made] }
          } else {
            connecting = true
          }
        } : nil,
      remove: canEdit && !selection.isEmpty ? { removeSelection() } : nil,
      setColor: canEdit && colorable ? { setColor($0) } : nil,
      currentColor: CanvasColors.shared(in: saver.canvas, selection),
      setLineStyle: canEdit && lineChoices != nil ? { setLineStyle($0) } : nil,
      lineChoices: lineChoices,
      resetShape: canEdit && lineChoices?.adjusted == true ? { resetShape() } : nil,
      zoomIn: editing == nil && viewport.scale < CanvasViewport.scaleRange.upperBound
        ? { zoom(to: viewport.steppedScale(up: true)) } : nil,
      zoomOut: editing == nil && viewport.scale > CanvasViewport.scaleRange.lowerBound
        ? { zoom(to: viewport.steppedScale(up: false)) } : nil,
      actualSize: editing == nil ? { zoom(to: 1) } : nil,
      fitAll: editing != nil ? nil : {
        viewport = CanvasViewport.fitting(
          saver.canvas.contentBounds, width: visibleSize.width, height: visibleSize.height, margin: CanvasBoard.margin)
      })
  }
}

/// Commands of the 캔버스 menu for the front design window's canvas. nil members dim their items.
struct CanvasActions {
  var newCard: (() -> Void)?
  var newTextBox: (() -> Void)?
  var connect: (() -> Void)?
  var remove: (() -> Void)?
  var setColor: ((String) -> Void)?
  var currentColor: String?
  var setLineStyle: (((inout CanvasLineStyle) -> Void) -> Void)?
  var lineChoices: CanvasLineChoices?
  var resetShape: (() -> Void)?
  var zoomIn: (() -> Void)?
  var zoomOut: (() -> Void)?
  var actualSize: (() -> Void)?
  var fitAll: (() -> Void)?
}

extension FocusedValues {
  @Entry var canvasActions: CanvasActions?
}

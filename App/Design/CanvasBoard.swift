import NovelCore
import SwiftUI

/// SwiftUI side of the canvas board: hands the model, selection, writing and viewport to `CanvasBoardView` and takes its
/// changes back. The board view draws and handles input itself, so panning and dragging don't rebuild SwiftUI views.
struct CanvasBoard: NSViewRepresentable {
  static let cardSize = CGSize(width: 180, height: 100)
  static let textBoxSize = CGSize(width: 220, height: 44)
  static let margin: CGFloat = 40

  let canvas: CanvasFile
  let editable: Bool
  let session: CanvasEditSession
  @Binding var selection: Set<CanvasObjectID>
  @Binding var editing: CanvasObjectID?
  @Binding var viewport: CanvasViewport
  @Binding var visibleSize: CGSize
  let onAdd: (CanvasObject.Kind, CGPoint) -> Void
  let onRemove: () -> Void
  let onColor: (String) -> Void
  let onLineStyle: ((inout CanvasLineStyle) -> Void) -> Void
  let onConnect: (CanvasObjectID, CanvasSide, CanvasObjectID, CanvasSide) -> Void
  let onResetShape: () -> Void
  let newLineStyle: CanvasLineStyle
  let episodeLinks: CanvasEpisodeLinks
  let onToggleEpisode: (EpisodeID) -> Void
  let onOpenEpisode: (EpisodeID) -> Void

  func makeNSView(context: Context) -> CanvasBoardView {
    CanvasBoardView(frame: .zero)
  }

  func updateNSView(_ view: CanvasBoardView, context: Context) {
    view.session = session
    view.callbacks = CanvasBoardView.Callbacks(
      setSelection: { selection = $0 },
      setEditing: { editing = $0 },
      setViewport: { viewport = $0 },
      setVisibleSize: { size in
        // Reported from layout, which can run inside a SwiftUI update.
        guard size != visibleSize else { return }
        DispatchQueue.main.async { visibleSize = size }
      },
      add: onAdd,
      remove: onRemove,
      setColor: onColor,
      setLineStyle: onLineStyle,
      connect: onConnect,
      resetShape: onResetShape,
      toggleEpisode: onToggleEpisode,
      openEpisode: onOpenEpisode)
    view.newLineStyle = newLineStyle
    view.episodeLinks = episodeLinks
    view.apply(canvas: canvas, editable: editable, selection: selection, editing: editing, viewport: viewport)
  }

  static func dismantleNSView(_ view: CanvasBoardView, coordinator: ()) {
    view.endWritingNow()
  }

  /// Where the paper starts when a canvas opens: 100%, its top-left object a margin away from the corner.
  static func startViewport(for canvas: CanvasFile) -> CanvasViewport {
    let frames = canvas.objects.filter { $0.kind != .connector }.map(\.frame)
    guard let minX = frames.map(\.x).min(), let minY = frames.map(\.y).min() else {
      return CanvasViewport(originX: margin, originY: margin)
    }
    return CanvasViewport(originX: margin - minX, originY: margin - minY)
  }
}

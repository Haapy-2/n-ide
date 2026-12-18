import AppKit
import NovelCore

/// The canvas board (PLAN ch.20 #4, undecided 42 → one Core Animation layer per object): panning and zooming move one
/// world layer, a drag touches the moved objects and their lines only, and only objects near the screen have layers.
/// Mouse: drag empty space or scroll to pan, pinch or ⌘-scroll to zoom, double-click empty space for a card, drag to move,
/// double-click a card to write. Keyboard (decision 64): ⇥/⇧⇥ pick, arrows move 8pt (⇧ 40pt), ↩ write, esc deselect, ⌫ delete.
final class CanvasBoardView: NSView {
  struct Callbacks {
    var setSelection: (Set<CanvasObjectID>) -> Void = { _ in }
    var setEditing: (CanvasObjectID?) -> Void = { _ in }
    var setViewport: (CanvasViewport) -> Void = { _ in }
    var setVisibleSize: (CGSize) -> Void = { _ in }
    var add: (CanvasObject.Kind, CGPoint) -> Void = { _, _ in }
    var remove: () -> Void = {}
    var setColor: (String) -> Void = { _ in }
    var setLineStyle: ((inout CanvasLineStyle) -> Void) -> Void = { _ in }
    var connect: (CanvasObjectID, CanvasSide, CanvasObjectID, CanvasSide) -> Void = { _, _, _, _ in }
    var resetShape: () -> Void = {}
    var toggleEpisode: (EpisodeID) -> Void = { _ in }
    var openEpisode: (EpisodeID) -> Void = { _ in }
  }

  var callbacks = Callbacks()
  var session: CanvasEditSession?
  /// Look of the line drawn from a side dot, so it shows as it will be made (21장 6번).
  var newLineStyle = CanvasLineStyle()
  /// The project's episodes, for showing and changing card links (decision 40).
  var episodeLinks = CanvasEpisodeLinks() {
    didSet {
      guard episodeLinks != oldValue else { return }
      for (id, layer) in objectLayers {
        if let object = index.object(id) { layer.linkLabels = episodeLinks.labels(of: object) }
      }
    }
  }

  private(set) var canvas = CanvasFile()
  private(set) var editable = false
  private(set) var selection: Set<CanvasObjectID> = []
  private(set) var editing: CanvasObjectID?
  private(set) var viewport = CanvasViewport()

  private let paper = CAShapeLayer()
  private let world = CALayer()
  private let lines = CALayer()
  private let objects = CALayer()
  private var objectLayers: [CanvasObjectID: CanvasObjectLayer] = [:]
  private var lineLayers: [CanvasObjectID: CanvasLineLayer] = [:]
  private var index = ObjectIndex(CanvasFile())
  private var order: [CanvasObjectID: Int] = [:]
  /// Canvas-space box of every line, worked out once per canvas change so panning only compares rects.
  private var lineBounds: [CanvasObjectID: CanvasRect] = [:]
  private var linePaths: [CanvasObjectID: CanvasLinePath] = [:]
  private var linesByEnd: [CanvasObjectID: [CanvasObjectID]] = [:]
  /// Layers are made inside `near` and dropped outside `keep`, so a small pan back and forth doesn't churn them.
  private var near = CanvasRect(x: 0, y: 0, width: 0, height: 0)
  private var keep = CanvasRect(x: 0, y: 0, width: 0, height: 0)
  private var culledSize = CGSize.zero
  private var textView: CardTextView?
  private var drag: Drag?
  private var sharpenTask: Task<Void, Never>?
  private var paperSpacing: CGFloat = 0
  private let connectLayer = CanvasConnectLayer()
  /// The card or text box whose side dots show.
  private var hovered: CanvasObjectID?
  private var connecting: Connecting?
  /// A link pressed on mouse down, opened on mouse up: another window brought forward while the press is still being
  /// handled stays behind this one.
  private var pressedLink: EpisodeID?

  /// A line being drawn from a side dot: click, move, click (or press, drag, release).
  private struct Connecting {
    let from: CanvasObjectID
    let side: CanvasSide
    var pointer: CanvasPoint
    var target: (id: CanvasObjectID, side: CanvasSide)?
    let pressedAt: CGPoint
    var dragged = false
  }

  private enum Drag {
    case pan(start: CGPoint, origin: CanvasViewport)
    case objects(last: CGPoint, ids: Set<CanvasObjectID>, started: Bool)
    case pending(at: CGPoint, id: CanvasObjectID?)
    /// Dragging a selected line's handle (21장 7번).
    case bending(id: CanvasObjectID, started: Bool)
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layerContentsRedrawPolicy = .never
    focusRingType = .none
    paper.anchorPoint = .zero
    world.anchorPoint = .zero
    lines.anchorPoint = .zero
    objects.anchorPoint = .zero
    world.addSublayer(lines)
    world.addSublayer(objects)
    world.addSublayer(connectLayer)
    layer?.addSublayer(paper)
    layer?.addSublayer(world)
    layer?.masksToBounds = true
    applyColors()
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel("캔버스")
    NotificationCenter.default.addObserver(
      self, selector: #selector(canvasWillLeave), name: CanvasAutosaver.willLeave, object: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }

  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard window != nil else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self, self.editing == nil else { return }
      self.window?.makeFirstResponder(self)
    }
    sharpen()
  }

  override func layout() {
    super.layout()
    callbacks.setVisibleSize(bounds.size)
    redrawPaper()
    cull()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColors()
  }

  // MARK: - State from SwiftUI

  func apply(
    canvas: CanvasFile, editable: Bool, selection: Set<CanvasObjectID>, editing: CanvasObjectID?, viewport: CanvasViewport
  ) {
    self.editable = editable
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    var needsCull = false
    if canvas != self.canvas {
      let old = self.canvas
      self.canvas = canvas
      if let changed = Self.changedInPlace(from: old, to: canvas) {
        refresh(changed)
      } else {
        reindex()
        for (id, layer) in objectLayers {
          if let object = index.object(id) {
            if layer.update(object) { effectiveAppearance.performAsCurrentDrawingAppearance { layer.applyColors() } }
            layer.linkLabels = episodeLinks.labels(of: object)
          } else {
            drop(object: id)
          }
        }
        for id in lineLayers.keys where linePaths[id] == nil { drop(line: id) }
        for id in lineLayers.keys { redraw(line: id) }
        reorder()
        needsCull = true
      }
      invalidateAccessibility()
    }
    if viewport != self.viewport {
      let zoomed = viewport.scale != self.viewport.scale
      self.viewport = viewport
      placeWorld()
      if zoomed { zoomChanged() }
      needsCull = true
    }
    if selection != self.selection {
      self.selection = selection
      refreshSelection()
    }
    if needsCull || bounds.size != culledSize { cull() }
    CATransaction.commit()
    if editing != self.editing { setWriting(editing) }
    // Dots follow a moved card and go with a removed one; writing or a read-only canvas hides them.
    if let connecting, index.object(connecting.from) == nil || !editable { self.connecting = nil }
    if let hovered, index.object(hovered) == nil || !editable || editing != nil { self.hovered = nil }
    refreshConnectLayer()
  }

  private func reindex() {
    index = ObjectIndex(canvas)
    order = Dictionary(canvas.objects.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    lineBounds = [:]
    linePaths = [:]
    linesByEnd = [:]
    for object in canvas.objects where object.kind == .connector {
      for end in [object.start, object.end] {
        if case .object(let id) = end { linesByEnd[id, default: []].append(object.id) }
      }
      measure(line: object)
    }
  }

  private func measure(line: CanvasObject) {
    guard let path = canvas.path(of: line, lookup: index.object) else {
      linePaths[line.id] = nil
      lineBounds[line.id] = nil
      return
    }
    linePaths[line.id] = path
    lineBounds[line.id] = path.bounds.insetBy(8)
  }

  /// Positions of the objects that differ, when the list is otherwise the same objects in the same order (a drag, a
  /// nudge, a text edit). nil means anything else, and everything is worked out again.
  private static func changedInPlace(from old: CanvasFile, to new: CanvasFile) -> [Int]? {
    guard old.objects.count == new.objects.count else { return nil }
    var changed: [Int] = []
    for position in new.objects.indices where old.objects[position] != new.objects[position] {
      guard old.objects[position].id == new.objects[position].id,
        old.objects[position].kind == new.objects[position].kind,
        old.objects[position].start == new.objects[position].start, old.objects[position].end == new.objects[position].end
      else { return nil }
      changed.append(position)
    }
    return changed
  }

  /// Only the changed objects and the lines attached to them (one level of lines on lines is enough to follow a drag).
  private func refresh(_ positions: [Int]) {
    var touched: Set<CanvasObjectID> = []
    for position in positions {
      let object = canvas.objects[position]
      index.replace(object)
      touched.insert(object.id)
      for line in linesByEnd[object.id] ?? [] {
        touched.insert(line)
        touched.formUnion(linesByEnd[line] ?? [])
      }
    }
    for id in touched {
      guard let object = index.object(id) else { continue }
      if object.kind == .connector {
        measure(line: object)
        if linePaths[id] == nil { drop(line: id) } else { redraw(line: id) }
        cull(line: object)
      } else {
        if let layer = objectLayers[id] {
          if layer.update(object) { effectiveAppearance.performAsCurrentDrawingAppearance { layer.applyColors() } }
          layer.linkLabels = episodeLinks.labels(of: object)
        }
        cull(object: object)
      }
    }
  }

  private func redraw(line id: CanvasObjectID) {
    guard let layer = lineLayers[id], let path = linePaths[id], let line = index.object(id) else { return }
    layer.shape(path, line.lineStyle)
  }

  // MARK: - Layers

  /// Give layers to what is within one screen of the visible area and take them from what has gone further.
  private func cull() {
    guard bounds.width > 0 else { return }
    culledSize = bounds.size
    let visible = viewport.visibleRect(width: bounds.width, height: bounds.height)
    let reach = max(visible.width, visible.height)
    near = visible.insetBy(reach / 2)
    keep = visible.insetBy(reach * 1.5)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for object in canvas.objects {
      if object.kind == .connector { cull(line: object) } else { cull(object: object) }
    }
    CATransaction.commit()
  }

  private func cull(line: CanvasObject) {
    guard let box = lineBounds[line.id] else { return }
    if lineLayers[line.id] == nil {
      if box.intersects(near) { makeLine(line.id) }
    } else if !box.intersects(keep) {
      drop(line: line.id)
    }
  }

  private func cull(object: CanvasObject) {
    if objectLayers[object.id] == nil {
      if object.frame.insetBy(max(object.frame.width, object.frame.height)).intersects(near) { makeObject(object) }
    } else if editing != object.id, !object.frame.insetBy(max(object.frame.width, object.frame.height)).intersects(keep) {
      drop(object: object.id)
    }
  }

  /// The linked episode under a canvas point on a card's link row.
  private func linkedEpisode(at spot: CanvasPoint, on object: CanvasObject) -> EpisodeID? {
    let links = episodeLinks.links(of: object)
    guard !links.isEmpty else { return nil }
    let center = object.frame.center
    let radians = -object.rotation * .pi / 180
    let dx = spot.x - center.x
    let dy = spot.y - center.y
    let local = CGPoint(
      x: dx * cos(radians) - dy * sin(radians) + object.frame.width / 2,
      y: dx * sin(radians) + dy * cos(radians) + object.frame.height / 2)
    let bounds = CGRect(x: 0, y: 0, width: object.frame.width, height: object.frame.height)
    let rects = CanvasObjectLayer.linkLayout(links.map(\.label), in: bounds).rects
    return rects.firstIndex { $0.insetBy(dx: -2, dy: -2).contains(local) }.map { links[$0].id }
  }

  private func makeObject(_ object: CanvasObject) {
    let layer = CanvasObjectLayer(object)
    layer.linkLabels = episodeLinks.labels(of: object)
    layer.contentsScale = sharpScale
    layer.zPosition = CGFloat(order[object.id] ?? 0)
    layer.isSelected = selection.contains(object.id)
    layer.isWriting = editing == object.id
    layer.detailed = showsDetail
    effectiveAppearance.performAsCurrentDrawingAppearance { layer.applyColors() }
    objectLayers[object.id] = layer
    objects.addSublayer(layer)
  }

  private func makeLine(_ id: CanvasObjectID) {
    guard let path = linePaths[id], let line = index.object(id) else { return }
    let layer = CanvasLineLayer()
    layer.zPosition = CGFloat(order[id] ?? 0)
    layer.isSelected = selection.contains(id)
    layer.shape(path, line.lineStyle)
    lineLayers[id] = layer
    effectiveAppearance.performAsCurrentDrawingAppearance { layer.applyColors() }
    lines.addSublayer(layer)
  }

  private func drop(object id: CanvasObjectID) {
    objectLayers.removeValue(forKey: id)?.removeFromSuperlayer()
  }

  private func drop(line id: CanvasObjectID) {
    lineLayers.removeValue(forKey: id)?.removeFromSuperlayer()
  }

  private func reorder() {
    for (id, layer) in objectLayers { layer.zPosition = CGFloat(order[id] ?? 0) }
    for (id, layer) in lineLayers { layer.zPosition = CGFloat(order[id] ?? 0) }
  }

  private func refreshSelection() {
    for (id, layer) in objectLayers { layer.isSelected = selection.contains(id) }
    effectiveAppearance.performAsCurrentDrawingAppearance {
      for (id, layer) in lineLayers {
        layer.isSelected = selection.contains(id)
        layer.applyColors()
      }
    }
    invalidateAccessibility()
  }

  private func applyColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = NSColor.paper.cgColor
      paper.fillColor = NSColor.ruleToken.cgColor
      for layer in objectLayers.values { layer.applyColors() }
      for layer in lineLayers.values { layer.applyColors() }
    }
  }

  // MARK: - Viewport

  private func placeWorld() {
    world.position = CGPoint(x: viewport.originX, y: viewport.originY)
    world.setAffineTransform(CGAffineTransform(scaleX: viewport.scale, y: viewport.scale))
    redrawPaper()
    placeTextView()
  }

  /// Dots every 24pt of canvas, doubling the gap when zoomed out so they never crowd into a gray wash.
  private func redrawPaper() {
    var spacing = 24 * viewport.scale
    while spacing < 12 { spacing *= 2 }
    if spacing != paperSpacing || paper.bounds.width < bounds.width + spacing * 2
      || paper.bounds.height < bounds.height + spacing * 2
    {
      paperSpacing = spacing
      let dots = CGMutablePath()
      let width = bounds.width + spacing * 3
      let height = bounds.height + spacing * 3
      var y: CGFloat = 0
      while y < height {
        var x: CGFloat = 0
        while x < width {
          dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
          x += spacing
        }
        y += spacing
      }
      paper.bounds = CGRect(x: 0, y: 0, width: width, height: height)
      paper.path = dots
    }
    paper.position = CGPoint(
      x: viewport.originX.truncatingRemainder(dividingBy: spacing) - spacing,
      y: viewport.originY.truncatingRemainder(dividingBy: spacing) - spacing)
  }

  private var sharpScale: CGFloat {
    (window?.backingScaleFactor ?? 2) * max(viewport.scale, 1)
  }

  /// Below this zoom cards show only their color: the text would be too small to read and costs the most to draw.
  static let detailScale = 0.4
  private var showsDetail = true

  private func zoomChanged() {
    refreshConnectLayer()
    let detailed = viewport.scale >= Self.detailScale
    if detailed != showsDetail {
      showsDetail = detailed
      for layer in objectLayers.values { layer.detailed = detailed }
      if detailed { queueRedraw(Array(objectLayers.keys)) }
    }
    scheduleSharpen()
  }

  /// Text is redrawn for the new zoom once zooming pauses, not on every step of a pinch.
  private func scheduleSharpen() {
    sharpenTask?.cancel()
    sharpenTask = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(150))
      guard !Task.isCancelled else { return }
      self?.sharpen()
    }
  }

  private func sharpen() {
    let scale = sharpScale
    let stale = objectLayers.filter { $0.value.contentsScale != scale }
    for layer in stale.values { layer.contentsScale = scale }
    queueRedraw(Array(stale.keys))
  }

  /// Layers whose text must be drawn again, done a few per frame (on-screen ones first) so crossing a zoom step never
  /// stalls on hundreds of cards at once. Until then a card shows its color without text, or its old blurry text.
  private var redrawQueue: [CanvasObjectID] = []
  private var redrawScheduled = false

  private func queueRedraw(_ ids: [CanvasObjectID]) {
    guard !ids.isEmpty else { return }
    let visible = viewport.visibleRect(width: bounds.width, height: bounds.height)
    let onScreen = ids.filter { index.object($0).map { $0.frame.intersects(visible) } ?? false }
    let offScreen = ids.filter { index.object($0).map { !$0.frame.intersects(visible) } ?? false }
    redrawQueue = onScreen + offScreen + redrawQueue.filter { !Set(ids).contains($0) }
    scheduleRedraw()
  }

  private func scheduleRedraw() {
    guard !redrawScheduled, !redrawQueue.isEmpty else { return }
    redrawScheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.redrawScheduled = false
      let batch = self.redrawQueue.prefix(16)
      self.redrawQueue.removeFirst(batch.count)
      for id in batch { self.objectLayers[id]?.setNeedsDisplay() }
      self.scheduleRedraw()
    }
  }

  private func setViewport(_ next: CanvasViewport) {
    guard next != viewport else { return }
    let zoomed = next.scale != viewport.scale
    viewport = next
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    placeWorld()
    cull()
    CATransaction.commit()
    if zoomed { zoomChanged() }
    callbacks.setViewport(next)
  }

  /// Not while writing: the text view's font follows the zoom, and changing it rewrites a Hangul syllable being composed.
  func zoom(to scale: Double, around anchor: CGPoint? = nil) {
    guard editing == nil else { return }
    let point = anchor ?? CGPoint(x: bounds.midX, y: bounds.midY)
    var next = viewport
    next.zoom(to: scale, around: CanvasPoint(x: point.x, y: point.y))
    setViewport(next)
  }

  override func scrollWheel(with event: NSEvent) {
    if event.modifierFlags.contains(.command) {
      let point = convert(event.locationInWindow, from: nil)
      zoom(to: viewport.scale * exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.01 : 0.1)), around: point)
      return
    }
    let step: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
    var next = viewport
    next.pan(dx: event.scrollingDeltaX * step, dy: event.scrollingDeltaY * step)
    setViewport(next)
  }

  override func magnify(with event: NSEvent) {
    zoom(to: viewport.scale * (1 + event.magnification), around: convert(event.locationInWindow, from: nil))
  }

  // MARK: - Mouse

  private func canvasPoint(_ event: NSEvent) -> (view: CGPoint, canvas: CanvasPoint) {
    let point = convert(event.locationInWindow, from: nil)
    return (point, viewport.canvasPoint(CanvasPoint(x: point.x, y: point.y)))
  }

  override func mouseDown(with event: NSEvent) {
    // Taking focus ends writing: the text field hands its text over as it resigns.
    window?.makeFirstResponder(self)
    let (point, spot) = canvasPoint(event)
    if var connecting {
      drag = nil
      // The click itself decides where the line lands, even when no move came before it.
      connecting.target = canvas.attachTarget(
        near: spot, excluding: connecting.from, snap: CanvasFile.snapDistance / viewport.scale)
      if let target = connecting.target {
        finishConnecting(connecting, to: target)
      } else {
        cancelConnecting()
      }
      return
    }
    if event.clickCount == 1, let id = handle(at: point) {
      drag = .bending(id: id, started: false)
      return
    }
    // A click can come without a move first (after scrolling or a key), so hover is settled here too.
    updateHover(spot)
    if event.clickCount == 1, let (id, side) = dot(at: point) {
      drag = nil
      startConnecting(from: id, side: side, at: spot, pressedAt: point)
      return
    }
    let hit = canvas.hit(spot, tolerance: 5 / viewport.scale)
    if event.clickCount == 1, !event.modifierFlags.contains(.shift), let hit, let object = index.object(hit),
      let episode = linkedEpisode(at: spot, on: object)
    {
      drag = nil
      pressedLink = episode
      return
    }
    if event.clickCount == 2 {
      drag = nil
      if let hit {
        callbacks.setSelection([hit])
        beginWriting(hit)
      } else if editable {
        callbacks.add(.card, CGPoint(x: spot.x, y: spot.y))
      }
      return
    }
    if let hit {
      if event.modifierFlags.contains(.shift) {
        var next = selection
        next.formSymmetricDifference([hit])
        callbacks.setSelection(next)
        drag = nil
        return
      }
      if !selection.contains(hit) { callbacks.setSelection([hit]) }
      drag = .pending(at: point, id: hit)
    } else {
      if !event.modifierFlags.contains(.shift) { callbacks.setSelection([]) }
      drag = .pending(at: point, id: nil)
    }
  }

  /// Right-click: the object under the pointer joins or becomes the selection, then color and delete for it; on empty
  /// paper, new card and text box there. Every item is also in the 캔버스 menu (decision 64).
  override func menu(for event: NSEvent) -> NSMenu? {
    guard editable, editing == nil else { return nil }
    window?.makeFirstResponder(self)
    let (_, spot) = canvasPoint(event)
    let menu = NSMenu()
    guard let hit = canvas.hit(spot, tolerance: 5 / viewport.scale) else {
      let point = CGPoint(x: spot.x, y: spot.y)
      menu.addItem(menuItem("새 카드") { [weak self] in self?.callbacks.add(.card, point) })
      menu.addItem(menuItem("새 글 상자") { [weak self] in self?.callbacks.add(.textBox, point) })
      return menu
    }
    if !selection.contains(hit) { callbacks.setSelection([hit]) }
    let picked = selection.contains(hit) ? selection : [hit]
    if picked.contains(where: { canvas.object($0).map { CanvasFile.colorableKinds.contains($0.kind) } == true }) {
      let colors = NSMenu()
      let current = CanvasColors.shared(in: canvas, picked)
      for token in CanvasPalette.tokens {
        let item = menuItem(CanvasColors.name(token)) { [weak self] in self?.callbacks.setColor(token) }
        item.state = token == current ? .on : .off
        colors.addItem(item)
      }
      let colorItem = NSMenuItem(title: "색", action: nil, keyEquivalent: "")
      colorItem.submenu = colors
      menu.addItem(colorItem)
      menu.addItem(.separator())
    }
    if !episodeLinks.choices.isEmpty,
      picked.contains(where: { canvas.object($0).map { CanvasFile.linkableKinds.contains($0.kind) } == true })
    {
      let linked = canvas.sharedEpisodes(of: picked)
      let episodes = NSMenu()
      for choice in episodeLinks.choices {
        let item = menuItem(choice.name) { [weak self] in self?.callbacks.toggleEpisode(choice.id) }
        item.state = linked.contains(choice.id) ? .on : .off
        episodes.addItem(item)
      }
      let episodeItem = NSMenuItem(title: "회차 잇기", action: nil, keyEquivalent: "")
      episodeItem.submenu = episodes
      menu.addItem(episodeItem)
      menu.addItem(.separator())
    }
    if let choices = CanvasLineChoices(canvas, picked) {
      for (route, name) in CanvasLineChoices.routes {
        let item = menuItem(name) { [weak self] in self?.callbacks.setLineStyle { $0.route = route } }
        item.state = choices.route == route ? .on : .off
        menu.addItem(item)
      }
      if choices.adjusted {
        menu.addItem(menuItem("모양 되돌리기") { [weak self] in self?.callbacks.resetShape() })
      }
      menu.addItem(.separator())
      let dashed = menuItem("점선") { [weak self] in self?.callbacks.setLineStyle { $0.dashed = !choices.dashed } }
      dashed.state = choices.dashed ? .on : .off
      menu.addItem(dashed)
      let arrow = menuItem("화살표") { [weak self] in self?.callbacks.setLineStyle { $0.arrow = !choices.arrow } }
      arrow.state = choices.arrow ? .on : .off
      menu.addItem(arrow)
      let widths = NSMenu()
      for width in CanvasLineStyle.widths {
        let item = menuItem(CanvasLineChoices.widthName(width)) { [weak self] in
          self?.callbacks.setLineStyle { $0.width = width }
        }
        item.state = choices.width == width ? .on : .off
        widths.addItem(item)
      }
      let widthItem = NSMenuItem(title: "굵기", action: nil, keyEquivalent: "")
      widthItem.submenu = widths
      menu.addItem(widthItem)
      menu.addItem(.separator())
    }
    menu.addItem(menuItem("지우기") { [weak self] in self?.callbacks.remove() })
    return menu
  }

  private final class MenuAction {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
  }

  private func menuItem(_ title: String, run: @escaping () -> Void) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(runMenuItem), keyEquivalent: "")
    item.target = self
    item.representedObject = MenuAction(run)
    return item
  }

  @objc private func runMenuItem(_ sender: NSMenuItem) { (sender.representedObject as? MenuAction)?.run() }

  override func mouseDragged(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    if var connecting {
      if hypot(point.x - connecting.pressedAt.x, point.y - connecting.pressedAt.y) >= 3 { connecting.dragged = true }
      self.connecting = connecting
      followPointer(event)
      return
    }
    switch drag {
    case .pending(let start, let id):
      guard hypot(point.x - start.x, point.y - start.y) >= 3 else { return }
      if let id {
        guard editable, canvas.object(id)?.kind != .connector else {
          drag = nil
          return
        }
        let picked = selection.contains(id) ? selection : [id]
        drag = .objects(last: start, ids: canvas.withGroups(picked), started: false)
      } else {
        drag = .pan(start: start, origin: viewport)
      }
      mouseDragged(with: event)
    case .pan(let start, let origin):
      var next = origin
      next.pan(dx: point.x - start.x, dy: point.y - start.y)
      setViewport(next)
    case .bending(let id, let started):
      if !started { session?.beginGesture() }
      let spot = viewport.canvasPoint(CanvasPoint(x: point.x, y: point.y))
      session?.updateGesture { $0.bend(id, through: spot) }
      drag = .bending(id: id, started: true)
    case .objects(let last, let ids, let started):
      if !started { session?.beginGesture() }
      let dx = (point.x - last.x) / viewport.scale
      let dy = (point.y - last.y) / viewport.scale
      session?.updateGesture { $0.move(ids, dx: dx, dy: dy) }
      drag = .objects(last: point, ids: ids, started: true)
    case nil:
      break
    }
  }

  override func mouseUp(with event: NSEvent) {
    if let link = pressedLink {
      pressedLink = nil
      callbacks.openEpisode(link)
      return
    }
    if case .objects(_, _, true) = drag { session?.endGesture("옮기기") }
    if case .bending(_, true) = drag { session?.endGesture("선 모양 조절") }
    drag = nil
    // Press, drag, release also connects; a plain click leaves the line following the pointer until the next click.
    if let connecting, connecting.dragged {
      if let target = connecting.target { finishConnecting(connecting, to: target) } else { cancelConnecting() }
    }
  }

  override func mouseMoved(with event: NSEvent) {
    if connecting != nil {
      followPointer(event)
    } else {
      updateHover(canvasPoint(event).canvas)
    }
  }

  override func mouseExited(with event: NSEvent) {
    guard connecting == nil else { return }
    hovered = nil
    refreshConnectLayer()
  }

  // MARK: - Connecting from side dots

  /// Hover shows the four side dots of the card or text box under the pointer, or near enough to reach its dots.
  private func updateHover(_ spot: CanvasPoint) {
    var next: CanvasObjectID?
    if editable, editing == nil, drag == nil {
      let reach = CanvasConnectLayer.dotSize / viewport.scale
      next = canvas.objects.last {
        $0.kind != .connector && $0.frame.insetBy(reach).containsRotated(spot, degrees: $0.rotation)
      }?.id
    }
    guard next != hovered else { return }
    hovered = next
    refreshConnectLayer()
  }

  /// The hovered object's side dot under a view point, a little larger than drawn so it is easy to hit.
  private func dot(at point: CGPoint) -> (CanvasObjectID, CanvasSide)? {
    guard editable, editing == nil, let hovered, let object = index.object(hovered) else { return nil }
    let reach = CanvasConnectLayer.dotSize
    for side in CanvasSide.allCases {
      let spot = viewport.viewPoint(object.sidePoint(side))
        if hypot(spot.x - point.x, spot.y - point.y) <= reach { return (hovered, side) }
    }
    return nil
  }

  /// The selected line's handle under a view point.
  private func handle(at point: CGPoint) -> CanvasObjectID? {
    guard editable, editing == nil, let id = shownHandlesLine, let line = index.object(id) else { return nil }
    for spot in canvas.handles(of: line, lookup: index.object) {
      let place = viewport.viewPoint(spot)
      if hypot(place.x - point.x, place.y - point.y) <= CanvasConnectLayer.dotSize { return id }
    }
    return nil
  }

  /// The one selected line, when it has handles to show.
  private var shownHandlesLine: CanvasObjectID? {
    guard editable, selection.count == 1, let id = selection.first, let line = index.object(id),
      line.kind == .connector, line.lineStyle.route != .straight
    else { return nil }
    return id
  }

  private func startConnecting(from id: CanvasObjectID, side: CanvasSide, at spot: CanvasPoint, pressedAt: CGPoint) {
    connecting = Connecting(from: id, side: side, pointer: spot, target: nil, pressedAt: pressedAt)
    refreshConnectLayer(grow: true)
  }

  private func followPointer(_ event: NSEvent) {
    guard var connecting else { return }
    let spot = canvasPoint(event).canvas
    connecting.pointer = spot
    connecting.target = canvas.attachTarget(
      near: spot, excluding: connecting.from, snap: CanvasFile.snapDistance / viewport.scale)
    self.connecting = connecting
    refreshConnectLayer()
  }

  private func finishConnecting(_ connecting: Connecting, to target: (id: CanvasObjectID, side: CanvasSide)) {
    cancelConnecting()
    callbacks.connect(connecting.from, connecting.side, target.id, target.side)
  }

  /// The pointer has usually left the start card by now; its dots come back with the next move.
  private func cancelConnecting() {
    connecting = nil
    hovered = nil
    refreshConnectLayer()
  }

  /// While connecting only the start dot and the dot it would attach to show (21장 6번); otherwise the hovered dots.
  private func refreshConnectLayer(grow: Bool = false) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    effectiveAppearance.performAsCurrentDrawingAppearance {
      if let connecting, let from = index.object(connecting.from) {
        let start = from.sidePoint(connecting.side)
        var points = [start]
        var end = connecting.pointer
        var into = CanvasFile.axis(from: end, toward: start)
        if let target = connecting.target, let object = index.object(target.id) {
          end = object.sidePoint(target.side)
          into = object.outward(target.side)
          points.append(end)
        }
        let line = CanvasFile.path(
          from: start, outward: from.outward(connecting.side), to: end, outward: into, route: newLineStyle.route,
          bend: nil)
        connectLayer.showRubber(line, style: newLineStyle, grow: grow)
        connectLayer.showDots(points, snapped: points.count > 1 ? [1] : [], scale: viewport.scale)
        connectLayer.showHandles([], scale: viewport.scale)
      } else {
        connectLayer.showHandles(
          shownHandlesLine.flatMap { index.object($0) }.map { canvas.handles(of: $0, lookup: index.object) } ?? [],
          scale: viewport.scale)
        connectLayer.hideRubber()
        let object = hovered.flatMap { index.object($0) }
        connectLayer.showDots(
          object.map { object in CanvasSide.allCases.map { object.sidePoint($0) } } ?? [], scale: viewport.scale)
      }
    }
  }

  // MARK: - Keyboard

  override func keyDown(with event: NSEvent) {
    guard editing == nil else { return super.keyDown(with: event) }
    let shift = event.modifierFlags.contains(.shift)
    let command = event.modifierFlags.contains(.command)
    switch event.keyCode {
    case 48 where !command:  // tab
      pick(step: shift ? -1 : 1)
    case 123...126 where !command:  // arrows
      if !nudge(event.keyCode, by: shift ? 40 : 8) { super.keyDown(with: event) }
    case 36, 76:  // return, enter
      if selection.count != 1 || !beginWriting(selection.first!) { super.keyDown(with: event) }
    case 53 where connecting != nil:  // esc
      cancelConnecting()
    case 53:  // esc
      if selection.isEmpty { super.keyDown(with: event) } else { callbacks.setSelection([]) }
    case 51 where !command, 117 where !command:  // delete, forward delete
      if editable, !selection.isEmpty { callbacks.remove() } else { super.keyDown(with: event) }
    default:
      super.keyDown(with: event)
    }
  }

  /// Back-to-front order, connectors included so they can be picked and deleted without a mouse.
  private func pick(step: Int) {
    let ids = canvas.objects.map(\.id)
    guard !ids.isEmpty else { return }
    let current = selection.count == 1 ? selection.first.flatMap { order[$0] } : nil
    let next = current.map { ($0 + step + ids.count) % ids.count } ?? (step > 0 ? 0 : ids.count - 1)
    callbacks.setSelection([ids[next]])
    if let object = index.object(ids[next]), object.kind != .connector { reveal(object.frame) }
  }

  private func nudge(_ keyCode: UInt16, by step: Double) -> Bool {
    guard editable, !selection.isEmpty else { return false }
    let (dx, dy): (Double, Double) =
      switch keyCode {
      case 126: (0, -step)
      case 125: (0, step)
      case 123: (-step, 0)
      default: (step, 0)
      }
    let ids = canvas.withGroups(selection)
    session?.perform("옮기기") { $0.move(ids, dx: dx, dy: dy) }
    return true
  }

  /// Scroll the paper so a picked object is in view.
  private func reveal(_ frame: CanvasRect) {
    let margin = CanvasBoard.margin
    let topLeft = viewport.viewPoint(CanvasPoint(x: frame.x, y: frame.y))
    let width = frame.width * viewport.scale
    let height = frame.height * viewport.scale
    var dx = 0.0
    var dy = 0.0
    if topLeft.x < margin { dx = margin - topLeft.x }
    if topLeft.x + width > bounds.width - margin { dx = bounds.width - margin - topLeft.x - width }
    if topLeft.y < margin { dy = margin - topLeft.y }
    if topLeft.y + height > bounds.height - margin { dy = bounds.height - margin - topLeft.y - height }
    guard dx != 0 || dy != 0 else { return }
    var next = viewport
    next.pan(dx: dx, dy: dy)
    setViewport(next)
  }

  // MARK: - Writing

  @discardableResult
  private func beginWriting(_ id: CanvasObjectID) -> Bool {
    guard editable, let object = index.object(id), object.kind == .card || object.kind == .textBox else { return false }
    callbacks.setEditing(id)
    return true
  }

  private func setWriting(_ id: CanvasObjectID?) {
    if let old = editing, let textView {
      self.textView = nil
      textView.finish(deferred: true)
      textView.removeFromSuperview()
      objectLayers[old]?.isWriting = false
    }
    editing = id
    guard let id, let object = index.object(id) else {
      if window?.firstResponder == nil || window?.firstResponder === window { window?.makeFirstResponder(self) }
      return
    }
    if objectLayers[id] == nil { makeObject(object) }
    objectLayers[id]?.isWriting = true
    let view = CardTextView.make(text: object.text, fontSize: object.kind == .card ? 12 : 15) { [weak self] text in
      self?.finishWriting(id, text: text)
    }
    textView = view
    addSubview(view)
    placeTextView()
    window?.makeFirstResponder(view)
    view.selectAll(nil)
  }

  private func placeTextView() {
    guard let textView, let id = editing, let object = index.object(id) else { return }
    let padding = object.kind == .card ? CanvasObjectLayer.cardPadding : NSEdgeInsets()
    let topLeft = viewport.viewPoint(CanvasPoint(x: object.frame.x + padding.left, y: object.frame.y + padding.top))
    let scale = viewport.scale
    textView.frame = CGRect(
      x: topLeft.x, y: topLeft.y, width: (object.frame.width - padding.left - padding.right) * scale,
      height: (object.frame.height - padding.top - padding.bottom) * scale)
    let size = CGFloat((object.kind == .card ? 12 : 15) * scale)
    if textView.font?.pointSize != size { textView.font = .systemFont(ofSize: size) }
  }

  @objc private func canvasWillLeave() { endWritingNow() }

  /// Writes the text into the canvas right away, while it is still the one being written in.
  func endWritingNow() { textView?.finish() }

  private func finishWriting(_ id: CanvasObjectID, text: String) {
    if editing == id { callbacks.setEditing(nil) }
    let height = index.object(id).flatMap {
      CanvasObjectLayer.fittedHeight(for: $0, text: text, linkLabels: episodeLinks.labels(of: $0))
    }
    session?.perform("글 쓰기") { canvas in
      canvas.setText(text, of: id)
      if let height, var frame = canvas.object(id)?.frame, frame.height != height {
        frame.height = height
        canvas.resize(id, to: frame)
      }
    }
  }

  // MARK: - Accessibility

  private var accessibilityCache: [NSAccessibilityElement]?

  private func invalidateAccessibility() { accessibilityCache = nil }

  override func accessibilityChildren() -> [Any]? {
    if let accessibilityCache { return accessibilityCache + (textView.map { [$0] } ?? []) }
    let elements = canvas.objects.filter { $0.kind != .connector }.map { object in
      CanvasObjectElement(object: object, board: self)
    }
    accessibilityCache = elements
    return elements + (textView.map { [$0] } ?? [])
  }

  fileprivate func screenFrame(of object: CanvasObject) -> NSRect {
    let topLeft = viewport.viewPoint(CanvasPoint(x: object.frame.x, y: object.frame.y))
    let rect = CGRect(
      x: topLeft.x, y: topLeft.y, width: object.frame.width * viewport.scale, height: object.frame.height * viewport.scale)
    guard let window else { return .zero }
    return window.convertToScreen(convert(rect, to: nil))
  }

  fileprivate func isSelected(_ id: CanvasObjectID) -> Bool { selection.contains(id) }

  fileprivate func writeFromAccessibility(_ id: CanvasObjectID) {
    callbacks.setSelection([id])
    beginWriting(id)
  }
}

/// One card or text box for VoiceOver: "카드 · 첫 줄", with a 글 쓰기 action (decision 64).
/// AppKit calls these from the main thread; the class is nonisolated only because its superclass is.
nonisolated private final class CanvasObjectElement: NSAccessibilityElement {
  let object: CanvasObject
  weak var board: CanvasBoardView?

  init(object: CanvasObject, board: CanvasBoardView) {
    self.object = object
    self.board = board
    super.init()
    setAccessibilityRole(.group)
    setAccessibilityParent(board)
    setAccessibilityLabel(CanvasObjectLayer.accessibilityName(object))
    let id = object.id
    setAccessibilityCustomActions([
      NSAccessibilityCustomAction(name: "글 쓰기") { [weak board] in
        MainActor.assumeIsolated {
          guard let board else { return false }
          board.writeFromAccessibility(id)
          return true
        }
      }
    ])
  }

  override func accessibilityFrame() -> NSRect {
    let board = board
    let object = object
    return MainActor.assumeIsolated { board?.screenFrame(of: object) ?? .zero }
  }

  override func isAccessibilitySelected() -> Bool {
    let board = board
    let id = object.id
    return MainActor.assumeIsolated { board?.isSelected(id) ?? false }
  }
}

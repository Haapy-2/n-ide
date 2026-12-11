import Foundation

/// Editing a canvas (PLAN ch.20 #4). Each call is one ⌘Z step: the app keeps the canvas from before the call to undo it,
/// so an object removed with its connectors comes back with them in one step (C10).
extension CanvasFile {
  /// Smallest card or text box a resize leaves, so an object can't shrink to something that can't be grabbed again.
  public static let minimumSize = 8.0

  public func object(_ id: CanvasObjectID) -> CanvasObject? { objects.first { $0.id == id } }

  /// Put a new object on top of everything.
  public mutating func add(_ object: CanvasObject) {
    guard self.object(object.id) == nil else { return }
    objects.append(object)
  }

  /// The objects plus everything grouped with them: picking one member of a group picks the group.
  public func withGroups(_ ids: Set<CanvasObjectID>) -> Set<CanvasObjectID> {
    let groups = Set(objects.filter { ids.contains($0.id) }.compactMap(\.group))
    guard !groups.isEmpty else { return ids }
    return ids.union(objects.filter { $0.group.map(groups.contains) == true }.map(\.id))
  }

  /// Move by an offset. Attached connector ends follow their objects by themselves; a moved connector's free ends move too.
  /// At the edge of the range the whole offset shrinks, so objects moved together keep their gaps.
  public mutating func move(_ ids: Set<CanvasObjectID>, dx: Double, dy: Double) {
    let limit = Self.coordinateLimit
    var xs: [Double] = []
    var ys: [Double] = []
    for object in objects where ids.contains(object.id) {
      if object.kind != .connector {
        xs.append(object.frame.x)
        ys.append(object.frame.y)
      }
      for case .point(let x, let y)? in [object.start, object.end] {
        xs.append(x)
        ys.append(y)
      }
    }
    func allowed(_ delta: Double, _ values: [Double]) -> Double {
      guard let low = values.min(), let high = values.max() else { return 0 }
      return min(max(delta, min(0, -limit - low)), max(0, limit - high))
    }
    let dx = allowed(dx, xs)
    let dy = allowed(dy, ys)
    guard dx != 0 || dy != 0 else { return }
    func shifted(_ value: Double, by delta: Double) -> Double { min(max(value + delta, -limit), limit) }
    for index in objects.indices where ids.contains(objects[index].id) {
      objects[index].frame.x = shifted(objects[index].frame.x, by: dx)
      objects[index].frame.y = shifted(objects[index].frame.y, by: dy)
      for keyPath in [\CanvasObject.start, \CanvasObject.end] {
        if case .point(let x, let y) = objects[index][keyPath: keyPath] {
          objects[index][keyPath: keyPath] = .point(x: shifted(x, by: dx), y: shifted(y, by: dy))
        }
      }
    }
  }

  /// New frame for a card or text box, kept at least `minimumSize` and inside the coordinate range.
  public mutating func resize(_ id: CanvasObjectID, to frame: CanvasRect) {
    guard let index = objects.firstIndex(where: { $0.id == id }), objects[index].kind != .connector else { return }
    var frame = frame.clamped()
    frame.width = max(frame.width, Self.minimumSize)
    frame.height = max(frame.height, Self.minimumSize)
    objects[index].frame = frame
  }

  public mutating func setText(_ text: String, of id: CanvasObjectID) {
    guard let index = objects.firstIndex(where: { $0.id == id }) else { return }
    objects[index].text = text
  }

  /// A connector from one object to another, on top, drawn in `style`. nil (and no change) for a missing object or the same object twice.
  @discardableResult
  public mutating func connect(
    _ from: CanvasObjectID, to: CanvasObjectID, style: CanvasLineStyle = CanvasLineStyle()
  ) -> CanvasObjectID? {
    guard from != to, object(from) != nil, object(to) != nil else { return nil }
    let connector = CanvasObject(kind: .connector, start: .object(from), end: .object(to), lineStyle: style)
    objects.append(connector)
    return connector.id
  }

  /// Remove objects and every connector attached to them, also connectors attached to those connectors (C10).
  /// Returns what was removed, so the app can say how many lines went with them.
  @discardableResult
  public mutating func remove(_ ids: Set<CanvasObjectID>) -> Set<CanvasObjectID> {
    var removed = ids.intersection(objects.map(\.id))
    var grew = true
    while grew {
      grew = false
      for object in objects where !removed.contains(object.id) && object.isAttached(toAny: removed) {
        removed.insert(object.id)
        grew = true
      }
    }
    objects.removeAll { removed.contains($0.id) }
    return removed
  }

  /// Bring to the front (top of the order), keeping their order among themselves.
  public mutating func bringToFront(_ ids: Set<CanvasObjectID>) {
    let moving = objects.filter { ids.contains($0.id) }
    objects.removeAll { ids.contains($0.id) }
    objects.append(contentsOf: moving)
  }

  public mutating func sendToBack(_ ids: Set<CanvasObjectID>) {
    let moving = objects.filter { ids.contains($0.id) }
    objects.removeAll { ids.contains($0.id) }
    objects.insert(contentsOf: moving, at: 0)
  }

  /// Put objects in one new group (two or more), or take them out of their groups.
  public mutating func group(_ ids: Set<CanvasObjectID>) {
    guard ids.intersection(objects.map(\.id)).count > 1 else { return }
    let group = UUID().uuidString.lowercased()
    for index in objects.indices where ids.contains(objects[index].id) { objects[index].group = group }
  }

  public mutating func ungroup(_ ids: Set<CanvasObjectID>) {
    for index in objects.indices where ids.contains(objects[index].id) { objects[index].group = nil }
  }
}

extension CanvasObject {
  func isAttached(toAny ids: Set<CanvasObjectID>) -> Bool {
    [start, end].contains { end in
      if case .object(let id) = end { return ids.contains(id) }
      return false
    }
  }
}

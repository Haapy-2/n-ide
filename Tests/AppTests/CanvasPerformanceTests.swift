import AppKit
import NovelCore
import QuartzCore
import XCTest
@testable import NovelEditor

/// Canvas board performance (PLAN ch.20 #7, run by Scripts/perf.sh in a release build). Each frame is the main-thread work
/// from the change until the Core Animation transaction is committed. Panning and zooming go through `apply` the way the
/// SwiftUI wrapper hands them over; a drag moves one card and its lines.
@MainActor
final class CanvasPerformanceTests: XCTestCase {
  override func setUp() async throws {
    guard ProcessInfo.processInfo.environment["NOVEL_PERF_PROJECT"] != nil else {
      throw XCTSkip("Scripts/perf.sh로 실행할 때만 잰다")
    }
  }

  func testCanvas500() throws { try measure(scene(objects: 500, lines: 600), name: "canvas_500") }

  func testCanvas5000() throws { try measure(scene(objects: 5_000, lines: 6_000), name: "canvas_5000") }

  private func measure(_ canvas: CanvasFile, name: String) throws {
    let data = try canvas.diskData()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled, .resizable], backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.orderFront(nil)
    defer { window.close() }

    var model = CanvasFile()
    var board: CanvasBoardView!
    var viewport = CanvasBoard.startViewport(for: canvas)
    let clock = ContinuousClock()
    // Opening: decoding the file, building the board and its first frame.
    let open = clock.measure {
      model = try! JSONDecoder().decode(CanvasFile.self, from: data)
      board = CanvasBoardView(frame: window.contentLayoutRect)
      window.contentView = board
      board.apply(canvas: model, editable: true, selection: [], editing: nil, viewport: viewport)
      flush(window)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    let pan = frames(window) {
      viewport.pan(dx: -6, dy: -2)
      board.apply(canvas: model, editable: true, selection: [], editing: nil, viewport: viewport)
    }
    var step = 0
    let zoom = frames(window) {
      step += 1
      let scale = step % 120 < 60 ? viewport.scale * 0.98 : viewport.scale / 0.98
      viewport.zoom(to: scale, around: CanvasPoint(x: 550, y: 380))
      board.apply(canvas: model, editable: true, selection: [], editing: nil, viewport: viewport)
    }
    viewport = CanvasBoard.startViewport(for: canvas)
    board.apply(canvas: model, editable: true, selection: [], editing: nil, viewport: viewport)
    flush(window)
    let moved = model.objects[0].id
    let drag = frames(window) {
      model.move([moved], dx: 3, dy: 1)
      board.apply(canvas: model, editable: true, selection: [moved], editing: nil, viewport: viewport)
    }
    report("\(name)_open_ms", [ms(open)])
    report("\(name)_pan_ms", pan)
    report("\(name)_zoom_ms", zoom)
    report("\(name)_drag_ms", drag)
  }

  /// Cards and text boxes in a grid (5 of 6 cards), each line joining two random objects. Shapes, pictures and drawing
  /// don't exist yet, so they are left out of PLAN ch.20 #7's mix.
  private func scene(objects count: Int, lines: Int) -> CanvasFile {
    var objects: [CanvasObject] = []
    let columns = Int(Double(count).squareRoot() * 1.5)
    for index in 0..<count {
      let isCard = index % 6 != 5
      objects.append(
        CanvasObject(
          kind: isCard ? .card : .textBox,
          frame: CanvasRect(
            x: Double(index % columns) * 240, y: Double(index / columns) * 160, width: isCard ? 180 : 220,
            height: isCard ? 100 : 44),
          text: isCard ? "\(index)화 돌아온 사람\n빈 집에 불이 켜져 있다. 누가 먼저 와 있었다." : "\(index / 80)부 흐름"))
    }
    var generator = SeededGenerator(seed: 7)
    for _ in 0..<lines {
      let a = objects[Int.random(in: 0..<count, using: &generator)].id
      let b = objects[Int.random(in: 0..<count, using: &generator)].id
      objects.append(CanvasObject(kind: .connector, start: .object(a), end: .object(b)))
    }
    return CanvasFile(title: "성능", objects: objects)
  }

  private func frames(_ window: NSWindow, count: Int = 300, change: () -> Void) -> [Double] {
    let clock = ContinuousClock()
    return (0..<count).map { _ in
      ms(clock.measure {
        change()
        flush(window)
      })
    }
  }

  /// One turn of the main run loop is included, so text redraws the board spreads over frames are counted where they run.
  private func flush(_ window: NSWindow) {
    RunLoop.main.run(mode: .default, before: Date())
    window.contentView?.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    CATransaction.flush()
  }

  private func ms(_ duration: Duration) -> Double {
    Double(duration.components.seconds) * 1_000 + Double(duration.components.attoseconds) / 1e15
  }

  private func report(_ name: String, _ values: [Double]) {
    print("NOVEL_PERF \(name) " + values.map { String(format: "%.3f", $0) }.joined(separator: ","))
  }
}

/// Same lines on every run, so runs compare.
private struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64
  init(seed: UInt64) { state = seed }
  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state
  }
}

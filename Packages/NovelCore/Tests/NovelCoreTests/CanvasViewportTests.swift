import Foundation
import Testing
@testable import NovelCore

/// What part of the canvas is on screen, zooming, fitting and hit testing (PLAN ch.20 #4, C9).
struct CanvasViewportTests {
  @Test func viewAndCanvasPointsRoundTrip() {
    let viewport = CanvasViewport(originX: 40, originY: -20, scale: 2)
    let view = viewport.viewPoint(CanvasPoint(x: 10, y: 5))
    #expect(view == CanvasPoint(x: 60, y: -10))
    #expect(viewport.canvasPoint(view) == CanvasPoint(x: 10, y: 5))
  }

  @Test func zoomKeepsThePointUnderTheCursor() {
    var viewport = CanvasViewport(originX: 100, originY: 50)
    let anchor = CanvasPoint(x: 300, y: 200)
    let before = viewport.canvasPoint(anchor)
    viewport.zoom(to: 2.5, around: anchor)
    #expect(viewport.scale == 2.5)
    let after = viewport.canvasPoint(anchor)
    #expect(abs(after.x - before.x) < 1e-9 && abs(after.y - before.y) < 1e-9)
  }

  @Test func scaleAndOriginStayInRange() {
    var viewport = CanvasViewport()
    viewport.zoom(to: 50, around: CanvasPoint(x: 0, y: 0))
    #expect(viewport.scale == 4)
    viewport.zoom(to: 0, around: CanvasPoint(x: 0, y: 0))
    #expect(viewport.scale == 0.1)
    viewport.zoom(to: .nan, around: CanvasPoint(x: 0, y: 0))
    #expect(viewport.scale == 0.1)
    viewport.pan(dx: 1e12, dy: -.infinity)
    #expect(viewport.originX == CanvasFile.coordinateLimit * 0.1)
    #expect(viewport.originY == 0)
  }

  @Test func menuStepsMoveToTheNextStep() {
    #expect(CanvasViewport(scale: 1).steppedScale(up: true) == 1.5)
    #expect(CanvasViewport(scale: 1).steppedScale(up: false) == 0.75)
    #expect(CanvasViewport(scale: 1.2).steppedScale(up: false) == 1)
    #expect(CanvasViewport(scale: 4).steppedScale(up: true) == 4)
    #expect(CanvasViewport(scale: 0.1).steppedScale(up: false) == 0.1)
  }

  @Test func visibleRectFollowsScale() {
    let viewport = CanvasViewport(originX: -100, originY: 0, scale: 0.5)
    #expect(viewport.visibleRect(width: 800, height: 600) == CanvasRect(x: 200, y: 0, width: 1600, height: 1200))
  }

  @Test func fittingShowsEverythingButNeverEnlarges() {
    let small = CanvasViewport.fitting(CanvasRect(x: 0, y: 0, width: 100, height: 100), width: 1000, height: 800, margin: 40)
    #expect(small.scale == 1)
    #expect(small.viewPoint(CanvasPoint(x: 50, y: 50)) == CanvasPoint(x: 500, y: 400))

    let wide = CanvasViewport.fitting(CanvasRect(x: -500, y: 0, width: 4000, height: 100), width: 1000, height: 800, margin: 40)
    #expect(abs(wide.scale - 920.0 / 4000) < 1e-9)
    #expect(abs(wide.viewPoint(CanvasPoint(x: -500, y: 0)).x - 40) < 1e-9)

    let empty = CanvasViewport.fitting(nil, width: 1000, height: 800, margin: 40)
    #expect(empty == CanvasViewport(originX: 40, originY: 40))
  }

  @Test func contentBoundsCoverObjectsAndFreeLineEnds() {
    let card = CanvasObject(kind: .card, frame: CanvasRect(x: 10, y: 20, width: 100, height: 50))
    let line = CanvasObject(kind: .connector, start: .object(card.id), end: .point(x: 500, y: -30))
    #expect(CanvasFile(objects: [card, line]).contentBounds == CanvasRect(x: 10, y: -30, width: 490, height: 100))
    #expect(CanvasFile().contentBounds == nil)
  }

  @Test func hitFindsTheFrontObjectAndLines() {
    let back = CanvasObject(kind: .card, frame: CanvasRect(x: 0, y: 0, width: 100, height: 100))
    let front = CanvasObject(kind: .textBox, frame: CanvasRect(x: 50, y: 50, width: 100, height: 30))
    let line = CanvasObject(kind: .connector, start: .point(x: 300, y: 0), end: .point(x: 300, y: 200))
    let canvas = CanvasFile(objects: [back, front, line])
    #expect(canvas.hit(CanvasPoint(x: 60, y: 60), tolerance: 4) == front.id)
    #expect(canvas.hit(CanvasPoint(x: 10, y: 10), tolerance: 4) == back.id)
    #expect(canvas.hit(CanvasPoint(x: 303, y: 100), tolerance: 4) == line.id)
    #expect(canvas.hit(CanvasPoint(x: 310, y: 100), tolerance: 4) == nil)
  }

  @Test func hitFollowsRotation() {
    var card = CanvasObject(kind: .card, frame: CanvasRect(x: 0, y: 0, width: 200, height: 20))
    card.rotation = 90
    let canvas = CanvasFile(objects: [card])
    #expect(canvas.hit(CanvasPoint(x: 100, y: 80), tolerance: 0) == card.id)
    #expect(canvas.hit(CanvasPoint(x: 10, y: 10), tolerance: 0) == nil)
  }
}

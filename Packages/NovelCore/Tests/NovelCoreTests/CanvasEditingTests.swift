import Foundation
import Testing
@testable import NovelCore

/// Canvas editing (PLAN ch.20 #4, C9, C10) and where connectors are drawn.
struct CanvasEditingTests {
  private let a = CanvasObject(kind: .card, frame: CanvasRect(x: 0, y: 0, width: 100, height: 50), text: "가")
  private let b = CanvasObject(kind: .card, frame: CanvasRect(x: 300, y: 0, width: 100, height: 50), text: "나")
  private let c = CanvasObject(kind: .textBox, frame: CanvasRect(x: 0, y: 200, width: 100, height: 30), text: "다")

  private func canvas() -> CanvasFile { CanvasFile(title: "x", objects: [a, b, c]) }

  @Test func addPutsOnTopAndRefusesARepeatedID() {
    var canvas = canvas()
    let d = CanvasObject(kind: .card)
    canvas.add(d)
    canvas.add(d)
    #expect(canvas.objects.map(\.id) == [a.id, b.id, c.id, d.id])
  }

  @Test func removingTakesAttachedConnectorsInOneStep() throws {
    var canvas = canvas()
    let abMade = canvas.connect(a.id, to: b.id)
    let ab = try #require(abMade)
    let bcMade = canvas.connect(b.id, to: c.id)
    let bc = try #require(bcMade)
    let free = CanvasObject(kind: .connector, start: .object(ab), end: .point(x: 5, y: 5))
    canvas.add(free)
    let before = canvas

    let removed = canvas.remove([a.id])
    #expect(removed == [a.id, ab, free.id], "선에 붙은 선까지 함께")
    #expect(canvas.objects.map(\.id) == [b.id, c.id, bc])
    canvas = before
    #expect(canvas.object(free.id) != nil, "되돌리기는 이전 값 하나로")
  }

  @Test func connectRefusesSelfAndMissing() {
    var canvas = canvas()
    #expect(canvas.connect(a.id, to: a.id) == nil)
    #expect(canvas.connect(a.id, to: .make()) == nil)
    #expect(canvas.objects.count == 3)
  }

  @Test func moveFollowsGroupsAndMovesFreeEnds() {
    var canvas = canvas()
    canvas.group([a.id, c.id])
    let picked = canvas.withGroups([a.id])
    #expect(picked == [a.id, c.id])
    let line = CanvasObject(kind: .connector, start: .object(b.id), end: .point(x: 10, y: 10))
    canvas.add(line)
    canvas.move(picked.union([line.id]), dx: 5, dy: -5)
    #expect(canvas.object(a.id)?.frame.x == 5)
    #expect(canvas.object(c.id)?.frame.y == 195)
    #expect(canvas.object(b.id)?.frame.x == 300)
    #expect(canvas.object(line.id)?.end == .point(x: 15, y: 5))
    #expect(canvas.object(line.id)?.start == .object(b.id), "붙은 끝은 물체를 따라갈 뿐 그대로")

    canvas.ungroup([c.id])
    #expect(canvas.withGroups([a.id]) == [a.id])
  }

  @Test func movingTogetherAtTheEdgeKeepsTheGaps() {
    var canvas = canvas()
    canvas.move([a.id], dx: CanvasFile.coordinateLimit - 10, dy: 0)
    canvas.move([b.id], dx: CanvasFile.coordinateLimit - 1000 - 300, dy: 0)
    canvas.move([a.id, b.id], dx: 100, dy: 0)
    #expect(canvas.object(a.id)?.frame.x == CanvasFile.coordinateLimit)
    #expect(canvas.object(b.id)?.frame.x == CanvasFile.coordinateLimit - 990, "간격 990은 그대로")
  }

  @Test func groupNeedsTwoObjectsThatExist() {
    var canvas = canvas()
    canvas.group([a.id, .make()])
    #expect(canvas.object(a.id)?.group == nil)
  }

  @Test func moveAndResizeStayInRange() {
    var canvas = canvas()
    canvas.move([a.id], dx: 1e9, dy: 0)
    #expect(canvas.object(a.id)?.frame.x == CanvasFile.coordinateLimit)
    canvas.resize(b.id, to: CanvasRect(x: 0, y: 0, width: -10, height: 1e9))
    #expect(canvas.object(b.id)?.frame.width == CanvasFile.minimumSize)
    #expect(canvas.object(b.id)?.frame.height == CanvasFile.sizeLimit)
  }

  @Test func orderChangesKeepRelativeOrder() {
    var canvas = canvas()
    canvas.bringToFront([a.id, b.id])
    #expect(canvas.objects.map(\.id) == [c.id, a.id, b.id])
    canvas.sendToBack([b.id])
    #expect(canvas.objects.map(\.id) == [b.id, c.id, a.id])
  }

  @Test func textEditKeepsEverythingElse() {
    var canvas = canvas()
    canvas.setText("한서윤이 돌아온다", of: a.id)
    #expect(canvas.object(a.id)?.text == "한서윤이 돌아온다")
    #expect(canvas.object(a.id)?.frame == a.frame)
  }

  // MARK: - Connector geometry

  @Test func connectorEndsSitOnCardEdges() throws {
    var canvas = canvas()
    let abMade = canvas.connect(a.id, to: b.id)
    let ab = try #require(abMade)
    let line = try #require(canvas.object(ab))
    let ends = try #require(canvas.endpoints(of: line))
    #expect(ends.start == CanvasPoint(x: 100, y: 25))
    #expect(ends.end == CanvasPoint(x: 300, y: 25))
  }

  @Test func rotatedCardEdgeIsFoundInItsOwnSpace() throws {
    var rotated = a
    rotated.rotation = 90
    rotated.frame = CanvasRect(x: 0, y: 0, width: 100, height: 20)
    let line = CanvasObject(kind: .connector, start: .object(rotated.id), end: .point(x: 50, y: 200))
    let canvas = CanvasFile(objects: [rotated, line])
    let ends = try #require(canvas.endpoints(of: line))
    // Turned upright, the card reaches 50 below its center (10), so the line leaves it at y = 60.
    #expect(abs(ends.start.x - 50) < 1e-9)
    #expect(abs(ends.start.y - 60) < 1e-9)
    #expect(ends.end == CanvasPoint(x: 50, y: 200))
  }

  @Test func connectorToAConnectorUsesItsMiddleAndAMissingEndHasNoLine() throws {
    var canvas = canvas()
    let abMade = canvas.connect(a.id, to: b.id)
    let ab = try #require(abMade)
    let toLine = CanvasObject(kind: .connector, start: .object(ab), end: .point(x: 200, y: 300))
    canvas.add(toLine)
    let ends = try #require(canvas.endpoints(of: toLine))
    #expect(ends.start == CanvasPoint(x: 200, y: 25))

    let second = CanvasObject(kind: .connector, start: .object(toLine.id), end: .point(x: 0, y: 400))
    canvas.add(second)
    #expect(canvas.endpoints(of: second)?.start == CanvasPoint(x: 200, y: 162.5), "선에 붙은 선에 붙은 선도 그린다")

    let dangling = CanvasObject(kind: .connector, start: .object(.make()), end: .point(x: 0, y: 0))
    #expect(canvas.endpoints(of: dangling) == nil)
  }

  @Test func colorStoresTokenAndGrayClearsIt() throws {
    var canvas = canvas()
    let lineMade = canvas.connect(a.id, to: b.id)
    let line = try #require(lineMade)
    canvas.setColor("blue", of: [a.id, c.id, line])
    #expect(canvas.object(a.id)?.color == "blue")
    #expect(canvas.object(c.id)?.color == nil, "글 상자 색은 글 모양과 함께")
    #expect(canvas.object(b.id)?.color == nil)
    #expect(canvas.object(line)?.color == nil, "선 색은 선 모양과 함께")
    canvas.setColor(CanvasPalette.gray, of: [a.id])
    #expect(canvas.object(a.id)?.color == nil, "기본 회색은 값을 쓰지 않음")
  }

  @Test func unknownColorsShowGrayButStayInTheFile() throws {
    #expect(CanvasPalette.shown(nil) == CanvasPalette.gray)
    #expect(CanvasPalette.shown("teal") == "teal")
    #expect(CanvasPalette.shown("mauve") == CanvasPalette.gray)
    #expect(CanvasPalette.shown("#336699") == CanvasPalette.gray)
    let card = CanvasObject(kind: .card, color: "mauve")
    let data = try CanvasFile(title: "x", objects: [card]).diskData()
    let read = try JSONDecoder().decode(CanvasFile.self, from: data)
    #expect(read.objects.first?.color == "mauve")
  }

  @Test func lineStyleChangesConnectorsOnlyAndDropsTheDefaultWidth() throws {
    var canvas = canvas()
    let made = canvas.connect(a.id, to: b.id, style: CanvasLineStyle(dashed: true, width: 2))
    let line = try #require(made)
    #expect(canvas.object(line)?.lineStyle == CanvasLineStyle(dashed: true, arrow: true, width: 2))
    canvas.setLineStyle(of: [line, a.id]) {
      $0.arrow = false
      $0.width = CanvasLineStyle.defaultWidth
    }
    #expect(canvas.object(line)?.lineStyle == CanvasLineStyle(dashed: true, arrow: false, width: nil))
    #expect(canvas.object(a.id)?.lineStyle == CanvasLineStyle(), "카드는 그대로")
  }

  @Test func lineStyleIsWrittenOnlyWhenNotDefault() throws {
    var canvas = canvas()
    let plainMade = canvas.connect(a.id, to: b.id)
    let plain = try #require(plainMade)
    let styledMade = canvas.connect(b.id, to: c.id, style: CanvasLineStyle(dashed: true, arrow: false, width: 2.5))
    let styled = try #require(styledMade)
    let data = try canvas.diskData()
    let json = try #require(String(data: data, encoding: .utf8))
    #expect(json.components(separatedBy: "\"dashed\"").count == 2, "점선인 선 하나만")
    #expect(json.components(separatedBy: "\"arrow\"").count == 2)
    #expect(json.components(separatedBy: "\"lineWidth\"").count == 2)
    let read = try JSONDecoder().decode(CanvasFile.self, from: data)
    #expect(read.object(plain)?.lineStyle == CanvasLineStyle())
    #expect(read.object(styled)?.lineStyle == CanvasLineStyle(dashed: true, arrow: false, width: 2.5))
    #expect(read.object(styled)?.extra.isEmpty == true, "알려진 키는 extra에 들어가지 않음")
  }

  @Test func drawnWidthStaysUnderThreePoints() {
    #expect(CanvasLineStyle().drawnWidth == CanvasLineStyle.defaultWidth)
    #expect(CanvasLineStyle(width: 9).drawnWidth == 2.5)
    #expect(CanvasLineStyle(width: 0).drawnWidth == 0.5)
  }
}

/// Connectors pinned to card sides (decision 70).
struct CanvasSideTests {
  private let a = CanvasObject(kind: .card, frame: CanvasRect(x: 0, y: 0, width: 100, height: 50))
  private let b = CanvasObject(kind: .card, frame: CanvasRect(x: 300, y: 200, width: 100, height: 50))

  @Test func sidePointsAreSideMiddlesAndFollowRotation() {
    #expect(a.sidePoint(.top) == CanvasPoint(x: 50, y: 0))
    #expect(a.sidePoint(.right) == CanvasPoint(x: 100, y: 25))
    #expect(a.sidePoint(.bottom) == CanvasPoint(x: 50, y: 50))
    #expect(a.sidePoint(.left) == CanvasPoint(x: 0, y: 25))
    var turned = a
    turned.rotation = 90
    let right = turned.sidePoint(.right)
    #expect(abs(right.x - 50) < 0.0001 && abs(right.y - 75) < 0.0001, "90도 돌리면 오른쪽 면이 아래로")
    #expect(a.nearestSide(to: CanvasPoint(x: 120, y: 30)) == .right)
    #expect(a.nearestSide(to: CanvasPoint(x: 40, y: -10)) == .top)
  }

  @Test func pinnedEndsDrawFromTheirSides() throws {
    var canvas = CanvasFile(title: "x", objects: [a, b])
    let made = canvas.connect(a.id, side: .bottom, to: b.id, side: .left)
    let line = try #require(made.flatMap { canvas.object($0) })
    let ends = try #require(canvas.endpoints(of: line))
    #expect(ends.start == CanvasPoint(x: 50, y: 50))
    #expect(ends.end == CanvasPoint(x: 300, y: 225))
  }

  @Test func connectingTheSamePairAgainOnlyMovesSides() throws {
    var canvas = CanvasFile(title: "x", objects: [a, b])
    let firstMade = canvas.connect(a.id, side: .right, to: b.id, side: .left)
    let first = try #require(firstMade)
    let again = canvas.connect(b.id, side: .top, to: a.id, side: .bottom)
    #expect(again == first)
    #expect(canvas.objects.filter { $0.kind == .connector }.count == 1)
    #expect(canvas.object(first)?.startSide == .bottom, "방향은 처음 선 그대로, 면만 바뀜")
    #expect(canvas.object(first)?.endSide == .top)
    #expect(canvas.connect(a.id, side: .top, to: a.id, side: .left) == nil)
    #expect(canvas.connect(a.id, side: .top, to: first, side: .left) == nil, "선에는 면이 없음")
  }

  @Test func attachTargetSnapsWithinTheDistanceAndPicksTheTopmost() {
    let on = CanvasObject(kind: .textBox, frame: CanvasRect(x: 320, y: 210, width: 50, height: 30))
    let canvas = CanvasFile(title: "x", objects: [a, b, on])
    #expect(canvas.attachTarget(near: CanvasPoint(x: 124, y: 25))?.id == a.id, "가장자리 24pt 안")
    #expect(canvas.attachTarget(near: CanvasPoint(x: 130, y: 25)) == nil)
    #expect(canvas.attachTarget(near: CanvasPoint(x: 330, y: 220))?.id == on.id, "위에 있는 것 먼저")
    #expect(canvas.attachTarget(near: CanvasPoint(x: 330, y: 220), excluding: on.id)?.id == b.id)
    #expect(canvas.attachTarget(near: CanvasPoint(x: 124, y: 25))?.side == .right)
  }

  @Test func sidesRoundTripAndUnknownSidesStay() throws {
    var canvas = CanvasFile(title: "x", objects: [a, b])
    let lineMade = canvas.connect(a.id, side: .top, to: b.id, side: .left)
    let line = try #require(lineMade)
    var read = try JSONDecoder().decode(CanvasFile.self, from: canvas.diskData())
    #expect(read.object(line)?.startSide == .top)
    #expect(read.object(line)?.endSide == .left)

    let json = #"{"schemaVersion":1,"title":"x","objects":[{"id":"l","kind":"connector","start":{"object":"p"},"end":{"x":1,"y":2},"startSide":"corner","endSide":7}]}"#
    read = try JSONDecoder().decode(CanvasFile.self, from: Data(json.utf8))
    let odd = try #require(read.objects.first)
    #expect(odd.startSide == nil && odd.endSide == nil)
    let written = try #require(String(data: read.diskData(), encoding: .utf8))
    #expect(written.contains("\"corner\""))
    #expect(written.contains("\"endSide\" : 7") || written.contains("\"endSide\":7"))
  }
}

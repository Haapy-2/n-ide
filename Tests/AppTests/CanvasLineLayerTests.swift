import NovelCore
import XCTest

@testable import NovelEditor

/// How a connector layer draws each line style (decision 70, 73).
final class CanvasLineLayerTests: XCTestCase {
  private let ends = CanvasLinePath.polyline([CanvasPoint(x: 0, y: 0), CanvasPoint(x: 100, y: 0)])

  func testSolidLineWithArrowStopsAtTheArrowBase() throws {
    let layer = CanvasLineLayer()
    layer.shape(ends, CanvasLineStyle())
    XCTAssertNil(layer.lineDashPattern)
    XCTAssertEqual(layer.lineWidth, CanvasLineStyle.defaultWidth)
    let head = try XCTUnwrap(layer.sublayers?.first as? CAShapeLayer)
    XCTAssertNotNil(head.path)
    let shaft = try XCTUnwrap(layer.path).boundingBoxOfPath
    XCTAssertLessThan(shaft.maxX, 100, "넓은 선이 화살 끝 밖으로 나오지 않게")
    XCTAssertGreaterThan(shaft.maxX, 85)
  }

  func testDashedWithoutArrowReachesTheEnd() throws {
    let layer = CanvasLineLayer()
    layer.shape(ends, CanvasLineStyle(dashed: true, arrow: false, width: 2.5))
    XCTAssertNotNil(layer.lineDashPattern)
    XCTAssertEqual(layer.lineWidth, 2.5)
    XCTAssertNil((layer.sublayers?.first as? CAShapeLayer)?.path)
    XCTAssertEqual(try XCTUnwrap(layer.path).boundingBoxOfPath.maxX, 100, accuracy: 0.001)
  }

  func testSelectedLineIsAtLeastTwoPoints() {
    let layer = CanvasLineLayer()
    layer.shape(ends, CanvasLineStyle(width: 1))
    layer.isSelected = true
    layer.applyColors()
    XCTAssertEqual(layer.lineWidth, 2)
    layer.isSelected = false
    layer.applyColors()
    XCTAssertEqual(layer.lineWidth, 1)
  }

  func testElbowAndCurveArrowsPointTheWayTheLineArrives() throws {
    let layer = CanvasLineLayer()
    layer.shape(
      .polyline([CanvasPoint(x: 0, y: 0), CanvasPoint(x: 50, y: 0), CanvasPoint(x: 50, y: 100)]), CanvasLineStyle())
    let shaft = try XCTUnwrap(layer.path).boundingBoxOfPath
    XCTAssertEqual(shaft.maxX, 50, accuracy: 0.001, "꺾인 모서리를 지남")
    XCTAssertLessThan(shaft.maxY, 100)
    let head = try XCTUnwrap((layer.sublayers?.first as? CAShapeLayer)?.path).boundingBoxOfPath
    XCTAssertLessThan(head.width, head.height, "아래로 향한 화살촉")

    layer.shape(
      .curve([CanvasPoint(x: 0, y: 0), CanvasPoint(x: 0, y: 60), CanvasPoint(x: 100, y: 40), CanvasPoint(x: 100, y: 100)]),
      CanvasLineStyle(arrow: false))
    XCTAssertEqual(try XCTUnwrap(layer.path).boundingBoxOfPath.maxY, 100, accuracy: 0.001)
  }
}

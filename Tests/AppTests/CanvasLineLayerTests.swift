import NovelCore
import XCTest

@testable import NovelEditor

/// How a connector layer draws each line style (decision 70, 73).
final class CanvasLineLayerTests: XCTestCase {
  private let ends = (start: CanvasPoint(x: 0, y: 0), end: CanvasPoint(x: 100, y: 0))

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
}

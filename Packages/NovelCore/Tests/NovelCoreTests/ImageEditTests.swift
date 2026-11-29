import Foundation
import Testing
@testable import NovelCore

struct ImageEditTests {
  @Test func startsAsIdentity() {
    let edit = ImageEdit()
    #expect(edit.isIdentity)
    #expect(edit.pixelCrop(in: ImageEdit.Size(width: 400, height: 300)) == ImageEdit.Box(x: 0, y: 0, width: 400, height: 300))
  }

  @Test func rotatingSwapsTheSizeAndFourTurnsComeBack() {
    var edit = ImageEdit()
    edit.rotate(clockwise: true)
    #expect(edit.quarterTurns == 1)
    #expect(edit.rotatedSize(ImageEdit.Size(width: 400, height: 300)) == ImageEdit.Size(width: 300, height: 400))
    edit.rotate(clockwise: false)
    #expect(edit.isIdentity)
    for _ in 0..<4 { edit.rotate(clockwise: false) }
    #expect(edit.isIdentity)
  }

  @Test func cropBoxTurnsWithThePicture() {
    var edit = ImageEdit()
    // The top-left quarter of the picture.
    edit.setCrop(ImageEdit.Box(x: 0, y: 0, width: 0.5, height: 0.5))
    edit.rotate(clockwise: true)
    // After turning right, the old top-left is the top-right.
    #expect(edit.crop == ImageEdit.Box(x: 0.5, y: 0, width: 0.5, height: 0.5))
    edit.rotate(clockwise: true)
    #expect(edit.crop == ImageEdit.Box(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
    edit.rotate(clockwise: false)
    edit.rotate(clockwise: false)
    #expect(edit.crop == ImageEdit.Box(x: 0, y: 0, width: 0.5, height: 0.5))

    var strip = ImageEdit()
    strip.setCrop(ImageEdit.Box(x: 0.1, y: 0.2, width: 0.3, height: 0.6))
    strip.rotate(clockwise: false)
    #expect(abs(strip.crop.x - 0.2) < 1e-9 && abs(strip.crop.y - 0.6) < 1e-9)
    #expect(abs(strip.crop.width - 0.6) < 1e-9 && abs(strip.crop.height - 0.3) < 1e-9)
  }

  @Test func cropStaysInsideAndNotTooSmall() {
    var edit = ImageEdit()
    edit.setCrop(ImageEdit.Box(x: 0.9, y: -0.2, width: 0.5, height: 0.01))
    #expect(edit.crop.maxX <= 1 && edit.crop.y >= 0)
    #expect(edit.crop.width == 0.5)
    #expect(edit.crop.height == ImageEdit.minimumSide)
    edit.setCrop(ImageEdit.Box(x: -1, y: -1, width: 3, height: 3))
    #expect(edit.crop == ImageEdit.Box(x: 0, y: 0, width: 1, height: 1))
  }

  @Test func pixelCropIsWholeAndInside() {
    var edit = ImageEdit()
    edit.setCrop(ImageEdit.Box(x: 0.25, y: 0.5, width: 0.5, height: 0.5))
    #expect(edit.pixelCrop(in: ImageEdit.Size(width: 401, height: 301)) == ImageEdit.Box(x: 100, y: 151, width: 201, height: 150))
    // A tiny picture still gives at least one pixel.
    let tiny = edit.pixelCrop(in: ImageEdit.Size(width: 1, height: 1))
    #expect(tiny.width >= 1 && tiny.height >= 1 && tiny.maxX <= 1 && tiny.maxY <= 1)
  }

  @Test func editedNameIsMarkedOnce() {
    #expect(ImageEdit.editedName("지도") == "지도 (편집)")
    #expect(ImageEdit.editedName("지도 (편집)") == "지도 (편집)")
  }
}

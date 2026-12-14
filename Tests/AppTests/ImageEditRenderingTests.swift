import CoreGraphics
import ImageIO
import NovelCore
import UniformTypeIdentifiers
import XCTest
@testable import NovelEditor

/// Cropped or turned copies (decision 56): the right way round, the right part, a new file in the original's format, original untouched.
final class ImageEditRenderingTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!

  override func setUp() async throws {
    folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "build/tmp/image-edit-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "작품")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  /// 4×2 blue picture whose top-left pixel is red.
  private func marked(_ type: UTType) throws -> Data {
    let context = CGContext(
      data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    // y goes up in Core Graphics, so the top row is y = 1.
    context.fill(CGRect(x: 0, y: 1, width: 1, height: 1))
    let data = NSMutableData()
    let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return data as Data
  }

  /// Red-ness of each pixel, rows from the top.
  private func redMap(_ image: CGImage) -> [[Bool]] {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(
      data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return (0..<height).map { row in
      (0..<width).map { column in
        let index = (row * width + column) * 4
        return bytes[index] > 128 && bytes[index + 2] < 128
      }
    }
  }

  private func edited(_ edit: ImageEdit, type: UTType = .png, fileExtension: String = "png") throws -> (String, String, CGImage) {
    let original = try store.addImage(try marked(type), fileExtension: fileExtension)
    let copy = try ImageEditRendering.writeEdited(fileName: original, edit: edit, store: store)
    let image = try XCTUnwrap(ImageEditRendering.load(store.layout.imageFile(named: copy), maxPixel: nil))
    return (original, copy, image)
  }

  func testTurningRightPutsTheTopLeftAtTheTopRight() throws {
    var edit = ImageEdit()
    edit.rotate(clockwise: true)
    let (_, _, image) = try edited(edit)
    XCTAssertEqual(image.width, 2)
    XCTAssertEqual(image.height, 4)
    let map = redMap(image)
    XCTAssertTrue(map[0][1], "\(map)")
    XCTAssertEqual(map.flatMap { $0 }.filter { $0 }.count, 1)
  }

  func testTurningLeftPutsTheTopLeftAtTheBottomLeft() throws {
    var edit = ImageEdit()
    edit.rotate(clockwise: false)
    let map = redMap(try edited(edit).2)
    XCTAssertTrue(map[3][0], "\(map)")
  }

  func testCropKeepsTheChosenPart() throws {
    var edit = ImageEdit()
    edit.setCrop(ImageEdit.Box(x: 0, y: 0, width: 0.5, height: 0.5))
    let (original, copy, image) = try edited(edit)
    XCTAssertEqual(image.width, 2)
    XCTAssertEqual(image.height, 1)
    XCTAssertEqual(redMap(image), [[true, false]])
    XCTAssertNotEqual(copy, original)
    XCTAssertTrue(copy.hasSuffix(".png"))
    let originalImage = try XCTUnwrap(ImageEditRendering.load(store.layout.imageFile(named: original), maxPixel: nil))
    XCTAssertEqual(originalImage.width, 4, "the original is never changed (G3)")
  }

  func testJPEGStaysJPEG() throws {
    var edit = ImageEdit()
    edit.rotate(clockwise: true)
    let (_, copy, _) = try edited(edit, type: .jpeg, fileExtension: "jpg")
    XCTAssertTrue(copy.hasSuffix(".jpg"))
    let type = CGImageSourceCreateWithURL(store.layout.imageFile(named: copy) as CFURL, nil).flatMap { CGImageSourceGetType($0) }
    XCTAssertEqual(type as String?, "public.jpeg")
  }

  /// A phone photo taken upright is stored sideways with an EXIF turn. Cropping it works on the picture as seen, and
  /// the copy shows the same way up (the turn isn't applied twice).
  func testUprightPhonePhotoIsCroppedAsSeen() throws {
    // Stored 40×20, top-left quarter red; orientation 6 shows it turned right: 20×40 with the red at the top right.
    let context = CGContext(
      data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 10, width: 20, height: 10))
    let data = NSMutableData()
    let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(
      destination, context.makeImage()!,
      [
        kCGImageDestinationLossyCompressionQuality: 1.0,
        // The top-level key alone isn't written into a JPEG; the TIFF one is.
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFOrientation: 6],
      ] as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    let original = try store.addImage(data as Data, fileExtension: "jpg")
    let originalBytes = try Data(contentsOf: store.layout.imageFile(named: original))

    var edit = ImageEdit()
    edit.setCrop(ImageEdit.Box(x: 0, y: 0, width: 1, height: 0.5))
    let copy = try ImageEditRendering.writeEdited(fileName: original, edit: edit, store: store)
    let image = try XCTUnwrap(ImageEditRendering.load(store.layout.imageFile(named: copy), maxPixel: nil))

    XCTAssertEqual(image.width, 20)
    XCTAssertEqual(image.height, 20)
    guard image.width == 20, image.height == 20 else { return }
    let map = redMap(image)
    XCTAssertTrue(map[10][15], "오른쪽이 빨강")
    XCTAssertFalse(map[10][4], "왼쪽은 파랑")
    XCTAssertEqual(try Data(contentsOf: store.layout.imageFile(named: original)), originalBytes, "원본은 그대로")
  }

  func testMissingFileIsUnreadable() {
    XCTAssertThrowsError(try ImageEditRendering.writeEdited(fileName: "없음.png", edit: ImageEdit(), store: store))
  }
}

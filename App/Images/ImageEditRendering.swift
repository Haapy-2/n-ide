import CoreGraphics
import Foundation
import ImageIO
import NovelCore
import UniformTypeIdentifiers

/// Drawing and saving a cropped or turned copy (decision 56). The original is never touched (decision 34, G3):
/// the copy goes to a new file in the same format. Everything here runs off the main thread.
enum ImageEditRendering {
  nonisolated enum Failure: Error {
    case unreadable
    case writeFailed(String)
  }

  /// The picture the way it looks (EXIF orientation applied), at most `maxPixel` on the longer side, or full size when nil.
  nonisolated static func load(_ url: URL, maxPixel: Int?) -> CGImage? {
    let options = [kCGImageSourceShouldCache: false] as CFDictionary
    guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int
    else { return nil }
    let limit = min(maxPixel ?? Int.max, max(width, height))
    let thumbnail = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: max(limit, 1),
    ] as CFDictionary
    return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail)
  }

  /// Turned clockwise by quarter turns.
  nonisolated static func rotated(_ image: CGImage, quarterTurns: Int) -> CGImage? {
    let turns = ((quarterTurns % 4) + 4) % 4
    guard turns != 0 else { return image }
    let width = image.width
    let height = image.height
    let size = turns % 2 == 0 ? (width, height) : (height, width)
    guard let context = context(width: size.0, height: size.1, like: image) else { return nil }
    // Core Graphics has y going up, so a clockwise turn on screen is a negative angle here.
    context.translateBy(x: CGFloat(size.0) / 2, y: CGFloat(size.1) / 2)
    context.rotate(by: -CGFloat(turns) * .pi / 2)
    context.draw(image, in: CGRect(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2, width: CGFloat(width), height: CGFloat(height)))
    return context.makeImage()
  }

  /// Turn, then crop.
  nonisolated static func applying(_ edit: ImageEdit, to image: CGImage) -> CGImage? {
    guard let turned = rotated(image, quarterTurns: edit.quarterTurns) else { return nil }
    let box = edit.pixelCrop(in: ImageEdit.Size(width: Double(turned.width), height: Double(turned.height)))
    return turned.cropping(to: CGRect(x: box.x, y: box.y, width: box.width, height: box.height))
  }

  /// Write the edited copy of `fileName` as a new picture in `images/` and return its file name.
  /// PNG stays lossless; JPEG and HEIC are written in their own format at quality 0.95.
  nonisolated static func writeEdited(fileName: String, edit: ImageEdit, store: ProjectStore) throws(Failure) -> String {
    let url = store.layout.imageFile(named: fileName)
    let type = CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceGetType($0) as String? }
    guard let original = load(url, maxPixel: nil), let edited = applying(edit, to: original) else { throw .unreadable }
    let (identifier, fileExtension, lossy): (String, String, Bool) =
      switch type {
      case "public.jpeg": (UTType.jpeg.identifier, "jpg", true)
      case "public.heic": (UTType.heic.identifier, "heic", true)
      default: (UTType.png.identifier, "png", false)
      }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, identifier as CFString, 1, nil) else { throw .unreadable }
    let properties = lossy ? [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary : nil
    CGImageDestinationAddImage(destination, edited, properties)
    guard CGImageDestinationFinalize(destination) else { throw .unreadable }
    do {
      return try store.addImage(data as Data, fileExtension: fileExtension)
    } catch let error as ProjectError {
      throw .writeFailed(error.userMessage)
    } catch {
      throw .writeFailed(error.localizedDescription)
    }
  }

  nonisolated private static func context(width: Int, height: Int, like image: CGImage) -> CGContext? {
    let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
    return CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  }
}

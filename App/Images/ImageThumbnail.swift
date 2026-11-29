import CoreGraphics
import SwiftUI

/// 28 pt picture-panel thumbnail (PLAN ch.19 #8). Decoded off the main thread at 28 pt × screen scale only, and only for rows
/// the list actually builds (visible ones). A missing or unreadable file shows a gray box instead.
struct ImageThumbnail: View {
  let url: URL
  let isMissing: Bool
  let cache: ImageThumbnailCache
  static let size: CGFloat = 28

  @Environment(\.displayScale) private var displayScale
  @State private var image: CGImage?
  @State private var failed = false

  var body: some View {
    ZStack {
      if let image, !isMissing {
        Image(decorative: image, scale: displayScale)
          .resizable()
          .aspectRatio(contentMode: .fill)
      } else {
        Color.inkMuted.opacity(failed || isMissing ? 0.18 : 0.08)
        if failed || isMissing {
          Image(systemName: "photo")
            .font(.system(size: 11))
            .foregroundStyle(Color.inkMuted)
        }
      }
    }
    .frame(width: Self.size, height: Self.size)
    .clipShape(RoundedRectangle(cornerRadius: 4))
    .task(id: isMissing ? nil : url) {
      guard !isMissing else { return }
      let loaded = await cache.thumbnail(for: url, maxPixel: Int((Self.size * displayScale).rounded(.up)))
      image = loaded
      failed = loaded == nil
    }
  }
}

/// Thumbnails of one open panel, keyed by file and its modification date so a file changed outside decodes again (G5).
/// Dropped with the panel when it closes.
@MainActor
final class ImageThumbnailCache {
  private var images: [URL: (modified: Date?, maxPixel: Int, image: CGImage)] = [:]

  func thumbnail(for url: URL, maxPixel: Int) async -> CGImage? {
    let modified = await Task.detached(priority: .utility) {
      try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }.value
    if let cached = images[url], cached.modified == modified, cached.maxPixel >= maxPixel { return cached.image }
    let cgImage = await Task.detached(priority: .utility) { () -> CGImage? in
      // A file only in iCloud would make the decode wait for the download (G17); it shows as a box until it arrives.
      guard !EditorImages.awaitsDownload(url) else { return nil }
      return EditorImages.decodeThumbnail(url, maxPixel: maxPixel)
    }.value
    guard let cgImage else { return nil }
    images[url] = (modified, maxPixel, cgImage)
    return cgImage
  }
}

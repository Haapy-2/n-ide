import Foundation

/// Minimal RGB PNG encoder for dummy pictures. Foundation only, like the rest of the package (no ImageIO).
/// `NSData.compressed(using: .zlib)` yields raw DEFLATE, so the zlib header and Adler-32 trailer PNG needs are added here.
enum PNGWriter {
  /// A smooth gradient with a seeded grain, so files compress like a photo-ish picture rather than a flat color.
  static func gradient(width: Int, height: Int, seed: UInt8) throws -> Data {
    let rowLength = 1 + width * 3
    var pixels = Data(count: rowLength * height)
    pixels.withUnsafeMutableBytes { raw in
      let bytes = raw.bindMemory(to: UInt8.self)
      for y in 0..<height {
        let row = y * rowLength
        bytes[row] = 0
        for x in 0..<width {
          let at = row + 1 + x * 3
          let grain = UInt8(truncatingIfNeeded: (x &* 7 &+ y &* 13) ^ Int(seed)) & 0x0F
          bytes[at] = UInt8(x * 255 / max(width - 1, 1)) &+ grain
          bytes[at + 1] = UInt8(y * 255 / max(height - 1, 1)) &+ grain
          bytes[at + 2] = seed &+ grain
        }
      }
    }
    let deflated = try (pixels as NSData).compressed(using: .zlib) as Data

    var zlib = Data([0x78, 0x01])
    zlib.append(deflated)
    zlib.append(bigEndian(adler32(pixels)))

    var header = Data()
    header.append(bigEndian(UInt32(width)))
    header.append(bigEndian(UInt32(height)))
    header.append(contentsOf: [8, 2, 0, 0, 0])  // 8-bit, RGB, deflate, no filter method variants, no interlace

    var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    png.append(chunk("IHDR", header))
    png.append(chunk("IDAT", zlib))
    png.append(chunk("IEND", Data()))
    return png
  }

  private static func chunk(_ type: String, _ body: Data) -> Data {
    let typed = Data(type.utf8) + body
    var out = bigEndian(UInt32(body.count))
    out.append(typed)
    out.append(bigEndian(crc32(typed)))
    return out
  }

  private static func bigEndian(_ value: UInt32) -> Data {
    withUnsafeBytes(of: value.bigEndian) { Data($0) }
  }

  private static let crcTable: [UInt32] = (0..<256).map { n in
    var c = UInt32(n)
    for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    return c
  }

  private static func crc32(_ data: Data) -> UInt32 {
    var c: UInt32 = 0xFFFF_FFFF
    for byte in data { c = crcTable[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
    return c ^ 0xFFFF_FFFF
  }

  private static func adler32(_ data: Data) -> UInt32 {
    var a: UInt32 = 1
    var b: UInt32 = 0
    data.withUnsafeBytes { raw in
      // 5552 is the largest run before the sums can overflow 32 bits.
      for block in stride(from: 0, to: raw.count, by: 5552) {
        for byte in raw[block..<min(block + 5552, raw.count)] {
          a += UInt32(byte)
          b += a
        }
        a %= 65521
        b %= 65521
      }
    }
    return b << 16 | a
  }
}

import Foundation

/// Minimal zip writer for serial export: entries stored without compression (pictures are already compressed), names in NFC
/// UTF-8 with the UTF-8 flag (bit 11). The system's own zip leaves that flag off, so Windows shows Korean names garbled.
public enum ZipWriter {
  public struct Entry: Sendable {
    /// Path inside the zip, `/`-separated, no leading `/`.
    public let path: String
    /// nil = folder entry.
    public let source: URL?

    public init(path: String, source: URL?) {
      self.path = path
      self.source = source
    }
  }

  public enum Failure: Error, Equatable {
    case unreadable(String)
    /// Over 4 GB or 65,535 entries would need zip64, which this doesn't write.
    case tooLarge
  }

  public static func write(_ entries: [Entry], to url: URL, date: Date = Date()) throws {
    guard entries.count < 0xFFFF else { throw Failure.tooLarge }
    let (time, day) = dosDateTime(date)
    // Streamed to the file entry by entry, so a large export never sits in memory whole.
    guard !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
      FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil),
      let handle = try? FileHandle(forWritingTo: url)
    else { throw CocoaError(.fileWriteFileExists) }
    defer { try? handle.close() }
    var written = 0
    var central = Data()
    for entry in entries {
      let isFolder = entry.source == nil
      var name = entry.path.precomposedStringWithCanonicalMapping
      if isFolder, !name.hasSuffix("/") { name += "/" }
      let nameBytes = Data(name.utf8)
      let data: Data
      if let source = entry.source {
        guard let read = FileManager.default.contents(atPath: source.path(percentEncoded: false)) else {
          throw Failure.unreadable(entry.path)
        }
        data = read
      } else {
        data = Data()
      }
      guard written + data.count + nameBytes.count + 30 < 0xFFFF_FFFF, nameBytes.count < 0xFFFF else {
        throw Failure.tooLarge
      }
      let crc = crc32(data)
      let offset = UInt32(written)
      var output = Data()
      output.append(le32(0x0403_4B50))
      output.append(le16(20))
      output.append(le16(0x0800))
      output.append(le16(0))
      output.append(le16(time))
      output.append(le16(day))
      output.append(le32(crc))
      output.append(le32(UInt32(data.count)))
      output.append(le32(UInt32(data.count)))
      output.append(le16(UInt16(nameBytes.count)))
      output.append(le16(0))
      output.append(nameBytes)
      try handle.write(contentsOf: output)
      try handle.write(contentsOf: data)
      written += output.count + data.count

      central.append(le32(0x0201_4B50))
      // Made by Unix (3) so unzip tools apply the folder/file permission bits below.
      central.append(le16(0x0314))
      central.append(le16(20))
      central.append(le16(0x0800))
      central.append(le16(0))
      central.append(le16(time))
      central.append(le16(day))
      central.append(le32(crc))
      central.append(le32(UInt32(data.count)))
      central.append(le32(UInt32(data.count)))
      central.append(le16(UInt16(nameBytes.count)))
      central.append(le16(0))
      central.append(le16(0))
      central.append(le16(0))
      central.append(le16(0))
      central.append(le32((isFolder ? 0o040755 : 0o100644) << 16 | (isFolder ? 0x10 : 0)))
      central.append(le32(offset))
      central.append(nameBytes)
    }
    guard written + central.count < 0xFFFF_FFFF else { throw Failure.tooLarge }
    let centralOffset = UInt32(written)
    var output = central
    output.append(le32(0x0605_4B50))
    output.append(le16(0))
    output.append(le16(0))
    output.append(le16(UInt16(entries.count)))
    output.append(le16(UInt16(entries.count)))
    output.append(le32(UInt32(central.count)))
    output.append(le32(centralOffset))
    output.append(le16(0))
    try handle.write(contentsOf: output)
  }

  static func crc32(_ data: Data) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
    return crc ^ 0xFFFF_FFFF
  }

  private static let table: [UInt32] = (0..<256).map { index in
    var value = UInt32(index)
    for _ in 0..<8 { value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    return value
  }

  /// Local time, two-second steps, as zip tools expect. Dates before 1980 clamp to 1980.
  static func dosDateTime(_ date: Date) -> (time: UInt16, date: UInt16) {
    let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    let year = max(0, (parts.year ?? 1980) - 1980)
    let time = (parts.hour ?? 0) << 11 | (parts.minute ?? 0) << 5 | (parts.second ?? 0) / 2
    let day = year << 9 | (parts.month ?? 1) << 5 | (parts.day ?? 1)
    return (UInt16(truncatingIfNeeded: time), UInt16(truncatingIfNeeded: day))
  }

  private static func le16(_ value: UInt16) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
  private static func le32(_ value: UInt32) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
}

import Foundation
import Testing
@testable import NovelCore

/// Serial export's zip: stored entries, NFC UTF-8 names with the UTF-8 flag (Windows reads Korean names), never overwriting.
struct ZipWriterTests {
  @Test func crcMatchesTheStandardCheckValue() {
    #expect(ZipWriter.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
    #expect(ZipWriter.crc32(Data()) == 0)
  }

  @Test func namesAreNFCWithTheUTF8Flag() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let body = folder.url.appending(path: "a.txt")
    try Data("본문".utf8).write(to: body)
    let zip = folder.url.appending(path: "out.zip")
    let decomposed = "연재".decomposedStringWithCanonicalMapping

    try ZipWriter.write([.init(path: decomposed, source: nil), .init(path: "\(decomposed)/본문.txt", source: body)], to: zip)

    let data = try Data(contentsOf: zip)
    #expect(Array(data.prefix(4)) == [0x50, 0x4B, 0x03, 0x04])
    #expect(data[6] == 0x00 && data[7] == 0x08, "bit 11: names are UTF-8")
    #expect(data.range(of: Data("연재/본문.txt".precomposedStringWithCanonicalMapping.utf8)) != nil)
    #expect(data.range(of: Data(decomposed.utf8)) == nil)
    #expect(data.range(of: Data("본문".utf8)) != nil, "stored, not compressed")
  }

  @Test func neverOverwritesAnExistingFile() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let zip = folder.url.appending(path: "out.zip")
    try Data("원래".utf8).write(to: zip)

    #expect(throws: (any Error).self) { try ZipWriter.write([.init(path: "a", source: nil)], to: zip) }
    #expect(try Data(contentsOf: zip) == Data("원래".utf8))
  }

  @Test func missingSourceFails() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    #expect(throws: ZipWriter.Failure.unreadable("x.png")) {
      try ZipWriter.write(
        [.init(path: "x.png", source: folder.url.appending(path: "없음.png"))], to: folder.url.appending(path: "o.zip"))
    }
  }

  #if os(macOS)
  /// The system unzip reads it back byte for byte.
  @Test func systemUnzipReadsItBack() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let picture = folder.url.appending(path: "p.bin")
    let bytes = Data((0..<5000).map { UInt8($0 % 251) })
    try bytes.write(to: picture)
    let zip = folder.url.appending(path: "out.zip")
    try ZipWriter.write(
      [.init(path: "연재_작품_1화", source: nil), .init(path: "연재_작품_1화/001화 만남", source: nil),
       .init(path: "연재_작품_1화/001화 만남/그림 1.png", source: picture)], to: zip)
    let out = folder.url.appending(path: "풀기")

    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/ditto")
    process.arguments = ["-x", "-k", zip.path(percentEncoded: false), out.path(percentEncoded: false)]
    try process.run()
    process.waitUntilExit()

    #expect(process.terminationStatus == 0)
    let extracted = out.appending(path: "연재_작품_1화/001화 만남/그림 1.png")
    #expect(try Data(contentsOf: extracted) == bytes)
  }
  #endif
}

import AppKit
import Foundation
import ImageIO
import NovelCore
import XCTest
@testable import NovelEditor

/// Serial export on disk (PLAN ch.19 #5, decisions 36·57): folders, `[그림 N]` bodies, HEIC → JPEG, zip, name clashes,
/// and the project left exactly as it was.
@MainActor
final class SerialExporterTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!
  private var destination: URL!

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/serial-export-\(UUID().uuidString)")
    destination = folder.appending(path: "내보낼 곳")
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "내 작품")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func work() throws -> URL {
    let url = folder.appending(path: "work-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  private func makePNG(_ url: URL) throws {
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    try rep.representation(using: .png, properties: [:])!.write(to: url)
  }

  nonisolated static func convert(_ source: URL, to target: URL, type: String) throws {
    guard let image = CGImageSourceCreateWithURL(source as CFURL, nil),
      let output = CGImageDestinationCreateWithURL(target as CFURL, type as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImageFromSource(output, image, 0, nil)
    guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
  }

  private func files(in url: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false)).filter { !$0.hasPrefix(".") }.sorted()
  }

  func testFolderExportWritesBodiesAndPicturesInOrder() throws {
    let png = try store.addImage(Data(), fileExtension: "png")
    try makePNG(store.layout.imageFile(named: png))
    let heicSource = store.layout.imageFile(named: "\(UUID().uuidString.lowercased()).heic")
    try Self.convert(store.layout.imageFile(named: png), to: heicSource, type: "public.heic")
    let heic = heicSource.lastPathComponent
    let before = try files(in: store.layout.imagesFolder)
    let text = "첫 줄\n![](../images/\(png))\n가운데\n![](../images/\(heic))\n![](../images/\(png))\n끝"
    let plan = SerialExport.plan(
      projectTitle: "내 작품", episodes: [.init(number: 12, title: "만남", text: text)], totalEpisodes: 20,
      existing: Set(try files(in: store.layout.imagesFolder)))

    let out = try SerialExporter.write(plan, layout: store.layout, to: destination, format: .folder, workFolder: work())

    XCTAssertEqual(out.lastPathComponent, "연재_내 작품_12화")
    let episode = out.appending(path: "012화 만남")
    XCTAssertEqual(try files(in: episode), ["그림 1.png", "그림 2.jpg", "그림 3.png", "본문.txt"])
    XCTAssertEqual(
      try String(contentsOf: episode.appending(path: "본문.txt"), encoding: .utf8),
      "첫 줄\n[그림 1]\n가운데\n[그림 2]\n[그림 3]\n끝")
    let jpeg = try Data(contentsOf: episode.appending(path: "그림 2.jpg"))
    XCTAssertEqual(Array(jpeg.prefix(2)), [0xFF, 0xD8], "HEIC becomes a real JPEG")
    XCTAssertEqual(try files(in: store.layout.imagesFolder), before, "the project is only read")
  }

  func testZipExportAndNameClashGetANumber() throws {
    let png = try store.addImage(Data(), fileExtension: "png")
    try makePNG(store.layout.imageFile(named: png))
    let plan = SerialExport.plan(
      projectTitle: "내 작품",
      episodes: [.init(number: 1, title: "가", text: "![](../images/\(png))"), .init(number: 2, title: "나", text: "글")],
      totalEpisodes: 2, existing: [png])

    let first = try SerialExporter.write(plan, layout: store.layout, to: destination, format: .zip, workFolder: work())
    let second = try SerialExporter.write(plan, layout: store.layout, to: destination, format: .zip, workFolder: work())

    XCTAssertEqual(first.lastPathComponent, "연재_내 작품_1-2화.zip")
    XCTAssertEqual(second.lastPathComponent, "연재_내 작품_1-2화 2.zip")
    let data = try Data(contentsOf: first)
    XCTAssertEqual(Array(data.prefix(2)), [0x50, 0x4B], "a zip file")
    XCTAssertEqual(try files(in: destination), ["연재_내 작품_1-2화 2.zip", "연재_내 작품_1-2화.zip"], "no work files left behind")

    let unzipped = folder.appending(path: "풀기")
    let ditto = Process()
    ditto.executableURL = URL(filePath: "/usr/bin/ditto")
    ditto.arguments = ["-x", "-k", first.path(percentEncoded: false), unzipped.path(percentEncoded: false)]
    try ditto.run()
    ditto.waitUntilExit()
    let root = unzipped.appending(path: "연재_내 작품_1-2화")
    XCTAssertEqual(try files(in: root), ["001화 가", "002화 나"])
    XCTAssertEqual(try files(in: root.appending(path: "001화 가")), ["그림 1.png", "본문.txt"])
    XCTAssertEqual(try String(contentsOf: root.appending(path: "002화 나/본문.txt"), encoding: .utf8), "글")
  }

  func testAPictureGoneMeanwhileStopsTheExportAndLeavesNothing() throws {
    let png = try store.addImage(Data([1]), fileExtension: "png")
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1, title: "가", text: "![](../images/\(png))")], totalEpisodes: 1,
      existing: [png])
    try FileManager.default.removeItem(at: store.layout.imageFile(named: png))

    XCTAssertThrowsError(try SerialExporter.write(plan, layout: store.layout, to: destination, format: .folder, workFolder: work()))
    XCTAssertEqual(try files(in: destination), [])
  }

  func testPlanFromTheModelUsesUnsavedTextAndTheRange() async throws {
    let model = ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      autosaveDelay: .milliseconds(20))
    let one = try await model.addEpisode()
    let two = try await model.addEpisode()
    _ = try await model.addEpisode()
    try store.writeEpisode("일", id: one)
    try store.writeEpisode("이", id: two)

    let plan = try await model.serialExportPlan(numbers: 2...3)

    XCTAssertEqual(plan.folders.map(\.body), ["이", ""])
    XCTAssertEqual(plan.rootName, "연재_내 작품_2-3화")
  }
}

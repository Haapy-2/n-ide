import AppKit
import ImageIO
import NovelCore
import XCTest
@testable import NovelEditor

/// Putting pictures into the manuscript (PLAN ch.19 #1·#3, 14-1 ③b): file first, then the line (G10), after composition (G9),
/// one undo unit that leaves the file (G2), formats other than PNG/JPEG/HEIC stored as PNG (G16), broken-box menu (G1·G4).
@MainActor
final class ImageInsertionTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!
  private var added: [ImageMeta] = []

  override func setUp() async throws {
    folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "build/tmp/image-insertion-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "작품")
    added = []
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func picture(_ type: NSBitmapImageRep.FileType, width: Int = 120, height: Int = 80) -> Data {
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.systemOrange.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: type, properties: [:])!
  }

  private func writeFile(_ name: String, _ data: Data) throws -> URL {
    let url = folder.appending(path: name)
    try data.write(to: url)
    return url
  }

  private func typeIdentifier(of url: URL) -> String? {
    CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceGetType($0) as String? }
  }

  private func makeEditor(_ text: String) -> (NSScrollView, ManuscriptTextView) {
    let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 1100, height: 700))
    let textView = ManuscriptTextView.make()
    scrollView.documentView = textView
    textView.setFrameSize(NSSize(width: 1100, height: 700))
    textView.project = store.layout
    textView.onImagesAdded = { [unowned self] in added += $0 }
    textView.replaceAllText(with: text)
    textView.layoutManager!.ensureLayout(for: textView.textContainer!)
    textView.episodeUndoManager.groupsByEvent = false
    return (scrollView, textView)
  }

  private func waitUntil(_ condition: () -> Bool, timeout: Duration = .seconds(3)) async {
    let end = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(10)) }
  }

  private func imageFiles() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: store.layout.imagesFolder.path(percentEncoded: false)))?.sorted() ?? []
  }

  // MARK: - Writing files

  func testPNGAndJPEGAreCopiedByteForByte() throws {
    for (type, ext) in [(NSBitmapImageRep.FileType.png, "png"), (.jpeg, "jpg")] {
      let data = picture(type)
      let imported = try ImageImporter.write(.file(writeFile("원본.\(ext)", data)), to: store)
      XCTAssertTrue(imported.fileName.hasSuffix(".\(ext)"))
      XCTAssertEqual(FileManager.default.contents(atPath: store.layout.imageFile(named: imported.fileName).path), data)
      XCTAssertEqual(imported.meta?.name, "원본")
      XCTAssertEqual(imported.meta?.id, ImageID(fileName: imported.fileName))
    }
  }

  func testGIFAndTIFFAreStoredAsPNG() throws {
    for (type, ext) in [(NSBitmapImageRep.FileType.gif, "gif"), (.tiff, "tiff")] {
      let imported = try ImageImporter.write(.file(writeFile("움짤.\(ext)", picture(type))), to: store)
      XCTAssertTrue(imported.fileName.hasSuffix(".png"), imported.fileName)
      XCTAssertEqual(typeIdentifier(of: store.layout.imageFile(named: imported.fileName)), "public.png")
    }
  }

  func testCopiedPictureDataIsNamedPlainly() throws {
    let imported = try ImageImporter.write(.data(picture(.tiff)), to: store)
    XCTAssertTrue(imported.fileName.hasSuffix(".png"))
    XCTAssertEqual(imported.meta?.name, "그림")
  }

  func testNonImageIsRefusedAndWritesNothing() throws {
    let url = try writeFile("메모.png", Data("그림 아님".utf8))
    XCTAssertThrowsError(try ImageImporter.write(.file(url), to: store))
    XCTAssertEqual(imageFiles(), [])
  }

  // MARK: - Pasteboard

  func testPasteboardFilesWinAndTextBlocksPictureData() throws {
    let pasteboard = NSPasteboard(name: .init("NovelEditorTests-\(UUID().uuidString)"))
    defer { pasteboard.releaseGlobally() }
    let png = try writeFile("a.png", picture(.png))
    let text = try writeFile("a.txt", Data("글".utf8))

    pasteboard.clearContents()
    pasteboard.writeObjects([png as NSURL])
    pasteboard.setData(picture(.tiff), forType: .tiff)
    guard case .file(let url)? = ImageImporter.sources(on: pasteboard)?.first else { return XCTFail("file expected") }
    XCTAssertEqual(url.lastPathComponent, "a.png")

    pasteboard.clearContents()
    pasteboard.writeObjects([text as NSURL])
    XCTAssertNil(ImageImporter.sources(on: pasteboard), "a non-image file pastes as text")

    pasteboard.clearContents()
    pasteboard.setData(picture(.tiff), forType: .tiff)
    guard case .data? = ImageImporter.sources(on: pasteboard)?.first else { return XCTFail("picture data expected") }

    pasteboard.clearContents()
    pasteboard.setString("복사한 글", forType: .string)
    pasteboard.setData(picture(.tiff), forType: .tiff)
    XCTAssertNil(ImageImporter.sources(on: pasteboard), "text with a rendered picture pastes as text")
  }

  // MARK: - Inserting

  func testInsertWritesTheFileThenTheLineAndOneUndoRemovesOnlyTheLine() async throws {
    let (_, textView) = makeEditor("앞문장뒷문장")
    textView.setSelectedRange(NSRange(location: 3, length: 0))
    textView.insertImages([.data(picture(.png))])
    await waitUntil { textView.string.contains("![](") }

    let files = imageFiles()
    XCTAssertEqual(files.count, 1)
    XCTAssertEqual(textView.string, "앞문장\n![](../images/\(files[0]))\n뒷문장")
    XCTAssertEqual(textView.selectedRange().location, ("앞문장\n![](../images/\(files[0]))" as NSString).length)
    XCTAssertEqual(added.map(\.id), [ImageID(fileName: files[0])])
    XCTAssertEqual(textView.manuscriptLayout!.imageLines.entries.count, 1)

    XCTAssertEqual(textView.episodeUndoManager.undoActionName, "그림 넣기")
    textView.undo(nil)
    XCTAssertEqual(textView.string, "앞문장뒷문장")
    XCTAssertEqual(imageFiles(), files, "undo leaves the file (G2)")
    textView.redo(nil)
    XCTAssertEqual(textView.string, "앞문장\n![](../images/\(files[0]))\n뒷문장")
  }

  func testSeveralPicturesGoInAsOneUndoUnit() async throws {
    let (_, textView) = makeEditor("첫 줄\n")
    textView.setSelectedRange(NSRange(location: 4, length: 0))
    textView.insertImages([.data(picture(.png)), .data(picture(.jpeg))])
    await waitUntil { textView.manuscriptLayout!.imageLines.entries.count == 2 }
    XCTAssertEqual(textView.manuscriptLayout!.imageLines.entries.count, 2)
    textView.undo(nil)
    XCTAssertEqual(textView.string, "첫 줄\n")
  }

  private func inWindow(_ scrollView: NSScrollView) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = scrollView
    return window
  }

  func testLineWaitsForCompositionToEnd() async throws {
    let (scrollView, textView) = makeEditor("문장")
    let window = inWindow(scrollView)
    defer { window.close() }
    textView.setSelectedRange(NSRange(location: 2, length: 0))
    textView.insertImages([.data(picture(.png))])
    // The test editor turns off per-event undo groups, and composition records undo; outside a group that throws.
    textView.episodeUndoManager.beginUndoGrouping()
    textView.setMarkedText("ㅎ", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    await waitUntil { !self.imageFiles().isEmpty }
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertTrue(textView.hasMarkedText())
    XCTAssertEqual(textView.string, "문장ㅎ", "no edit while composing")
    textView.unmarkText()
    textView.episodeUndoManager.endUndoGrouping()
    await waitUntil { textView.string.contains("![](") }
    XCTAssertEqual(textView.string, "문장ㅎ\n![](../images/\(imageFiles()[0]))")
  }

  func testClosingTheWindowMidCompositionReleasesTheEditor() async throws {
    weak var released: ManuscriptTextView?
    var window: NSWindow?
    do {
      let (scrollView, textView) = makeEditor("문장")
      window = inWindow(scrollView)
      released = textView
      textView.insertImages([.data(picture(.png))])
      textView.episodeUndoManager.beginUndoGrouping()
      textView.setMarkedText("ㅎ", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
      textView.episodeUndoManager.endUndoGrouping()
    }
    await waitUntil { !self.added.isEmpty }
    window?.contentView = nil
    window?.close()
    window = nil
    await waitUntil { released == nil }
    XCTAssertNil(released, "the wait stops once the editor has no window")
    XCTAssertEqual(imageFiles().count, 1, "the file stays")
  }

  func testEpisodeSwitchMeanwhileKeepsTheFileButAddsNoLine() async throws {
    let (_, textView) = makeEditor("1화 본문")
    textView.insertImages([.data(picture(.png))])
    textView.replaceAllText(with: "2화 본문")
    await waitUntil { !self.added.isEmpty }
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertEqual(textView.string, "2화 본문")
    XCTAssertEqual(imageFiles().count, 1)
    XCTAssertEqual(added.count, 1, "the name is kept so the file shows as an unused picture")
  }

  func testUnreadableFileShowsANoticeAndChangesNothing() async throws {
    let (_, textView) = makeEditor("문장")
    var notices: [String] = []
    textView.onNotice = { notices.append($0) }
    textView.insertImages([.file(try writeFile("깨짐.png", Data([1, 2, 3])))])
    await waitUntil { !notices.isEmpty }
    XCTAssertEqual(textView.string, "문장")
    XCTAssertTrue(notices.first?.contains("읽지 못해") == true, notices.description)
  }

  // MARK: - Broken box

  private func center(of entry: ImageLineIndex.Entry, in textView: ManuscriptTextView) -> NSPoint {
    let rect = textView.manuscriptLayout!.imageRect(for: entry)
    return NSPoint(x: rect.midX + textView.textContainerOrigin.x, y: rect.midY + textView.textContainerOrigin.y)
  }

  func testBrokenBoxOffersReplacementAndShownPictureDoesNot() throws {
    let name = try store.addImage(picture(.png), fileExtension: "png")
    let (_, textView) = makeEditor("![](../images/없음.png)\n문장\n![](../images/\(name))")
    let entries = textView.manuscriptLayout!.imageLines.entries
    XCTAssertEqual(textView.brokenImageMenuItems(at: center(of: entries[0], in: textView)).map(\.title), ["다른 그림으로 바꾸기…"])
    XCTAssertEqual(textView.brokenImageMenuItems(at: center(of: entries[1], in: textView)), [])
  }

  func testShownPictureOffersCropAndOnlyThatLineGetsTheCopy() throws {
    let name = try store.addImage(picture(.png), fileExtension: "png")
    let (_, textView) = makeEditor("![](../images/\(name))\n문장\n![](../images/\(name))\n![](../images/없음.png)")
    let entries = textView.manuscriptLayout!.imageLines.entries
    XCTAssertEqual(textView.editImageMenuItems(at: center(of: entries[2], in: textView)), [], "a broken box can't be cropped")
    let items = textView.editImageMenuItems(at: center(of: entries[1], in: textView))
    XCTAssertEqual(items.map(\.title), ["자르기·돌리기…"])

    var asked: (String, (String) -> Void)?
    textView.onEditImage = { asked = ($0, $1) }
    NSApp.sendAction(items[0].action!, to: items[0].target, from: items[0])
    let (fileName, place) = try XCTUnwrap(asked)
    XCTAssertEqual(fileName, name)
    place("새.png")
    XCTAssertEqual(
      textView.string, "![](../images/\(name))\n문장\n![](../images/새.png)\n![](../images/없음.png)", "only the clicked line")
    XCTAssertEqual(textView.episodeUndoManager.undoActionName, "자르기·돌리기")
    textView.undo(nil)
    XCTAssertEqual(textView.string, "![](../images/\(name))\n문장\n![](../images/\(name))\n![](../images/없음.png)")
  }

  func testCropCopyIsNotPlacedWhenTheLineChangedMeanwhile() throws {
    let name = try store.addImage(picture(.png), fileExtension: "png")
    let (_, textView) = makeEditor("앞\n![](../images/\(name))")
    let entry = textView.manuscriptLayout!.imageLines.entries[0]
    let items = textView.editImageMenuItems(at: center(of: entry, in: textView))
    var place: ((String) -> Void)?
    var notices: [String] = []
    textView.onEditImage = { place = $1 }
    textView.onNotice = { notices.append($0) }
    NSApp.sendAction(items[0].action!, to: items[0].target, from: items[0])
    textView.replaceAllText(with: "앞에 글을 더 씀\n![](../images/\(name))")
    try XCTUnwrap(place)("새.png")
    XCTAssertFalse(textView.string.contains("새.png"))
  }

  func testOutsidePictureCanBeCopiedIntoTheProjectAndUndone() async throws {
    let outside = try writeFile("바탕화면그림.png", picture(.png))
    let line = "![](\(outside.path))"
    let (_, textView) = makeEditor("앞\n\(line)\n뒤")
    let entry = textView.manuscriptLayout!.imageLines.entries[0]
    let items = textView.brokenImageMenuItems(at: center(of: entry, in: textView))
    XCTAssertEqual(items.map(\.title), ["다른 그림으로 바꾸기…", "작품에 넣기"])
    NSApp.sendAction(items[1].action!, to: items[1].target, from: items[1])
    await waitUntil { !textView.string.contains(outside.path) }

    let files = imageFiles()
    XCTAssertEqual(files.count, 1)
    XCTAssertEqual(textView.string, "앞\n![](../images/\(files[0]))\n뒤")
    XCTAssertEqual(added.first?.name, "바탕화면그림")
    XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path), "the outside file is copied, not moved")
    textView.undo(nil)
    XCTAssertEqual(textView.string, "앞\n\(line)\n뒤")
  }

  func testWebPictureIsNeverDownloaded() {
    let (_, textView) = makeEditor("![](https://example.com/a.png)")
    let entry = textView.manuscriptLayout!.imageLines.entries[0]
    XCTAssertEqual(textView.brokenImageMenuItems(at: center(of: entry, in: textView)).map(\.title), ["다른 그림으로 바꾸기…"])
  }

  // MARK: - Right-click and drop

  private func rightClick(at point: NSPoint, in textView: ManuscriptTextView) -> NSEvent {
    NSEvent.mouseEvent(
      with: .rightMouseDown, location: textView.convert(point, to: nil), modifierFlags: [], timestamp: 0,
      windowNumber: textView.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
  }

  func testRepeatedRightClicksDoNotPileUpItems() throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let (scrollView, textView) = makeEditor("![](../images/없음.png)\n문장")
    window.contentView = scrollView
    textView.layoutManager!.ensureLayout(for: textView.textContainer!)
    let box = center(of: textView.manuscriptLayout!.imageLines.entries[0], in: textView)
    for _ in 0..<3 { _ = textView.menu(for: rightClick(at: box, in: textView)) }
    let menu = textView.menu(for: rightClick(at: box, in: textView))!
    XCTAssertEqual(menu.items.filter { $0.title == "다른 그림으로 바꾸기…" }.count, 1)
    let text = textView.menu(for: rightClick(at: NSPoint(x: textView.textContainerOrigin.x + 10, y: textView.bounds.maxY - 5), in: textView))!
    XCTAssertFalse(text.items.contains { $0.title == "다른 그림으로 바꾸기…" }, "plain text gets the plain menu")
  }

  func testDroppedPictureIsAcceptedAndGoesInAtTheDropPoint() async throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let (scrollView, textView) = makeEditor("첫 줄\n둘째 줄")
    window.contentView = scrollView
    textView.layoutManager!.ensureLayout(for: textView.textContainer!)
    let pasteboard = NSPasteboard(name: .init("NovelEditorTests-\(UUID().uuidString)"))
    defer { pasteboard.releaseGlobally() }

    for content in ["file", "data"] {
      pasteboard.clearContents()
      if content == "file" {
        pasteboard.writeObjects([try writeFile("끌기.gif", picture(.gif)) as NSURL])
      } else {
        pasteboard.setData(picture(.tiff), forType: .tiff)
      }
      let lineEnd = textView.layoutManager!.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
      let point = textView.convert(NSPoint(x: textView.bounds.maxX - 40, y: lineEnd.midY + textView.textContainerOrigin.y), to: nil)
      let info = FakeDrag(pasteboard: pasteboard, location: point, window: window)
      XCTAssertNotEqual(textView.draggingEntered(info), [], content)
      XCTAssertNotEqual(textView.draggingUpdated(info), [], content)
      XCTAssertTrue(textView.performDragOperation(info), content)
      textView.concludeDragOperation(info)
      let before = textView.manuscriptLayout!.imageLines.entries.count
      await waitUntil { textView.manuscriptLayout!.imageLines.entries.count > before }
    }
    let lines = textView.string.components(separatedBy: "\n")
    XCTAssertEqual(lines.first, "첫 줄", "dropped at the end of the first line, so the line stays whole")
    XCTAssertEqual(lines.last, "둘째 줄")
    XCTAssertEqual(textView.manuscriptLayout!.imageLines.entries.count, 2)
    XCTAssertTrue(imageFiles().allSatisfy { $0.hasSuffix(".png") }, "GIF and TIFF are stored as PNG")
  }

  // MARK: - Pictures already in the project (picture panel, ③-1b)

  func testPicturePanelDragAddsOnlyALineToTheSameFile() async throws {
    let existing = try store.addImage(picture(.png), fileExtension: "png")
    let pasteboard = NSPasteboard(name: .init("NovelEditorTests-\(UUID().uuidString)"))
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    pasteboard.setString("![](../images/\(existing))", forType: .string)
    guard case .projectFile(let name)? = ImageImporter.projectPicture(on: pasteboard) else {
      return XCTFail("panel picture expected")
    }
    XCTAssertEqual(name, existing)
    pasteboard.clearContents()
    pasteboard.setString("앞 ![](../images/\(existing))", forType: .string)
    XCTAssertNil(ImageImporter.projectPicture(on: pasteboard), "a picture mid-sentence stays text")
    pasteboard.clearContents()
    pasteboard.setString("![](/Users/me/밖.png)", forType: .string)
    XCTAssertNil(ImageImporter.projectPicture(on: pasteboard), "outside paths are not project pictures")

    let (_, textView) = makeEditor("첫 줄")
    textView.setSelectedRange(NSRange(location: 4, length: 0))
    textView.insertImages([.projectFile(existing)])
    await waitUntil { textView.string.contains("![](") }
    XCTAssertEqual(textView.string, "첫 줄\n![](../images/\(existing))")
    XCTAssertEqual(imageFiles(), [existing], "nothing is copied")
    XCTAssertTrue(added.isEmpty, "its name is already known, so project.json isn't touched")
  }

  func testFinderFileAlreadyInImagesIsNotCopiedAgain() throws {
    let existing = try store.addImage(picture(.png), fileExtension: "png")
    let imported = try ImageImporter.write(.file(store.layout.imageFile(named: existing)), to: store)
    XCTAssertEqual(imported.fileName, existing)
    XCTAssertNil(imported.meta)
    XCTAssertEqual(imageFiles(), [existing])
  }

  /// A file the writer put in `images/` themselves keeps names like `스크린샷 … 3.12.45.png`. Its line must still be a picture,
  /// from the panel drag and from Finder, not markdown text.
  func testWriterNamedPictureGoesInAsAPictureLine() async throws {
    let name = "스크린샷 2026-11-29 오후 3.12.45 (1).png"
    try FileManager.default.createDirectory(at: store.layout.imagesFolder, withIntermediateDirectories: true)
    try picture(.png).write(to: store.layout.imageFile(named: name))
    let pasteboard = NSPasteboard(name: .init("NovelEditorTests-\(UUID().uuidString)"))
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    pasteboard.setString(ImageLine.markdown(fileName: name), forType: .string)
    guard case .projectFile(let dragged)? = ImageImporter.projectPicture(on: pasteboard) else {
      return XCTFail("panel picture expected")
    }
    XCTAssertEqual(dragged, name)

    let (_, textView) = makeEditor("첫 줄")
    textView.setSelectedRange(NSRange(location: 4, length: 0))
    textView.insertImages([.projectFile(name)])
    await waitUntil { textView.manuscriptLayout!.imageLines.entries.count == 1 }
    textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
    textView.insertImages([.file(store.layout.imageFile(named: name))])
    await waitUntil { textView.manuscriptLayout!.imageLines.entries.count == 2 }
    let sources = textView.manuscriptLayout!.imageLines.entries.map(\.line.source)
    XCTAssertEqual(sources, [.project(fileName: name), .project(fileName: name)])
    XCTAssertEqual(imageFiles(), [name], "nothing is copied")
  }

  func testPanelSourceWithAPathIsRefused() {
    XCTAssertThrowsError(try ImageImporter.write(.projectFile("../밖.png"), to: store))
    XCTAssertThrowsError(try ImageImporter.write(.projectFile("하위/그림.png"), to: store))
    XCTAssertTrue(imageFiles().isEmpty)
  }

  /// A panel row dragged from another project's window names a file this project doesn't have: no broken line goes in.
  func testPanelPictureFromAnotherProjectIsRefused() {
    let name = "\(UUID().uuidString).png"
    XCTAssertThrowsError(try ImageImporter.write(.projectFile(name), to: store)) { error in
      guard case ImageImporter.Failure.notInProject = error else { return XCTFail("\(error)") }
    }
    let notice = ImageImporter.failureNotice([.failure(.notInProject)])
    XCTAssertEqual(notice, "그림을 넣지 않았어요. 이 작품에 없는 그림이에요. 다른 작품의 그림은 Finder에서 끌어 와 주세요.")
  }
}

/// Minimal drag for driving the text view's drop methods without a real drag session.
@MainActor
private final class FakeDrag: NSObject, @preconcurrency NSDraggingInfo {
  let draggingPasteboard: NSPasteboard
  let draggingLocation: NSPoint
  let draggingDestinationWindow: NSWindow?
  init(pasteboard: NSPasteboard, location: NSPoint, window: NSWindow) {
    draggingPasteboard = pasteboard
    draggingLocation = location
    draggingDestinationWindow = window
  }
  var draggingSourceOperationMask: NSDragOperation { [.copy, .generic, .link] }
  var draggedImageLocation: NSPoint { draggingLocation }
  var draggedImage: NSImage? { nil }
  var draggingSource: Any? { nil }
  var draggingSequenceNumber: Int { 1 }
  var draggingFormation: NSDraggingFormation = .default
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  var springLoadingHighlight: NSSpringLoadingHighlight { .none }
  func slideDraggedImage(to screenPoint: NSPoint) {}
  func enumerateDraggingItems(
    options enumOpts: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes classArray: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
  func resetSpringLoading() {}
}

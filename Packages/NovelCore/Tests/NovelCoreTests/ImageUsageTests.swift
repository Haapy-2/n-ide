import Foundation
import Testing
@testable import NovelCore

struct ImageUsageTests {
  private let a = "11111111-1111-1111-1111-111111111111.png"
  private let b = "22222222-2222-2222-2222-222222222222.jpg"
  private let c = "33333333-3333-3333-3333-333333333333.png"

  private func uses(_ text: String) -> [ImageUsage.Occurrence] { ImageUsage.occurrences(in: text) }

  // MARK: - Lines in one body

  @Test func occurrencesKeepOnlyProjectPicturesTopToBottom() {
    let text = "첫 줄\n![](../images/\(b))\n본문 ![](../images/\(a)) 중간\n![](/Users/me/x.png)\n  ![](images/\(a))\n"
    let found = uses(text)
    #expect(found.map(\.fileName) == [b, a])
    #expect(found[1].line == "  ![](images/\(a))")
    #expect((text as NSString).substring(with: found[0].range) == "![](../images/\(b))")
  }

  @Test func bodyWithoutImageMarkHasNoOccurrences() {
    #expect(uses("그냥 글만 있는 회차\n두 번째 줄").isEmpty)
    #expect(uses("").isEmpty)
  }

  @Test func liveIndexGivesTheSameOccurrencesAsTheText() {
    let text = "가\n![](../images/\(a))\n나\n![](../images/\(c))" as NSString
    var index = ImageLineIndex()
    index.rebuild(text)
    #expect(ImageUsage.occurrences(in: index, text: text) == uses(text as String))
  }

  // MARK: - Used-in label

  @Test func usageLabelShowsFirstEpisodeAndHowManyOthers() {
    #expect(ImageUsage.label(episodeNumbers: []) == "—")
    #expect(ImageUsage.label(episodeNumbers: [2]) == "2화")
    #expect(ImageUsage.label(episodeNumbers: [3, 7]) == "3화 외 1")
    #expect(ImageUsage.label(episodeNumbers: [1, 4, 9]) == "1화 외 2")
  }

  // MARK: - Rows

  @Test func rowsFollowFirstAppearanceThenUnusedByName() {
    let one = EpisodeID.make(), two = EpisodeID.make(), three = EpisodeID.make()
    let unusedLater = "44444444-4444-4444-4444-444444444444.png"
    let rows = ImageUsage.rows(
      episodes: [one, two, three],
      uses: [
        one: uses("![](../images/\(b))"),
        two: uses("![](../images/\(a))\n가\n![](../images/\(b))"),
        three: uses("![](../images/\(a))"),
      ],
      files: [.init(fileName: a), .init(fileName: b), .init(fileName: c), .init(fileName: unusedLater)],
      names: [
        ImageMeta(id: ImageID(fileName: a), name: "지도"), ImageMeta(id: ImageID(fileName: b), name: "표지"),
        ImageMeta(id: ImageID(fileName: c), name: "하"), ImageMeta(id: ImageID(fileName: unusedLater), name: "가"),
      ])
    #expect(rows.map(\.name) == ["표지", "지도", "가", "하"])
    #expect(rows.map(\.usageLabel) == ["1화 외 1", "2화 외 1", "—", "—"])
    #expect(rows[0].firstUse?.episodeID == one)
    #expect(rows[1].firstUse?.episodeID == two)
    #expect(rows[2].firstUse == nil)
  }

  @Test func sameEpisodeTwiceCountsOnce() {
    let one = EpisodeID.make()
    let rows = ImageUsage.rows(
      episodes: [one], uses: [one: uses("![](../images/\(a))\n![](../images/\(a))")],
      files: [.init(fileName: a)], names: [])
    #expect(rows.first?.episodeNumbers == [1])
  }

  @Test func episodeOrderDecidesNumbersAndTrashedEpisodesDontCount() {
    let one = EpisodeID.make(), two = EpisodeID.make(), gone = EpisodeID.make()
    let rows = ImageUsage.rows(
      episodes: [two, one],
      uses: [one: uses("![](../images/\(a))"), two: uses("![](../images/\(b))"), gone: uses("![](../images/\(c))")],
      files: [.init(fileName: a), .init(fileName: b), .init(fileName: c)], names: [])
    #expect(rows.map(\.fileName) == [b, a, c])
    #expect(rows.map(\.usageLabel) == ["1화", "2화", "—"])
  }

  @Test func lineWithoutFileIsMissingAndNameWithoutFileOrLineIsHidden() {
    let one = EpisodeID.make()
    let rows = ImageUsage.rows(
      episodes: [one], uses: [one: uses("![](../images/\(a))")], files: [],
      names: [ImageMeta(id: ImageID(fileName: a), name: "지도"), ImageMeta(id: ImageID(fileName: b), name: "표지")])
    #expect(rows.count == 1)
    #expect(rows[0].name == "지도")
    #expect(rows[0].isMissing)
    #expect(!rows[0].isRecovered)
  }

  /// The default disk ignores case, so the editor shows `cat.png` for a `Cat.PNG` line: the panel must not call it missing or unused.
  @Test func lineMatchesItsFileIgnoringCase() {
    let one = EpisodeID.make()
    let rows = ImageUsage.rows(
      episodes: [one], uses: [one: uses("![](../images/Cat.PNG)")], files: [.init(fileName: "cat.png")], names: [])
    #expect(rows.map(\.fileName) == ["Cat.PNG"])
    #expect(rows.map(\.isMissing) == [false])
  }

  @Test func fileNotInProjectJSONIsRecoveredWithAReadableName() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Seoul"))
    let added = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
    let rows = ImageUsage.rows(
      episodes: [], uses: [:],
      files: [.init(fileName: "고양이 사진.png"), .init(fileName: a, added: added), .init(fileName: c)],
      names: [], calendar: calendar)
    #expect(rows.allSatisfy { $0.isRecovered })
    #expect(Set(rows.map(\.name)) == ["고양이 사진", "그림 11월 29일", "그림"])
  }

  @Test func displayNamePrefersProjectJSONThenThePanelFallback() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Seoul"))
    let added = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
    let names = [ImageMeta(id: ImageID(fileName: a), name: "지도")]
    #expect(ImageUsage.displayName(fileName: a, names: names, added: added, calendar: calendar) == "지도")
    #expect(ImageUsage.displayName(fileName: c, names: names, added: added, calendar: calendar) == "그림 11월 29일")
    #expect(ImageUsage.displayName(fileName: c, names: names, added: nil, calendar: calendar) == "그림")
    #expect(ImageUsage.displayName(fileName: "고양이.png", names: [], added: nil) == "고양이")
  }

  // MARK: - Folder listing

  @Test func imageFilesListsOnlyRegularVisibleFiles() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "작품")
    #expect(store.imageFiles().isEmpty)
    let name = try store.addImage(Data([1, 2, 3]), fileExtension: "png")
    let images = store.layout.imagesFolder
    try Data().write(to: images.appending(path: ".DS_Store"))
    try FileManager.default.createDirectory(at: images.appending(path: "폴더"), withIntermediateDirectories: true)
    #expect(store.imageFiles().map(\.fileName) == [name])
  }
}

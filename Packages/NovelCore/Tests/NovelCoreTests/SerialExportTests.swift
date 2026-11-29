import Foundation
import Testing
@testable import NovelCore

/// Serial export plan (PLAN ch.19 #5, decisions 36·57): `[그림 N]` bodies, picture names, folder names, missing pictures.
struct SerialExportTests {
  private let a = "11111111-1111-1111-1111-111111111111.png"
  private let b = "22222222-2222-2222-2222-222222222222.heic"
  private let gone = "33333333-3333-3333-3333-333333333333.jpg"

  private func line(_ name: String) -> String { "![](../images/\(name))" }

  @Test func picturesAreNumberedInOrderAndTheSamePictureTwiceCountsTwice() {
    let text = "첫 문단\n\(line(a))\n둘째\n  \(line(b))\n\(line(a))\n끝"
    let plan = SerialExport.plan(
      projectTitle: "내 작품", episodes: [.init(number: 12, title: "만남", text: text)], totalEpisodes: 40,
      existing: [a, b])

    let folder = plan.folders[0]
    #expect(folder.name == "012화 만남")
    #expect(folder.body == "첫 문단\n[그림 1]\n둘째\n[그림 2]\n[그림 3]\n끝")
    #expect(folder.pictures.map(\.fileName) == ["그림 1.png", "그림 2.jpg", "그림 3.png"])
    #expect(folder.pictures.map(\.source) == [a, b, a])
    #expect(folder.pictures.map(\.convertsToJPEG) == [false, true, false])
    #expect(plan.missing.isEmpty)
  }

  @Test func numbersStartAgainInEachEpisode() {
    let plan = SerialExport.plan(
      projectTitle: "x",
      episodes: [.init(number: 1, title: "가", text: line(a)), .init(number: 2, title: "나", text: "글\n\(line(a))")],
      totalEpisodes: 2, existing: [a])
    #expect(plan.folders.map(\.body) == ["[그림 1]", "글\n[그림 1]"])
    #expect(plan.folders.map(\.name) == ["001화 가", "002화 나"])
  }

  @Test func missingPictureKeepsItsNumberAndIsListed() {
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 3, title: "t", text: "\(line(a))\n\(line(gone))\n\(line(a))")],
      totalEpisodes: 3, existing: [a])
    #expect(plan.folders[0].body == "[그림 1]\n[그림 2]\n[그림 3]")
    #expect(plan.folders[0].pictures.map(\.fileName) == ["그림 1.png", "그림 3.png"])
    #expect(plan.missing.map(\.label) == ["3화 그림 2"])
  }

  @Test func textThatOnlyLooksLikeAPictureStaysText() {
    let text = "본문 \(line(a)) 중간\n![설명](../images/\(a))"
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1, title: "", text: text)], totalEpisodes: 1, existing: [a])
    #expect(plan.folders[0].body == text)
    #expect(plan.folders[0].pictures.isEmpty)
    #expect(plan.folders[0].name == "001화")
  }

  /// Lines pointing outside the project show as pictures in the editor, so they get a number and are listed, never left as markdown.
  @Test func outsideLinesAreNumberedAndListed() {
    let text = "\(line(a))\n![](https://x.com/y.png)\n![](/Users/me/z.png)\n\(line(a))"
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 2, title: "", text: text)], totalEpisodes: 2, existing: [a])
    #expect(plan.folders[0].body == "[그림 1]\n[그림 2]\n[그림 3]\n[그림 4]")
    #expect(plan.folders[0].pictures.map(\.fileName) == ["그림 1.png", "그림 4.png"])
    #expect(plan.missing.map(\.label) == ["2화 그림 2 (작품 밖 그림)", "2화 그림 3 (작품 밖 그림)"])
    #expect(plan.missing.map(\.source) == ["https://x.com/y.png", "/Users/me/z.png"])
  }

  /// The default disk ignores case: a `Cat.PNG` line shows `cat.png`, so that file is exported rather than called missing.
  @Test func lineFindsItsFileIgnoringCase() {
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1, title: "", text: "![](../images/Cat.PNG)")], totalEpisodes: 1,
      existing: ["cat.png"])
    #expect(plan.folders[0].pictures.map(\.source) == ["cat.png"])
    #expect(plan.missing.isEmpty)
  }

  /// The disk allows 255 bytes per name, and one emoji can be 25: names are capped by bytes as well as characters.
  @Test func namesFitTheDiskLimitEvenWithEmoji() {
    let title = String(repeating: "👨‍👩‍👧‍👦", count: 80)
    #expect(SerialExport.folderName(number: 1, title: title, width: 5).utf8.count <= 255)
    #expect(SerialExport.folderName(number: 1, title: String(repeating: "가", count: 200), width: 5).utf8.count <= 255)
    let root = SerialExport.rootName(projectTitle: String(repeating: "❤️", count: 60), numbers: [9998, 9999])
    #expect(SerialExport.uniqueName(root, pathExtension: "zip", taken: [root + ".zip"]).utf8.count <= 255)
    #expect(SerialExport.folderName(number: 1, title: "👨‍👩‍👧‍👦 가족", width: 3) == "001화 👨‍👩‍👧‍👦 가족")
  }

  @Test func rootNameShowsTheRange() {
    #expect(SerialExport.rootName(projectTitle: "내 작품", numbers: [12, 13, 14]) == "연재_내 작품_12-14화")
    #expect(SerialExport.rootName(projectTitle: "내 작품", numbers: [5]) == "연재_내 작품_5화")
    #expect(SerialExport.rootName(projectTitle: "a/b", numbers: [1, 2]) == "연재_a b_1-2화")
  }

  @Test func numberWidthGrowsPastNineHundredNinetyNine() {
    #expect(SerialExport.folderName(number: 7, title: "t", width: 4) == "0007화 t")
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1000, title: "t", text: "")], totalEpisodes: 1200, existing: [])
    #expect(plan.folders[0].name == "1000화 t")
  }

  @Test func unsafeCharactersLeaveNames() {
    #expect(SerialExport.safeName("..숨김: 제목/부제?*\n둘째 줄.", limit: 80) == "숨김 제목 부제 둘째 줄")
    #expect(SerialExport.safeName(String(repeating: "가", count: 200), limit: 80).count == 80)
    #expect(SerialExport.safeName("   ", limit: 80).isEmpty)
  }

  @Test func windowsLineEndingsBecomeLF() {
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1, title: "t", text: "가\r\n나")], totalEpisodes: 1, existing: [])
    #expect(plan.folders[0].body == "가\n나")
  }

  @Test func uniqueNameAddsANumberBeforeTheExtension() {
    #expect(SerialExport.uniqueName("연재_x_1화", taken: []) == "연재_x_1화")
    #expect(SerialExport.uniqueName("연재_x_1화", taken: ["연재_x_1화", "연재_x_1화 2"]) == "연재_x_1화 3")
    #expect(SerialExport.uniqueName("연재_x_1화", pathExtension: "zip", taken: ["연재_x_1화.zip"]) == "연재_x_1화 2.zip")
  }

  @Test func pictureWithoutExtensionGetsNoTrailingDot() {
    let plan = SerialExport.plan(
      projectTitle: "x", episodes: [.init(number: 1, title: "t", text: "![](images/지도)")], totalEpisodes: 1,
      existing: ["지도"])
    #expect(plan.folders[0].pictures.map(\.fileName) == ["그림 1"])
  }

  @Test func aTitleThatOnlyRepeatsTheNumberIsLeftOut() {
    #expect(SerialExport.folderName(number: 1, title: "1화", width: 3) == "001화")
    #expect(SerialExport.folderName(number: 1, title: "1화 만남", width: 3) == "001화 1화 만남")
    #expect(SerialExport.extraTitle(number: 2, title: " 2화 ") == nil)
    #expect(SerialExport.extraTitle(number: 2, title: "3화") == "3화")
  }
}

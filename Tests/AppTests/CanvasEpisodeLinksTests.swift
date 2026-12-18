import NovelCore
import XCTest

@testable import NovelEditor

/// How a card shows its episode links (decision 40, 91).
@MainActor
final class CanvasEpisodeLinksTests: XCTestCase {
  private let episodes = [
    EpisodeMeta(title: "귀환", goal: 0), EpisodeMeta(title: "열쇠", goal: 0), EpisodeMeta(title: "", goal: 0),
  ]

  private func card(_ ids: [EpisodeID]) -> CanvasObject {
    var card = CanvasObject(kind: .card)
    card.episodes = ids
    return card
  }

  func testOneLinkShowsTheTitleSeveralShowNumbersInEpisodeOrder() {
    let links = CanvasEpisodeLinks(episodes)
    XCTAssertEqual(links.labels(of: card([episodes[1].id])), ["2화 열쇠"])
    XCTAssertEqual(links.labels(of: card([episodes[2].id, episodes[0].id])), ["1화", "3화"])
  }

  func testLinksToGoneEpisodesAndTextBoxesAreNotShown() {
    let links = CanvasEpisodeLinks(Array(episodes.prefix(2)))
    XCTAssertEqual(links.labels(of: card([episodes[2].id])), [])
    var box = CanvasObject(kind: .textBox)
    box.episodes = [episodes[0].id]
    XCTAssertEqual(links.labels(of: box), [])
  }

  func testLabelsThatDoNotFitBecomeACount() {
    let narrow = CGRect(x: 0, y: 0, width: 120, height: 80)
    let labels = (1...20).map { "\($0)화" }
    let layout = CanvasObjectLayer.linkLayout(labels, in: narrow)
    XCTAssertFalse(layout.rects.isEmpty)
    XCTAssertEqual(layout.more?.text, "외 \(labels.count - layout.rects.count)")
    XCTAssertLessThanOrEqual(layout.more?.rect.maxX ?? .infinity, narrow.width - CanvasObjectLayer.cardPadding.right + 0.5)
  }

  func testALoneLongLabelIsCutToTheCardWidth() {
    let narrow = CGRect(x: 0, y: 0, width: 120, height: 80)
    let layout = CanvasObjectLayer.linkLayout(["1화 아주 길고 긴 회차 제목이 카드 폭을 넘어요"], in: narrow)
    XCTAssertEqual(layout.rects.count, 1)
    XCTAssertNil(layout.more)
    XCTAssertLessThanOrEqual(layout.rects[0].maxX, narrow.width - CanvasObjectLayer.cardPadding.right + 0.5)
  }
}

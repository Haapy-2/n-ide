import Testing
@testable import NovelCore

struct ProjectFormatTests {
  @Test func packageExtensionIsNovel() {
    #expect(ProjectFormat.packageExtension == "novel")
  }

  /// 3: materials and plot trees. When bumping, also check the tests reading old formats (EpisodeGroupingTests, DocumentTreeTests).
  @Test func schemaVersionIsThree() {
    #expect(ProjectFormat.currentSchemaVersion == 3)
  }
}

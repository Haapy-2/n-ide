import Foundation
import Observation

/// Projects whose writing window is open, keyed by the window value (`ProjectLauncher.windowValue`).
/// The design window reads its project from here and closes itself once the project leaves (PLAN ch.20 #0, W4),
/// so it never holds a project whose writing window is gone, including one restored at launch without its writing window.
@MainActor
@Observable
final class OpenProjects {
  static let shared = OpenProjects()

  private(set) var models: [URL: ProjectModel] = [:]

  func open(_ model: ProjectModel, at url: URL) {
    if models[url] !== model { models[url] = model }
  }

  /// Only removes `model` itself: a late close of an old window must not drop a newer window of the same folder.
  func close(_ model: ProjectModel, at url: URL) {
    if models[url] === model { models[url] = nil }
  }

  func model(at url: URL) -> ProjectModel? { models[url] }
}

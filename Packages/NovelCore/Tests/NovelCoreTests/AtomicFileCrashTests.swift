import Foundation
import Testing
@testable import NovelCore

/// The app process dying in the middle of a save, and a write that stops partway (like a disk filling up).
/// Exit tests run the closure in a separate child process, so the child can really be killed with SIGKILL.
/// SIGKILL keeps the OS write cache, so this checks the app's write order, not power loss (F_FULLFSYNC covers that).
#if os(macOS)
struct AtomicFileCrashTests {
  /// A version's whole content. Large enough that one write takes a few milliseconds, so kills land mid-write.
  static func content(version: Int) -> Data {
    let line = "버전 \(version) 문단: 그는 원고를 저장하던 순간을 기억했다.\n"
    return Data(("버전 \(version)\n" + String(repeating: line, count: 3_000)).utf8)
  }

  /// The version a file holds if it is exactly one whole version, else nil (torn, empty, or mixed).
  static func wholeVersion(in data: Data) -> Int? {
    guard let text = String(data: data, encoding: .utf8),
      let firstLine = text.split(separator: "\n", maxSplits: 1).first,
      let version = Int(firstLine.dropFirst("버전 ".count))
    else { return nil }
    return content(version: version) == data ? version : nil
  }

  @Test(arguments: Array(stride(from: UInt32(0), through: 30_000, by: 1_250)))
  func killedMidSaveLeavesOldOrNewWholeFile(killAfterMicroseconds delay: UInt32) async throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let file = folder.url.appending(path: "0001.md")
    try AtomicFile.write(Self.content(version: 0), to: file)
    let path = file.path(percentEncoded: false)

    await #expect(processExitsWith: .signal(SIGKILL)) { [path = path as String, delay = delay as UInt32] in
      let url = URL(filePath: path)
      Thread.detachNewThread {
        usleep(delay)
        kill(getpid(), SIGKILL)
      }
      var version = 1
      while true {
        try? AtomicFile.write(AtomicFileCrashTests.content(version: version), to: url)
        version += 1
      }
    }

    let data = try Data(contentsOf: file)
    #expect(Self.wholeVersion(in: data) != nil, "파일이 한 판 통째로 남아야 한다(\(data.count)바이트)")
    let others = try folder.fileNames(in: folder.url).filter { $0 != "0001.md" }
    #expect(others.allSatisfy { $0.hasPrefix(".0001.md.") && $0.hasSuffix(".tmp") }, "임시 파일 말고는 생기지 않는다: \(others)")
  }

  /// RLIMIT_FSIZE makes write() stop partway with EFBIG, the same path as a disk filling up mid-write
  /// (the read-only folder test only fails at open, before any byte is written).
  @Test func writeStoppingPartwayKeepsOriginalAndRemovesTemp() async throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let file = folder.url.appending(path: "0001.md")
    try AtomicFile.write(Data("지켜야 할 원고".utf8), to: file)
    let path = file.path(percentEncoded: false)

    await #expect(processExitsWith: .success) { [path = path as String] in
      signal(SIGXFSZ, SIG_IGN)
      var limit = rlimit()
      getrlimit(RLIMIT_FSIZE, &limit)
      limit.rlim_cur = 16 * 1024
      guard setrlimit(RLIMIT_FSIZE, &limit) == 0 else { exit(2) }
      do {
        try AtomicFile.write(AtomicFileCrashTests.content(version: 1), to: URL(filePath: path))
        exit(3)
      } catch ProjectError.writeFailed {
        exit(0)
      } catch {
        exit(4)
      }
    }

    #expect(try String(contentsOf: file, encoding: .utf8) == "지켜야 할 원고")
    #expect(try folder.fileNames(in: folder.url) == ["0001.md"], "멈춘 임시 파일은 지운다")
  }
}
#endif

import NovelCore
import SwiftUI

/// File menu "안 쓰는 그림 정리…" (PLAN ch.19 G2, decision 57). Lists pictures no body and no snapshot points at, all ticked;
/// the move itself rechecks every file (`ProjectModel.trashImages`), so a line written while the sheet is open still wins.
struct ImageCleanupSheet: View {
  let model: ProjectModel
  let onCancel: () -> Void
  let onTrash: ([String]) -> Void

  private struct Candidate: Identifiable {
    var id: String { fileName }
    let fileName: String
    let name: String
  }

  private enum Phase {
    case scanning
    /// `kept`: pictures only snapshots or Trash episodes use.
    case ready(candidates: [Candidate], kept: Int)
    case incomplete(Int)
  }

  @State private var phase = Phase.scanning
  @State private var picked: Set<String> = []
  @State private var cache = ImageThumbnailCache()

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("안 쓰는 그림 정리")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.ink)
        .padding(16)
      Divider()
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      Divider()
      footer
        .padding(12)
    }
    .frame(minWidth: 420, idealWidth: 460, minHeight: 360, idealHeight: 440)
    .task { await scan() }
  }

  @ViewBuilder
  private var content: some View {
    switch phase {
    case .scanning:
      VStack(spacing: 8) {
        ProgressView().controlSize(.small)
        message("원고와 스냅샷을 확인하는 중…")
      }
    case .incomplete(let count):
      message("읽지 못한 원고나 스냅샷이 \(count.formatted())개 있어서 정리하지 않았어요.\n어떤 그림이 쓰이는지 다 알 수 없으면 옮기지 않아요.")
    case .ready(let candidates, _) where candidates.isEmpty:
      message("안 쓰는 그림이 없어요.")
    case .ready(let candidates, _):
      List(candidates) { candidate in
        Toggle(isOn: binding(candidate.fileName)) {
          HStack(spacing: 8) {
            ImageThumbnail(
              url: model.store.layout.imageFile(named: candidate.fileName), isMissing: false, cache: cache)
            Text(candidate.name)
              .font(.system(size: 13))
              .foregroundStyle(Color.ink)
              .lineLimit(1)
          }
        }
        .toggleStyle(.checkbox)
      }
    }
  }

  private var footer: some View {
    HStack(spacing: 8) {
      Text(footnote)
        .font(.system(size: 12))
        .foregroundStyle(Color.inkMuted)
        .fixedSize(horizontal: false, vertical: true)
      Spacer()
      if case .ready(let candidates, _) = phase, !candidates.isEmpty {
        Button("취소", role: .cancel, action: onCancel)
          .keyboardShortcut(.cancelAction)
        Button("휴지통으로 옮기기 (\(picked.count.formatted())개)") {
          let order = candidates.map(\.fileName).filter(picked.contains)
          onTrash(order)
        }
        .keyboardShortcut(.defaultAction)
        .disabled(picked.isEmpty)
      } else {
        Button("닫기", action: onCancel)
          .keyboardShortcut(.defaultAction)
      }
    }
  }

  private var footnote: String {
    guard case .ready(_, let kept) = phase else { return "" }
    let note = kept > 0 ? "스냅샷이나 휴지통의 회차에만 쓰인 그림 \(kept.formatted())개는 남겨 둬요. " : ""
    return note + "옮긴 뒤 알림의 되돌리기나 휴지통에서 되살릴 수 있어요."
  }

  private func message(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 13))
      .foregroundStyle(Color.inkMuted)
      .multilineTextAlignment(.center)
      .padding(24)
  }

  private func binding(_ fileName: String) -> Binding<Bool> {
    Binding(
      get: { picked.contains(fileName) },
      set: { if $0 { picked.insert(fileName) } else { picked.remove(fileName) } })
  }

  static let actionName = "안 쓰는 그림 정리"

  /// Toast after the move: what went, and why anything stayed.
  static func notice(_ result: ImageTrashResult) -> String {
    if result.unreadable > 0 { return "읽지 못한 원고나 스냅샷이 있어서 옮기지 않았어요" }
    var parts: [String] = []
    if result.moved > 0 { parts.append("그림 \(result.moved.formatted())개를 휴지통으로 옮겼어요") }
    if !result.kept.isEmpty { parts.append("그 사이 쓰인 \(result.kept.count.formatted())개는 남겨 뒀어요") }
    if result.failed > 0 { parts.append("\(result.failed.formatted())개는 옮기지 못했어요") }
    return parts.isEmpty ? "옮긴 그림이 없어요" : parts.joined(separator: ". ")
  }

  private func scan() async {
    let store = model.store
    async let files = Task.detached(priority: .userInitiated) { store.imageFiles() }.value
    let scan = await model.scanImageUse()
    let all = await files
    guard scan.isComplete else {
      phase = .incomplete(scan.unreadable.count)
      return
    }
    let unused = Set(scan.unused(all.map(\.fileName)))
    let names = model.project.images
    let candidates = all.filter { unused.contains($0.fileName) }
      .map { Candidate(fileName: $0.fileName, name: ImageUsage.displayName(fileName: $0.fileName, names: names, added: $0.added)) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let kept = all.filter { [.snapshot, .trashedEpisode].contains(scan.place(of: $0.fileName)) }.count
    picked = Set(candidates.map(\.fileName))
    phase = .ready(candidates: candidates, kept: kept)
  }
}

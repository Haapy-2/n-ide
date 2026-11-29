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
    let bytes: Int64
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

  private static let rowHeight: CGFloat = 40
  private static let visibleRows = 8
  static let actionName = "안 쓰는 그림 정리"

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
      Divider()
      content
      Divider()
      footer
        .padding(12)
    }
    .frame(width: 440)
    .task { await scan() }
  }

  // MARK: - Parts

  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text("안 쓰는 그림 정리")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.ink)
        Text(summary)
          .font(.system(size: 12))
          .foregroundStyle(Color.inkMuted)
      }
      Spacer()
      if case .ready(let candidates, _) = phase, candidates.count > 1 {
        let all = picked.count == candidates.count
        Button(all ? "모두 해제" : "모두 고르기") {
          picked = all ? [] : Set(candidates.map(\.fileName))
        }
        .buttonStyle(.borderless)
        .font(.system(size: 12))
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch phase {
    case .scanning:
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        message("원고와 스냅샷을 확인하는 중…")
      }
      .frame(maxWidth: .infinity, minHeight: 96)
    case .incomplete(let count):
      message("읽지 못한 원고나 스냅샷이 \(count.formatted())개 있어서 정리하지 않았어요.\n어떤 그림이 쓰이는지 다 알 수 없으면 옮기지 않아요.")
        .frame(maxWidth: .infinity, minHeight: 96)
    case .ready(let candidates, _) where candidates.isEmpty:
      message("안 쓰는 그림이 없어요.")
        .frame(maxWidth: .infinity, minHeight: 96)
    case .ready(let candidates, let kept):
      VStack(alignment: .leading, spacing: 8) {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(candidates) { row($0) }
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
        }
        .frame(height: CGFloat(min(candidates.count, Self.visibleRows)) * Self.rowHeight + 8)
        Text(footnote(kept: kept))
          .font(.system(size: 11))
          .foregroundStyle(Color.inkMuted)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 16)
          .padding(.bottom, 10)
      }
    }
  }

  /// The whole row toggles, not only the checkbox.
  private func row(_ candidate: Candidate) -> some View {
    let isOn = picked.contains(candidate.fileName)
    return Button { toggle(candidate.fileName) } label: {
      rowLabel(candidate, isOn: isOn)
    }
    .buttonStyle(.plain)
    .rowHighlight(isSelected: false)
    .accessibilityValue(isOn ? "고름" : "고르지 않음")
  }

  private func rowLabel(_ candidate: Candidate, isOn: Bool) -> some View {
    HStack(spacing: 10) {
      Image(systemName: isOn ? "checkmark.square.fill" : "square")
        .font(.system(size: 14))
        .foregroundStyle(isOn ? Color.accent : Color.inkMuted)
        .frame(width: 16)
      ImageThumbnail(url: model.store.layout.imageFile(named: candidate.fileName), isMissing: false, cache: cache)
      Text(candidate.name)
        .font(.system(size: 13))
        .foregroundStyle(Color.ink)
        .lineLimit(1)
        .truncationMode(.middle)
      Spacer(minLength: 8)
      Text(Self.size(candidate.bytes))
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(Color.inkMuted)
    }
    .padding(.horizontal, 8)
    .frame(height: Self.rowHeight)
    .contentShape(Rectangle())
  }

  private var footer: some View {
    HStack(spacing: 8) {
      Spacer()
      if case .ready(let candidates, _) = phase, !candidates.isEmpty {
        Button("취소", role: .cancel, action: onCancel)
          .keyboardShortcut(.cancelAction)
        Button("휴지통으로 옮기기 (\(picked.count.formatted())개)") {
          onTrash(candidates.map(\.fileName).filter(picked.contains))
        }
        .keyboardShortcut(.defaultAction)
        .disabled(picked.isEmpty)
      } else {
        Button("닫기", action: onCancel)
          .keyboardShortcut(.defaultAction)
      }
    }
  }

  private var summary: String {
    switch phase {
    case .scanning: "원고와 모든 스냅샷에 쓰이지 않은 그림을 찾아요"
    case .incomplete: "정리하지 않았어요"
    case .ready(let candidates, _) where candidates.isEmpty: "원고와 모든 스냅샷을 확인했어요"
    case .ready(let candidates, _):
      "\(candidates.count.formatted())개 중 \(picked.count.formatted())개 고름 · \(Self.size(pickedBytes(candidates)))"
    }
  }

  private func pickedBytes(_ candidates: [Candidate]) -> Int64 {
    candidates.filter { picked.contains($0.fileName) }.reduce(0) { $0 + $1.bytes }
  }

  private func footnote(kept: Int) -> String {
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

  private func toggle(_ fileName: String) {
    if picked.contains(fileName) { picked.remove(fileName) } else { picked.insert(fileName) }
  }

  private static func size(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  // MARK: - Notice

  /// Toast after the move: what went, and why anything stayed.
  static func notice(_ result: ImageTrashResult) -> String {
    if result.unreadable > 0 { return "읽지 못한 원고나 스냅샷이 있어서 옮기지 않았어요" }
    var parts: [String] = []
    if result.moved > 0 { parts.append("그림 \(result.moved.formatted())개를 휴지통으로 옮겼어요") }
    if !result.kept.isEmpty { parts.append("그 사이 쓰인 \(result.kept.count.formatted())개는 남겨 뒀어요") }
    if result.failed > 0 { parts.append("\(result.failed.formatted())개는 옮기지 못했어요") }
    return parts.isEmpty ? "옮긴 그림이 없어요" : parts.joined(separator: ". ")
  }

  // MARK: - Scan

  private func scan() async {
    let store = model.store
    async let files = Task.detached(priority: .userInitiated) { () -> [(ImageUsage.ImageFile, Int64)] in
      store.imageFiles().map { file in
        let url = store.layout.imageFile(named: file.fileName)
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return (file, Int64(bytes))
      }
    }.value
    let scan = await model.scanImageUse()
    let all = await files
    guard scan.isComplete else {
      phase = .incomplete(scan.unreadable.count)
      return
    }
    let unused = Set(scan.unused(all.map(\.0.fileName)))
    let names = model.project.images
    let candidates = all.filter { unused.contains($0.0.fileName) }
      .map { file, bytes in
        Candidate(
          fileName: file.fileName,
          name: ImageUsage.displayName(fileName: file.fileName, names: names, added: file.added), bytes: bytes)
      }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let places = scan.places(of: all.map(\.0.fileName))
    let kept = all.filter { [.snapshot, .trashedEpisode].contains(places[$0.0.fileName]) }.count
    picked = Set(candidates.map(\.fileName))
    phase = .ready(candidates: candidates, kept: kept)
  }
}

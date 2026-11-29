import NovelCore
import SwiftUI

/// File menu "연재용 내보내기…" (PLAN ch.19 #5, decisions 36·57): a range of episodes and folder or zip.
/// Where it goes is asked after this, with the system folder panel.
struct SerialExportSheet: View {
  let episodes: [EpisodeMeta]
  let initial: ClosedRange<Int>
  let onCancel: () -> Void
  let onExport: (ClosedRange<Int>, SerialExporter.Format) -> Void

  @State private var first = 1
  @State private var last = 1
  @AppStorage(AppSettingKey.serialExportFormat) private var format = SerialExporter.Format.folder

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 12) {
        Text("연재용 내보내기")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.ink)
        HStack(spacing: 8) {
          picker("처음 회차", selection: $first)
          Text("부터").font(.system(size: 12))
          picker("마지막 회차", selection: $last)
          Text("까지").font(.system(size: 12))
          Spacer()
          Button("전체 회차") {
            first = 1
            last = episodes.count
          }
          .buttonStyle(.borderless)
          .font(.system(size: 12))
          .disabled(episodes.isEmpty || (first == 1 && last == episodes.count))
        }
        Picker("형식", selection: $format) {
          ForEach(SerialExporter.Format.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        Text("회차마다 폴더 하나에 본문.txt와 그림 1, 그림 2…가 들어가요. 그림 줄은 [그림 1]처럼 바뀌어요.")
          .font(.system(size: 12))
          .foregroundStyle(Color.inkMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(16)
      Divider()
      HStack(spacing: 8) {
        Text("\((last - first + 1).formatted())개 회차")
          .font(.system(size: 12))
          .foregroundStyle(Color.inkMuted)
        Spacer()
        Button("취소", role: .cancel, action: onCancel)
          .keyboardShortcut(.cancelAction)
        Button("내보내기…") { onExport(first...last, format) }
          .keyboardShortcut(.defaultAction)
          .disabled(episodes.isEmpty)
      }
      .padding(12)
    }
    .frame(width: 460)
    .onAppear {
      first = initial.lowerBound
      last = initial.upperBound
    }
    .onChange(of: first) { if last < first { last = first } }
    .onChange(of: last) { if first > last { first = last } }
  }

  private func picker(_ label: String, selection: Binding<Int>) -> some View {
    Picker(label, selection: selection) {
      ForEach(Array(episodes.enumerated()), id: \.element.id) { index, episode in
        Text(Self.label(number: index + 1, title: episode.title)).tag(index + 1)
      }
    }
    .labelsHidden()
    .fixedSize()
  }

  private static func label(number: Int, title: String) -> String {
    SerialExport.extraTitle(number: number, title: title).map { "\(number)화 \($0)" } ?? "\(number)화"
  }
}

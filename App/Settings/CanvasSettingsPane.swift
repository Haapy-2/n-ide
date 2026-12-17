import SwiftUI

/// Settings "Canvas". The connect-method row is a placeholder by decision (PLAN ch.21 #8): the canvas already accepts
/// both click-to-click and press-and-drag, and no switch between them is built, so the row stays dimmed.
struct CanvasSettingsPane: View {
  var body: some View {
    Form {
      Section {
        Picker("카드 잇기", selection: .constant(0)) {
          Text("눌러서 잇기").tag(0)
          Text("누른 채 끌기").tag(1)
        }
        .pickerStyle(.segmented)
        .disabled(true)
      } footer: {
        Text("준비 중이에요. 지금은 두 방법 모두 쓸 수 있어요.")
          .font(.footnote)
      }
    }
    .formStyle(.grouped)
  }
}

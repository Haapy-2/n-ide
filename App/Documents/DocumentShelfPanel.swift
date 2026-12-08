import SwiftUI

/// Materials or plot panel in the design window: header, then the tree only as tall as its rows, so the plot panel follows
/// right below the materials tree as in the mockup. No height handle; when the window is short the trees scroll.
struct DocumentShelfPanel<Accessory: View, Content: View>: View {
  let title: String
  let systemImage: String
  @AppStorage private var expanded: Bool
  @ViewBuilder let accessory: Accessory
  @ViewBuilder let content: Content

  init(
    _ title: String, systemImage: String, expandedKey: String,
    @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.systemImage = systemImage
    _expanded = AppStorage(wrappedValue: true, expandedKey)
    self.accessory = accessory()
    self.content = content()
  }

  var body: some View {
    VStack(spacing: 0) {
      SidebarPanelHeader(title: title, systemImage: systemImage, expanded: $expanded) { accessory }
      if expanded { content }
    }
  }
}

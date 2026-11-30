import SwiftUI

/// Sidebar split into sections, not tabs (decision 31·53): materials, plots, episodes, pictures from top to bottom.
/// Every panel but the episode list starts closed.
struct SidebarSections<Lore: View, Plots: View, Episodes: View, Images: View>: View {
  @ViewBuilder let lore: Lore
  @ViewBuilder let plots: Plots
  @ViewBuilder let episodes: Episodes
  @ViewBuilder let images: Images

  // No GeometryReader for the window height: it adds a layout pass to every launch (about 20 ms).
  // Instead each panel has layout priority up to its asked height, and the episode list keeps a minimum.
  // `.layoutPriority` must stay the outermost modifier: a stack reads priority only from its direct child.
  var body: some View {
    VStack(spacing: 0) {
      lore.layoutPriority(1)
      plots.layoutPriority(1)
      episodes
        .frame(minHeight: 120, maxHeight: .infinity)
      SidebarPanel(
        "그림", systemImage: "photo", listEdge: .above, expandedKey: AppSettingKey.imagePanelExpanded,
        heightKey: AppSettingKey.imagePanelHeight, defaultHeight: 220
      ) {
        images
      }
      .layoutPriority(1)
    }
  }
}

import SwiftUI

/// Command the episode menu sends to the current front workspace window. nil for impossible commands (dimmed in the menu).
struct WorkspaceActions {
  /// nil in the design window, which has no episodes (the same for the other episode commands).
  var addEpisode: (() -> Void)? = nil
  var renameSelected: (() -> Void)? = nil
  var trashSelected: (() -> Void)? = nil
  /// Trash menu title while multiple episodes are selected ("지금 회차(3화)만 휴지통으로 이동…"). nil normally.
  var trashTitle: String? = nil
  var setGoalSelected: (() -> Void)? = nil
  var selectPrevious: (() -> Void)? = nil
  var selectNext: (() -> Void)? = nil
  /// One sidebar row up / down (`ProjectModel.stepEpisode`). nil at the edges.
  var moveUp: (() -> Void)? = nil
  var moveDown: (() -> Void)? = nil
  /// Save now without waiting (⌘S). Just moves up what autosave already does.
  var saveNow: (() -> Void)? = nil
  /// Save then snapshot (replaces save now when enabled in Settings → Shortcuts). The snapshot is skipped if the text equals the last snapshot.
  var saveWithSnapshot: (() -> Void)? = nil
  var takeSnapshot: (() -> Void)? = nil
  var showSnapshots: (() -> Void)? = nil
  /// Open the project search panel in place of the sidebar (⇧⌘F). If already open, focus its input field.
  var showSearch: (() -> Void)? = nil
  /// Open the revert sheet for the most recent replace all. nil if there's nothing to revert.
  var revertReplace: (() -> Void)? = nil
  /// Group the selected episodes (or the current one). A name prompt appears.
  var groupMarked: (() -> Void)? = nil
  /// Ungroup the group containing the current episode. nil if not in a group.
  var ungroupSelected: (() -> Void)? = nil
  /// File menu "안 쓰는 그림 정리…": opens the cleanup sheet.
  var cleanUpImages: (() -> Void)? = nil
  /// File menu "연재용 내보내기…": opens the range sheet. nil without episodes.
  var serialExport: (() -> Void)? = nil
  /// View menu hide/show sidebar (⌥⌘S)
  var toggleSidebar: (() -> Void)? = nil
  var isSidebarVisible = true
}

extension FocusedValues {
  @Entry var workspaceActions: WorkspaceActions?
  /// Whether the sidebar (episode list) has keyboard focus. The episode menu uses it to change shortcuts.
  @Entry var episodeSidebarFocused: Bool?
}

import Foundation
import NovelCore

/// App name shown to the user. The real value is set only in the Xcode build setting APP_DISPLAY_NAME; code just reads it from the bundle.
enum AppInfo {
  static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ""

  /// Emergency backup folder for manuscripts that couldn't be saved. Outside the project (this Mac's Application Support) so whatever broke the project folder doesn't block the backup.
  static var emergencyBackup: EmergencyBackup? {
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    // Fixed folder name, not the display name: renaming the app must not hide backups already written there.
    return EmergencyBackup(folder: support.appending(path: "NovelEditor/Backups", directoryHint: .isDirectory))
  }
}

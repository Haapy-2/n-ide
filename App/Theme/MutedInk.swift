import SwiftUI

nonisolated extension EnvironmentValues {
  /// True inside a selected gray row or a diff-tinted cell, where secondary text needs the darker tint variant.
  @Entry var isOnTint = false
}

/// Secondary text color that follows `isOnTint`, so rows don't have to pass their selection state down to every label.
nonisolated struct MutedInk: ShapeStyle {
  func resolve(in environment: EnvironmentValues) -> Color {
    environment.isOnTint ? .inkMutedOnTint : .inkMuted
  }
}

extension ShapeStyle where Self == MutedInk {
  static var mutedInk: MutedInk { MutedInk() }
}

// Prints what VoiceOver reads in NovelEditor: role, label and title of every accessibility element, depth-first.
// The computer-use AX summary stops early and skips custom elements (canvas cards), so label checks use this.
// usage: ax [contains]   e.g. `ax 카드` prints only lines with "카드". Needs the Accessibility permission of the shell.
import AppKit

let filter = CommandLine.arguments.dropFirst().first
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.haapy2.NovelEditor").first else {
  print("✗ NovelEditor가 안 켜져 있음"); exit(1)
}

func value(_ element: AXUIElement, _ key: String) -> String? {
  var raw: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, key as CFString, &raw) == .success else { return nil }
  if let text = raw as? String, !text.isEmpty { return text }
  return nil
}

func children(_ element: AXUIElement) -> [AXUIElement] {
  var raw: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &raw) == .success else { return [] }
  return raw as? [AXUIElement] ?? []
}

func walk(_ element: AXUIElement, depth: Int) {
  guard depth < 40 else { return }
  let role = value(element, kAXRoleAttribute) ?? "?"
  let parts = [value(element, kAXDescriptionAttribute), value(element, kAXTitleAttribute)].compactMap { $0 }
  var selected: CFTypeRef?
  AXUIElementCopyAttributeValue(element, kAXSelectedAttribute as CFString, &selected)
  let mark = (selected as? Bool) == true ? " [선택]" : ""
  let line = "\(String(repeating: " ", count: depth))\(role) \(parts.joined(separator: " / "))\(mark)"
  if !parts.isEmpty, filter.map({ line.contains($0) }) ?? true { print(line) }
  for child in children(element) { walk(child, depth: depth + 1) }
}

walk(AXUIElementCreateApplication(app.processIdentifier), depth: 0)

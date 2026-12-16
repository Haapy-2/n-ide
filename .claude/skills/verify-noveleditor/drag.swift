// Slow mouse drag with real HID events, optionally holding ⌥ (computer-use drags can't hold a modifier).
// Usage: drag <x1> <y1> <x2> <y2> [alt]   — screen points (full-screen click coordinate × 1.25 on this Mac)
import CoreGraphics
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
let n = args.prefix(4).compactMap { Double($0) }
guard n.count == 4 else {
  FileHandle.standardError.write("usage: drag x1 y1 x2 y2 [alt]\n".data(using: .utf8)!)
  exit(2)
}
let start = CGPoint(x: n[0], y: n[1]), end = CGPoint(x: n[2], y: n[3])
let flags: CGEventFlags = args.count > 4 && args[4] == "alt" ? .maskAlternate : []

func post(_ type: CGEventType, _ point: CGPoint) {
  let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)!
  event.flags = flags
  event.post(tap: .cghidEventTap)
}

post(.mouseMoved, start)
usleep(100_000)
post(.leftMouseDown, start)
usleep(100_000)
for step in 1...20 {
  let t = Double(step) / 20
  post(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t))
  usleep(30_000)
}
post(.leftMouseUp, end)

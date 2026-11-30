// clipboard save <file> | clipboard restore <file>
// Keeps every item and type (text, images, file URLs), which pbcopy/pbpaste would reduce to plain text.
import AppKit

let args = CommandLine.arguments
guard args.count == 3, ["save", "restore"].contains(args[1]) else {
  FileHandle.standardError.write(Data("usage: clipboard save|restore <file>\n".utf8))
  exit(2)
}
let pasteboard = NSPasteboard.general
let url = URL(fileURLWithPath: args[2])

if args[1] == "save" {
  let items: [[String: Data]] = (pasteboard.pasteboardItems ?? []).map { item in
    var types: [String: Data] = [:]
    for type in item.types {
      if let data = item.data(forType: type) { types[type.rawValue] = data }
    }
    return types
  }
  let data = try PropertyListSerialization.data(fromPropertyList: items, format: .binary, options: 0)
  try data.write(to: url, options: .atomic)
} else {
  let data = try Data(contentsOf: url)
  guard let items = try PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Data]] else {
    FileHandle.standardError.write(Data("unreadable clipboard backup\n".utf8))
    exit(1)
  }
  pasteboard.clearContents()
  pasteboard.writeObjects(items.map { types in
    let item = NSPasteboardItem()
    for (type, data) in types { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
    return item
  })
}

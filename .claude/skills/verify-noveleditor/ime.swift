import Carbon

// The keys tool sends raw key codes, so they come out in whatever input source is selected; on an ABC setup
// "도윤" arrives as "ehdbs". Selecting 2-Set Korean from here only reaches the app after it is activated and its
// text view is clicked again (SKILL.md "Hangul composition").
// Usage: ime current | ime select <input source id>
let args = CommandLine.arguments
if args.count > 1, args[1] == "current" {
  let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
  print(Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(source, kTISPropertyInputSourceID)).takeUnretainedValue())
} else if args.count > 2, args[1] == "select" {
  let filter = [kTISPropertyInputSourceID as String: args[2]] as CFDictionary
  guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource], let source = list.first
  else {
    print("not found: \(args[2])")
    exit(1)
  }
  print(TISSelectInputSource(source) == noErr ? "selected" : "failed")
} else {
  print("usage: ime current | ime select <input source id>")
  exit(1)
}

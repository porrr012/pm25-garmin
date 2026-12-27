// Prints "<window id> <width> <height>" for each Connect IQ simulator window,
// for screencapture -l. Used by shot.sh.
import CoreGraphics
let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
for w in l {
  let o = w[kCGWindowOwnerName as String] as? String ?? ""
  if o.lowercased().contains("simulator") {
    let b = w[kCGWindowBounds as String] as! [String: Any]
    print(w[kCGWindowNumber as String]!, b["Width"]!, b["Height"]!)
  }
}

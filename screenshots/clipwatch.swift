// clipwatch: save every image that lands on the clipboard to ~/Screenshots.
//
// Runs as a LaunchAgent on the laptop (see setup.sh). screenshots-sync then
// copies the folder to homeslice, so a Cmd+Ctrl+Shift+4 capture, or an image
// copied from a browser, shows up on the mini as ~/Screenshots/clip-*.png
// without any hotkey.
//
// Skipped: file copies from Finder (they carry a file URL, and an icon image),
// anything marked concealed/transient (password managers), and repeats of the
// image saved last.

import AppKit
import CryptoKit

let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Screenshots")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

let pb = NSPasteboard.general
let skipTypes: [NSPasteboard.PasteboardType] = [
    .fileURL,
    .init("org.nspasteboard.ConcealedType"),
    .init("org.nspasteboard.TransientType"),
]
let stamp = DateFormatter()
stamp.dateFormat = "yyyyMMdd-HHmmss"

var lastCount = pb.changeCount
var lastHash = ""

func pngData() -> Data? {
    if let png = pb.data(forType: .png) { return png }
    if let tiff = pb.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff) {
        return rep.representation(using: .png, properties: [:])
    }
    return nil
}

while true {
    autoreleasepool {
        let count = pb.changeCount
        guard count != lastCount else { return }
        lastCount = count

        let types = pb.types ?? []
        if types.contains(where: { skipTypes.contains($0) }) { return }
        guard let png = pngData() else { return }

        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        guard hash != lastHash else { return }
        lastHash = hash

        let file = dir.appendingPathComponent("clip-\(stamp.string(from: Date())).png")
        do {
            try png.write(to: file, options: .atomic)
        } catch {
            FileHandle.standardError.write("clipwatch: \(error)\n".data(using: .utf8)!)
        }
    }
    Thread.sleep(forTimeInterval: 0.5)
}

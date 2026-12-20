// clipsave: save the image on the clipboard to ~/Screenshots, once, on demand.
//
// Prints the saved file's path and exits 0; exits 1 if the clipboard holds no
// image. Run through clipsave.sh (keyboard shortcut), which syncs the file to
// homeslice and puts the path on the clipboard for pasting into Claude.

import AppKit

let pb = NSPasteboard.general
let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Screenshots")

func pngData() -> Data? {
    // A Finder file copy carries its icon as an image; that's not what we want.
    if pb.types?.contains(.fileURL) == true { return nil }
    if let png = pb.data(forType: .png) { return png }
    if let tiff = pb.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff) {
        return rep.representation(using: .png, properties: [:])
    }
    return nil
}

guard let png = pngData() else {
    FileHandle.standardError.write("clipsave: no image on the clipboard\n".data(using: .utf8)!)
    exit(1)
}

let stamp = DateFormatter()
stamp.dateFormat = "yyyyMMdd-HHmmss"
let file = dir.appendingPathComponent("clip-\(stamp.string(from: Date())).png")
do {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try png.write(to: file, options: .atomic)
} catch {
    FileHandle.standardError.write("clipsave: \(error)\n".data(using: .utf8)!)
    exit(2)
}
print(file.path)

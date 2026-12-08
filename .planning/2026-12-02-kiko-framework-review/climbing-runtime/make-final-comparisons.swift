import AppKit
import Foundation

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent("prototype-matrix.json"))) as! [[String: Any]]
func text(_ value: String, _ rect: CGRect, size: CGFloat = 16) {
    (value as NSString).draw(in: rect, withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.white])
}
func picture(_ path: String, _ rect: CGRect) {
    guard let image = NSImage(contentsOfFile: path) else { return }
    let scale = min(rect.width / image.size.width, rect.height / image.size.height)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    image.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height), from: .zero, operation: .sourceOver, fraction: 1)
}
for offset in stride(from: 0, to: rows.count, by: 4) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 1460, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor(white: 0.12, alpha: 1).setFill(); NSBezierPath(rect: CGRect(x: 0, y: 0, width: 1280, height: 1460)).fill()
    for (slot, row) in rows[offset..<min(offset + 4, rows.count)].enumerated() {
        let x = CGFloat(slot % 2) * 640 + 12, y = CGFloat(1 - slot / 2) * 730
        text("#\(row["number"]!)  \(row["prototype"]!)", CGRect(x: x, y: y + 702, width: 615, height: 24))
        text("Prototype", CGRect(x: x, y: y + 678, width: 290, height: 20), size: 12)
        text("Native - \(row["evidence_type"]!)", CGRect(x: x + 315, y: y + 678, width: 300, height: 20), size: 12)
        picture(row["prototype_path"] as! String, CGRect(x: x, y: y + 12, width: 300, height: 655))
        picture(row["capture_path"] as! String, CGRect(x: x + 315, y: y + 12, width: 300, height: 655))
    }
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.86])!.write(to: directory.appendingPathComponent("final-comparison-\(offset / 4 + 1).jpg"))
}
print("Generated 8 final reference/native comparison sheets.")

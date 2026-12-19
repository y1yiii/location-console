import AppKit
import Foundation

// Package the selected artwork as a standard macOS icon. The PNG stays intact;
// padding and the rounded app tile are applied only to exported icon sizes.
guard CommandLine.arguments.count >= 3,
      let source = NSImage(contentsOfFile: CommandLine.arguments[2]),
      let sourceRep = source.representations.first,
      sourceRep.pixelsWide > 0, sourceRep.pixelsHigh > 0 else {
    fatalError("请提供 ICNS 输出路径和有效的图标 PNG 原稿路径。")
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let canvas = NSRect(x: 0, y: 0, width: pixels, height: pixels)
    context.cgContext.clear(canvas)
    let inset = Double(pixels) * 100.0 / 1024.0
    let tile = canvas.insetBy(dx: inset, dy: inset)
    NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.222,
        yRadius: tile.height * 0.222).addClip()
    source.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
// PNG-backed ICNS chunks avoid platform iconutil differences while providing
// every standard size and Retina representation.
func uint32Data(_ input: Int) -> Data {
    var value = UInt32(input).bigEndian
    return withUnsafeBytes(of: &value) { Data($0) }
}
var chunks = Data()
for (pixels, type) in [(16, "icp4"), (32, "icp5"), (64, "icp6"), (128, "ic07"),
    (256, "ic08"), (512, "ic09"), (1024, "ic10"), (32, "ic11"), (64, "ic12"),
    (256, "ic13"), (512, "ic14")] {
    let png = render(pixels)
    chunks.append(type.data(using: .ascii)!)
    chunks.append(uint32Data(png.count + 8))
    chunks.append(png)
}
var file = "icns".data(using: .ascii)!
file.append(uint32Data(chunks.count + 8))
file.append(chunks)
try file.write(to: output, options: .atomic)
if CommandLine.arguments.count > 3 {
    try render(1024).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
}

// Cuts the rendered tablet to the Mac icon shape. Usage: make-icon <full.png> <small.png> <out.iconset>
import AppKit
let args = CommandLine.arguments, out = URL(fileURLWithPath: args[3])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let full = NSImage(contentsOfFile: args[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let small = NSImage(contentsOfFile: args[2])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
func draw(_ px: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    func grey(_ w: Double, _ a: Double) -> CGColor { CGColor(srgbRed: w, green: w, blue: w, alpha: a) }
    let box = CGRect(x: 100, y: 100, width: 824, height: 824), tile = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024, color: grey(0, 0.4)); c.addPath(tile); c.setFillColor(CGColor(srgbRed: 0.05, green: 0.09, blue: 0.08, alpha: 1)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(tile); c.clip(); c.draw(px <= 64 ? small : full, in: box)
    // a thin lit rim, as on other Mac icons
    c.addPath(tile); c.setLineWidth(5); c.replacePathWithStrokedPath(); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [grey(1, 0.34), grey(1, 0.04)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    c.restoreGState()
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: out.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: out.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}

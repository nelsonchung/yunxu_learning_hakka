// From the project root on macOS: swift tools/generate_icon.swift
import AppKit
import ImageIO

func render(_ size: Int, rounded: Bool, to path: String) throws {
    let alpha: CGImageAlphaInfo = rounded ? .premultipliedLast : .noneSkipLast
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: alpha.rawValue)!
    let mint = CGColor(srgbRed: 151/255, green: 198/255, blue: 172/255, alpha: 1)
    let slate = CGColor(srgbRed: 53/255, green: 74/255, blue: 80/255, alpha: 1)
    let scale = CGFloat(size) / 256
    ctx.scaleBy(x: scale, y: scale)
    let bounds = CGRect(x: 0, y: 0, width: 256, height: 256)
    if rounded {
        ctx.addPath(CGPath(roundedRect: bounds, cornerWidth: 50, cornerHeight: 50, transform: nil))
        ctx.clip()
    }
    ctx.setFillColor(slate)
    ctx.fill(bounds)
    ctx.setFillColor(mint)
    ctx.addLines(between: [CGPoint(x: 0, y: 151), CGPoint(x: 256, y: 215),
                           CGPoint(x: 256, y: 256), CGPoint(x: 0, y: 256)])
    ctx.fillPath()

    func lettering(_ label: String, font: NSFont, x: CGFloat, y: CGFloat, angle: CGFloat = 0) {
        let text = NSAttributedString(string: label, attributes: [
            .font: font, .foregroundColor: NSColor(cgColor: slate)!, .kern: 2.5
        ])
        let line = CTLineCreateWithAttributedString(text)
        let rect = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: angle)
        ctx.textPosition = CGPoint(x: -rect.midX, y: -rect.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
    lettering("YUNXU", font: .systemFont(ofSize: 33, weight: .heavy), x: 127, y: 203, angle: atan(0.25))

    // Mirror the two pages, leaving a narrow spine between them.
    for right in [false, true] {
        ctx.saveGState()
        if right {
            ctx.translateBy(x: 256, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        ctx.move(to: CGPoint(x: 123, y: 24))
        ctx.addQuadCurve(to: CGPoint(x: 44, y: 39), control: CGPoint(x: 88, y: 43))
        ctx.addQuadCurve(to: CGPoint(x: 34, y: 49), control: CGPoint(x: 34, y: 38))
        ctx.addLine(to: CGPoint(x: 34, y: 139))
        ctx.addQuadCurve(to: CGPoint(x: 44, y: 150), control: CGPoint(x: 34, y: 149))
        ctx.addQuadCurve(to: CGPoint(x: 123, y: 135), control: CGPoint(x: 89, y: 155))
        ctx.fillPath()
        ctx.restoreGState()
    }
    lettering("客", font: NSFont(name: "PingFangTC-Semibold", size: 69)!, x: 79, y: 92)
    ctx.setStrokeColor(slate)
    ctx.setLineCap(.round)
    ctx.setLineWidth(10)
    for y: CGFloat in [114, 92, 70] {
        ctx.move(to: CGPoint(x: 154, y: y - 3))
        ctx.addQuadCurve(to: CGPoint(x: y == 70 ? 187 : 201, y: y + 3),
                         control: CGPoint(x: 174, y: y + 4))
        ctx.strokePath()
    }
    let url = URL(fileURLWithPath: path)
    let target = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(target, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
}

struct Catalog: Decodable {
    struct Icon: Decodable {
        let filename: String
        let size: String
        let scale: String
    }
    let images: [Icon]
}

for platform in ["ios", "macos"] {
    let dir = "\(platform)/Runner/Assets.xcassets/AppIcon.appiconset"
    let data = try Data(contentsOf: URL(fileURLWithPath: "\(dir)/Contents.json"))
    for icon in try JSONDecoder().decode(Catalog.self, from: data).images {
        let points = Double(icon.size.split(separator: "x")[0])!
        let scale = Double(icon.scale.dropLast())!
        try render(Int(points * scale), rounded: platform == "macos", to: "\(dir)/\(icon.filename)")
    }
}
for (density, size) in ["mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192] {
    try render(size, rounded: true, to: "android/app/src/main/res/mipmap-\(density)/ic_launcher.png")
}

// Draws the VoiceType logo and writes Assets/AppIcon.icns plus Assets/logo.png.
// Run from the project folder: swift scripts/make_icon.swift
//
// The mark: white sound-wave bars on an indigo-to-violet squircle. The bars hang from one line
// and get longer toward the middle, so their bottom edge forms a "V".
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func drawLogo() -> CGImage {
    let ctx = CGContext(
        data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Work in top-left coordinates.
    ctx.translateBy(x: 0, y: CGFloat(canvas))
    ctx.scaleBy(x: 1, y: -1)

    // macOS icon grid: 824 pt body centered in 1024, leaving room for the shadow.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgb(0x1E1B4B, 0.35))
    ctx.addPath(squircle)
    ctx.setFillColor(rgb(0x4F46E5))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let fill = CGGradient(
        colorsSpace: space,
        colors: [rgb(0x6366F1), rgb(0x4F46E5), rgb(0x7C3AED)] as CFArray,
        locations: [0, 0.5, 1]
    )!
    ctx.drawLinearGradient(fill, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: [])
    let glow = CGGradient(
        colorsSpace: space,
        colors: [rgb(0xFFFFFF, 0.30), rgb(0xFFFFFF, 0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawRadialGradient(
        glow, startCenter: CGPoint(x: 290, y: 170), startRadius: 0,
        endCenter: CGPoint(x: 290, y: 170), endRadius: 640, options: []
    )
    ctx.restoreGState()

    let heights: [CGFloat] = [170, 260, 350, 440, 350, 260, 170]
    let barWidth: CGFloat = 56
    let gap: CGFloat = 34
    let totalWidth = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
    var x = CGFloat(canvas) / 2 - totalWidth / 2

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: rgb(0x1E1B4B, 0.25))
    ctx.setFillColor(rgb(0xFFFFFF))
    for height in heights {
        let bar = CGRect(x: x, y: 300, width: barWidth, height: height)
        ctx.addPath(CGPath(roundedRect: bar, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
        x += barWidth + gap
    }
    ctx.fillPath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

func resized(_ image: CGImage, to pixels: Int) -> CGImage {
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let assets = URL(fileURLWithPath: "Assets", isDirectory: true)
let iconset = assets.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let logo = drawLogo()
writePNG(logo, to: assets.appendingPathComponent("logo.png"))
for points in [16, 32, 128, 256, 512] {
    writePNG(resized(logo, to: points), to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    writePNG(resized(logo, to: points * 2), to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
print("Wrote \(iconset.path)")

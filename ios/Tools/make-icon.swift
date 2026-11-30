// Renders the app icon: a 3×3 grid of colored keys on a dark navy field,
// matching the button colors used in the app.
//
//   swift ios/Tools/make-icon.swift [output.png]
//
// Default output: ios/Macropad/Assets.xcassets/AppIcon.appiconset/AppIcon.png

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let defaultOut = URL(filePath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent()
  .appending(path: "Macropad/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let outURL = CommandLine.arguments.count > 1 ? URL(filePath: CommandLine.arguments[1]) : defaultOut

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
          green: CGFloat((hex >> 8) & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Mixes a color toward white by `amount` (0-1).
func lighten(_ hex: UInt32, _ amount: CGFloat) -> CGColor {
  func ch(_ shift: UInt32) -> CGFloat {
    let c = CGFloat((hex >> shift) & 0xFF) / 255
    return c + (1 - c) * amount
  }
  return CGColor(srgbRed: ch(16), green: ch(8), blue: ch(0), alpha: 1)
}

func linearGradient(_ ctx: CGContext, _ top: CGColor, _ bottom: CGColor, in rect: CGRect) {
  let space = CGColorSpace(name: CGColorSpace.sRGB)!
  let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
  ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY),
                         end: CGPoint(x: rect.midX, y: rect.minY), options: [])
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let canvas = CGRect(x: 0, y: 0, width: size, height: size)

// Background (no transparency: iOS applies its own rounded mask).
linearGradient(ctx, rgb(0x2B3558), rgb(0x0E1324), in: canvas)

// Key grid. CoreGraphics' origin is bottom-left, so row 0 is drawn at the top.
let colors: [[UInt32]] = [
  [0x0A84FF, 0x30B0C7, 0x34C759],  // blue, teal, green
  [0xAF52DE, 0xFFD60A, 0xFF9F0A],  // purple, yellow, orange
  [0xFF375F, 0x8E8E93, 0xFF453A],  // pink, gray, red
]
let margin: CGFloat = 156
let gap: CGFloat = 44
let key = (CGFloat(size) - 2 * margin - 2 * gap) / 3
let radius: CGFloat = 50

for (row, rowColors) in colors.enumerated() {
  for (col, hex) in rowColors.enumerated() {
    let x = margin + CGFloat(col) * (key + gap)
    let y = CGFloat(size) - margin - key - CGFloat(row) * (key + gap)
    let rect = CGRect(x: x, y: y, width: key, height: key)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Drop shadow under the key.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0x000000, 0.5))
    ctx.addPath(path)
    ctx.setFillColor(rgb(hex))
    ctx.fillPath()
    ctx.restoreGState()

    // Key face: lighter at the top, like the app's gradient tiles.
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    linearGradient(ctx, lighten(hex, 0.28), rgb(hex), in: rect)

    // Thin highlight along the top edge.
    let shine = CGPath(roundedRect: rect.insetBy(dx: 6, dy: 6), cornerWidth: radius - 6,
                       cornerHeight: radius - 6, transform: nil)
    ctx.addPath(shine)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.22))
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()
  }
}

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("Couldn't write \(outURL.path)") }
print("Wrote \(outURL.path)")

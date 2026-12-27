import AppKit
import CoreGraphics
import Foundation

let fileManager = FileManager.default
let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let appDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let xcassetsURL = appDir.appendingPathComponent("Resources/Assets.xcassets", isDirectory: true)
let iconsetURL = xcassetsURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)

try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func drawIcon(size: Int) -> Data {
  let s = CGFloat(size)
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
  )!
  rep.size = NSSize(width: s, height: s)

  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  guard let ctx = NSGraphicsContext.current?.cgContext else {
    fatalError("Failed to obtain CGContext")
  }

  // Outer macOS squircle inset
  let inset = s * 0.098
  let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
  let cornerRadius = tileRect.width * 0.2237
  let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

  // Soft drop shadow
  ctx.saveGState()
  ctx.setShadow(
    offset: CGSize(width: 0, height: -s * 0.018),
    blur: s * 0.045,
    color: CGColor(gray: 0.0, alpha: 0.22)
  )
  ctx.addPath(tilePath)
  ctx.setFillColor(CGColor(red: 0.985, green: 0.982, blue: 0.972, alpha: 1.0))
  ctx.fillPath()
  ctx.restoreGState()

  // Clip to tile for warm alabaster gradient + subtle border
  ctx.saveGState()
  ctx.addPath(tilePath)
  ctx.clip()

  let colorSpace = CGColorSpaceCreateDeviceRGB()
  let gradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
      CGColor(red: 0.992, green: 0.990, blue: 0.984, alpha: 1.0),
      CGColor(red: 0.935, green: 0.928, blue: 0.912, alpha: 1.0),
    ] as CFArray,
    locations: [0.0, 1.0]
  )!
  ctx.drawLinearGradient(
    gradient,
    start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
    end: CGPoint(x: tileRect.midX, y: tileRect.minY),
    options: []
  )

  // Minimalist editorial page sheet silhouette (subtle ink bars + crisp graph motif)
  let pageW = tileRect.width * 0.56
  let pageH = tileRect.height * 0.66
  let pageX = tileRect.midX - pageW / 2
  let pageY = tileRect.midY - pageH / 2
  let pageRect = CGRect(x: pageX, y: pageY, width: pageW, height: pageH)
  let pagePath = CGPath(roundedRect: pageRect, cornerWidth: s * 0.04, cornerHeight: s * 0.04, transform: nil)

  ctx.saveGState()
  ctx.setShadow(
    offset: CGSize(width: 0, height: -s * 0.012),
    blur: s * 0.032,
    color: CGColor(gray: 0.1, alpha: 0.12)
  )
  ctx.addPath(pagePath)
  ctx.setFillColor(CGColor(red: 0.11, green: 0.115, blue: 0.13, alpha: 1.0))
  ctx.fillPath()
  ctx.restoreGState()

  // Crisp subtle header lines (Markdown)
  let stroke = max(1.0, s * 0.022)
  ctx.setLineCap(.round)
  ctx.setLineJoin(.round)

  ctx.setStrokeColor(CGColor(red: 0.96, green: 0.955, blue: 0.94, alpha: 0.95))
  ctx.setLineWidth(stroke * 1.15)
  ctx.move(to: CGPoint(x: pageX + pageW * 0.18, y: pageY + pageH * 0.78))
  ctx.addLine(to: CGPoint(x: pageX + pageW * 0.62, y: pageY + pageH * 0.78))
  ctx.strokePath()

  ctx.setStrokeColor(CGColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 0.65))
  ctx.setLineWidth(stroke * 0.72)
  ctx.move(to: CGPoint(x: pageX + pageW * 0.18, y: pageY + pageH * 0.66))
  ctx.addLine(to: CGPoint(x: pageX + pageW * 0.80, y: pageY + pageH * 0.66))
  ctx.strokePath()

  // Minimalist geometric V / diagram graph (Mermaid + UML)
  let leftNode = CGPoint(x: pageX + pageW * 0.28, y: pageY + pageH * 0.44)
  let rightNode = CGPoint(x: pageX + pageW * 0.72, y: pageY + pageH * 0.44)
  let bottomNode = CGPoint(x: pageX + pageW * 0.50, y: pageY + pageH * 0.20)

  ctx.setStrokeColor(CGColor(red: 0.42, green: 0.68, blue: 0.98, alpha: 0.95))
  ctx.setLineWidth(stroke * 0.85)
  ctx.move(to: leftNode)
  ctx.addLine(to: bottomNode)
  ctx.addLine(to: rightNode)
  ctx.strokePath()

  ctx.setStrokeColor(CGColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 0.55))
  ctx.setLineWidth(stroke * 0.55)
  ctx.move(to: leftNode)
  ctx.addLine(to: rightNode)
  ctx.strokePath()

  // Diagram nodes
  let r = s * 0.042
  for (pt, color) in [
    (leftNode, CGColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1.0)),
    (rightNode, CGColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1.0)),
    (bottomNode, CGColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 1.0)),
  ] {
    let dotRect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
    ctx.setFillColor(color)
    ctx.fillEllipse(in: dotRect)
  }

  ctx.restoreGState()

  // Hairline inner rim
  ctx.addPath(tilePath)
  ctx.setStrokeColor(CGColor(gray: 0.0, alpha: 0.08))
  ctx.setLineWidth(max(1.0, s * 0.004))
  ctx.strokePath()

  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}

let specs: [(size: Int, scale: Int, filename: String)] = [
  (16, 1, "icon_16x16.png"),
  (16, 2, "icon_16x16@2x.png"),
  (32, 1, "icon_32x32.png"),
  (32, 2, "icon_32x32@2x.png"),
  (128, 1, "icon_128x128.png"),
  (128, 2, "icon_128x128@2x.png"),
  (256, 1, "icon_256x256.png"),
  (256, 2, "icon_256x256@2x.png"),
  (512, 1, "icon_512x512.png"),
  (512, 2, "icon_512x512@2x.png"),
]

var imagesJSON: [[String: Any]] = []
for spec in specs {
  let pixelSize = spec.size * spec.scale
  let data = drawIcon(size: pixelSize)
  try data.write(to: iconsetURL.appendingPathComponent(spec.filename))
  imagesJSON.append([
    "filename": spec.filename,
    "idiom": "mac",
    "scale": "\(spec.scale)x",
    "size": "\(spec.size)x\(spec.size)",
  ])
}

let appIconContents: [String: Any] = [
  "images": imagesJSON,
  "info": ["author": "xcode", "version": 1],
]
let rootContents: [String: Any] = [
  "info": ["author": "xcode", "version": 1],
]

let appIconData = try JSONSerialization.data(withJSONObject: appIconContents, options: [.prettyPrinted, .sortedKeys])
let rootData = try JSONSerialization.data(withJSONObject: rootContents, options: [.prettyPrinted, .sortedKeys])

try appIconData.write(to: iconsetURL.appendingPathComponent("Contents.json"))
try rootData.write(to: xcassetsURL.appendingPathComponent("Contents.json"))

print("Generated AppIcon.appiconset at \(iconsetURL.path)")

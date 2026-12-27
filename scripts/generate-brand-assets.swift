import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let fileManager = FileManager.default
let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let repoDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()

let masterURL = repoDir.appendingPathComponent("Brand/source/vellum-icon-master-1024.png")
let xcassetsURL = repoDir.appendingPathComponent("Resources/Assets.xcassets", isDirectory: true)
let iconsetAssetURL = xcassetsURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
let appIconsDir = repoDir.appendingPathComponent("Brand/app-icons", isDirectory: true)
let webDir = repoDir.appendingPathComponent("Brand/web", isDirectory: true)
let socialDir = repoDir.appendingPathComponent("Brand/social", isDirectory: true)

for dir in [iconsetAssetURL, appIconsDir, webDir, socialDir] {
  try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
}

guard let masterNSImage = NSImage(contentsOf: masterURL),
  let masterCGImage = masterNSImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
else {
  fatalError("Failed to load master icon at \(masterURL.path)")
}

// Brand palette (sampled from Mid-Century V master artwork)
let parchment = CGColor(red: 0xF5 / 255.0, green: 0xED / 255.0, blue: 0xE1 / 255.0, alpha: 1.0)
let terracotta = CGColor(red: 0xDF / 255.0, green: 0x63 / 255.0, blue: 0x37 / 255.0, alpha: 1.0)
let charcoal = CGColor(red: 0x2A / 255.0, green: 0x33 / 255.0, blue: 0x2D / 255.0, alpha: 1.0)
let ochre = CGColor(red: 0xE1 / 255.0, green: 0xA9 / 255.0, blue: 0x40 / 255.0, alpha: 1.0)
let mutedInk = CGColor(red: 0x56 / 255.0, green: 0x5C / 255.0, blue: 0x57 / 255.0, alpha: 1.0)

func makeBitmapContext(width: Int, height: Int, hasAlpha: Bool) -> CGContext {
  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
  let bitmapInfo: UInt32 = hasAlpha
    ? CGImageAlphaInfo.premultipliedLast.rawValue
    : CGImageAlphaInfo.noneSkipLast.rawValue
  guard let ctx = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: bitmapInfo
  ) else {
    fatalError("Failed to create CGContext \(width)x\(height)")
  }
  ctx.interpolationQuality = .high
  ctx.setShouldAntialias(true)
  ctx.setAllowsAntialiasing(true)
  return ctx
}

func writePNG(_ image: CGImage, to url: URL, hasAlpha: Bool) throws {
  let targetImage: CGImage
  if !hasAlpha {
    // Re-render into an RGBX (no-alpha) context so ImageIO encodes an opaque PNG (no alpha channel).
    let ctx = makeBitmapContext(width: image.width, height: image.height, hasAlpha: false)
    let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    ctx.setFillColor(parchment)
    ctx.fill(rect)
    ctx.draw(image, in: rect)
    targetImage = ctx.makeImage()!
  } else {
    targetImage = image
  }

  guard let dest = CGImageDestinationCreateWithURL(
    url as CFURL,
    UTType.png.identifier as CFString,
    1,
    nil
  ) else {
    fatalError("Failed to create PNG destination for \(url.lastPathComponent)")
  }
  CGImageDestinationAddImage(dest, targetImage, nil)
  guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to write PNG \(url.lastPathComponent)")
  }
}

func renderFullBleed(size: Int) -> CGImage {
  let ctx = makeBitmapContext(width: size, height: size, hasAlpha: false)
  let rect = CGRect(x: 0, y: 0, width: size, height: size)
  ctx.setFillColor(parchment)
  ctx.fill(rect)
  ctx.draw(masterCGImage, in: rect)
  return ctx.makeImage()!
}

func drawSquircle(in ctx: CGContext, rect: CGRect, drawShadow: Bool) {
  let cornerRadius = rect.width * 0.2237
  let tilePath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

  if drawShadow {
    ctx.saveGState()
    ctx.setShadow(
      offset: CGSize(width: 0, height: -rect.height * 0.02),
      blur: rect.width * 0.052,
      color: CGColor(red: 0.1, green: 0.08, blue: 0.05, alpha: 0.22)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(parchment)
    ctx.fillPath()
    ctx.restoreGState()
  }

  ctx.saveGState()
  ctx.addPath(tilePath)
  ctx.clip()
  // Scale artwork slightly inward (1.06x) so the V fills the HIG squircle with balanced presence.
  let zoom: CGFloat = 1.08
  let dw = rect.width * zoom
  let dh = rect.height * zoom
  let drawRect = CGRect(
    x: rect.midX - dw / 2,
    y: rect.midY - dh / 2,
    width: dw,
    height: dh
  )
  ctx.draw(masterCGImage, in: drawRect)
  ctx.restoreGState()

  ctx.addPath(tilePath)
  ctx.setStrokeColor(CGColor(red: 0.16, green: 0.14, blue: 0.11, alpha: 0.09))
  ctx.setLineWidth(max(1.0, rect.width * 0.0045))
  ctx.strokePath()
}

func renderMacOSSquircle(size: Int) -> CGImage {
  let s = CGFloat(size)
  let ctx = makeBitmapContext(width: size, height: size, hasAlpha: true)
  let inset = s * 0.098
  let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
  drawSquircle(in: ctx, rect: tileRect, drawShadow: true)
  return ctx.makeImage()!
}

func drawAttributedText(
  _ text: String,
  in ctx: CGContext,
  font: NSFont,
  color: CGColor,
  origin: CGPoint,
  maxWidth: CGFloat? = nil,
  lineSpacing: CGFloat = 4,
  tracking: CGFloat = 0
) {
  let nsColor = NSColor(cgColor: color) ?? .black
  let paragraph = NSMutableParagraphStyle()
  paragraph.lineSpacing = lineSpacing
  let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: nsColor,
    .paragraphStyle: paragraph,
    .kern: tracking,
  ]
  let attributed = NSAttributedString(string: text, attributes: attrs)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
  if let maxWidth {
    let rect = CGRect(x: origin.x, y: origin.y - 160, width: maxWidth, height: 220)
    attributed.draw(in: rect)
  } else {
    attributed.draw(at: origin)
  }
  NSGraphicsContext.restoreGraphicsState()
}

func renderSocialBanner(width: Int, height: Int, variant: String) -> CGImage {
  let w = CGFloat(width)
  let h = CGFloat(height)
  let ctx = makeBitmapContext(width: width, height: height, hasAlpha: false)

  // Warm parchment background
  ctx.setFillColor(parchment)
  ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

  // Mid-century geometric right-side ribbon motif (subtle, crisp, balanced)
  let barH = max(8.0, h * 0.016)
  ctx.setFillColor(terracotta)
  ctx.fill(CGRect(x: 0, y: 0, width: w * 0.56, height: barH))
  ctx.setFillColor(ochre)
  ctx.fill(CGRect(x: w * 0.56, y: 0, width: w * 0.14, height: barH))
  ctx.setFillColor(charcoal)
  ctx.fill(CGRect(x: w * 0.70, y: 0, width: w * 0.30, height: barH))

  // Subtle decorative mid-century diagonal wedge at far right
  ctx.saveGState()
  let wedgeAlpha: CGFloat = 0.08
  ctx.setFillColor(CGColor(red: 0xDF / 255.0, green: 0x63 / 255.0, blue: 0x37 / 255.0, alpha: wedgeAlpha))
  ctx.move(to: CGPoint(x: w * 0.84, y: h))
  ctx.addLine(to: CGPoint(x: w, y: h))
  ctx.addLine(to: CGPoint(x: w, y: barH))
  ctx.addLine(to: CGPoint(x: w * 0.94, y: barH))
  ctx.closePath()
  ctx.fillPath()
  ctx.restoreGState()

  let isXHeader = variant == "x-header"
  let iconSize: CGFloat = isXHeader ? h * 0.44 : h * 0.44
  let iconX: CGFloat = isXHeader ? w * 0.24 : w * 0.095
  let iconY: CGFloat = (h - iconSize) / 2 + barH * 0.35
  drawSquircle(in: ctx, rect: CGRect(x: iconX, y: iconY, width: iconSize, height: iconSize), drawShadow: true)

  let textX = iconX + iconSize + (isXHeader ? 54 : 62)
  let availableW = w - textX - (isXHeader ? 120 : 88)

  let titleSize: CGFloat = isXHeader ? 92 : 104
  let subtitleSize: CGFloat = isXHeader ? 26 : 30
  let pillSize: CGFloat = isXHeader ? 15 : 17

  let titleFont = NSFont.systemFont(ofSize: titleSize, weight: .bold)
  let subtitleFont = NSFont.systemFont(ofSize: subtitleSize, weight: .regular)
  let pillFont = NSFont.monospacedSystemFont(ofSize: pillSize, weight: .medium)

  let centerY = h / 2 + barH * 0.4
  drawAttributedText(
    "Vellum",
    in: ctx,
    font: titleFont,
    color: charcoal,
    origin: CGPoint(x: textX, y: centerY + (isXHeader ? 12 : 16)),
    tracking: -2.4
  )

  drawAttributedText(
    "Minimalist macOS reader for Markdown, HTML, Mermaid & UML.",
    in: ctx,
    font: subtitleFont,
    color: mutedInk,
    origin: CGPoint(x: textX + 2, y: centerY - (isXHeader ? 58 : 54)),
    maxWidth: availableW,
    lineSpacing: 5
  )

  drawAttributedText(
    "OFFLINE-FIRST · NATIVE MACOS",
    in: ctx,
    font: pillFont,
    color: terracotta,
    origin: CGPoint(x: textX + 2, y: centerY - (isXHeader ? 98 : 132)),
    tracking: 1.6
  )

  return ctx.makeImage()!
}

func writeICO(pngEntries: [(size: Int, data: Data)], to url: URL) throws {
  var ico = Data()
  // ICONDIR header: reserved (2), type=1 icon (2), count (2)
  func appendU16(_ v: UInt16) {
    var le = v.littleEndian
    ico.append(contentsOf: withUnsafeBytes(of: &le) { Array($0) })
  }
  func appendU32(_ v: UInt32) {
    var le = v.littleEndian
    ico.append(contentsOf: withUnsafeBytes(of: &le) { Array($0) })
  }

  appendU16(0)
  appendU16(1)
  appendU16(UInt16(pngEntries.count))

  var offset = UInt32(6 + 16 * pngEntries.count)
  for entry in pngEntries {
    let dimByte: UInt8 = entry.size >= 256 ? 0 : UInt8(entry.size)
    ico.append(dimByte) // width
    ico.append(dimByte) // height
    ico.append(0)       // palette count
    ico.append(0)       // reserved
    appendU16(1)        // color planes
    appendU16(32)       // bits per pixel
    appendU32(UInt32(entry.data.count))
    appendU32(offset)
    offset += UInt32(entry.data.count)
  }
  for entry in pngEntries {
    ico.append(entry.data)
  }
  try ico.write(to: url)
}

// 1. macOS AppIcon.appiconset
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

let tmpIconset = fileManager.temporaryDirectory.appendingPathComponent("Vellum-\(UUID().uuidString).iconset")
try fileManager.createDirectory(at: tmpIconset, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: tmpIconset) }

var imagesJSON: [[String: Any]] = []
for spec in specs {
  let pixelSize = spec.size * spec.scale
  let img = renderMacOSSquircle(size: pixelSize)
  try writePNG(img, to: iconsetAssetURL.appendingPathComponent(spec.filename), hasAlpha: true)
  try writePNG(img, to: tmpIconset.appendingPathComponent(spec.filename), hasAlpha: true)
  imagesJSON.append([
    "filename": spec.filename,
    "idiom": "mac",
    "scale": "\(spec.scale)x",
    "size": "\(spec.size)x\(spec.size)",
  ])
}

let appIconContents: [String: Any] = ["images": imagesJSON, "info": ["author": "xcode", "version": 1]]
let rootContents: [String: Any] = ["info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: appIconContents, options: [.prettyPrinted, .sortedKeys])
  .write(to: iconsetAssetURL.appendingPathComponent("Contents.json"))
try JSONSerialization.data(withJSONObject: rootContents, options: [.prettyPrinted, .sortedKeys])
  .write(to: xcassetsURL.appendingPathComponent("Contents.json"))

// 2. App Store & standalone app icons
try writePNG(renderFullBleed(size: 1024), to: appIconsDir.appendingPathComponent("appstore-1024-opaque.png"), hasAlpha: false)
try writePNG(renderMacOSSquircle(size: 1024), to: appIconsDir.appendingPathComponent("macos-squircle-1024.png"), hasAlpha: true)
try writePNG(renderMacOSSquircle(size: 512), to: appIconsDir.appendingPathComponent("macos-squircle-512.png"), hasAlpha: true)

let icnsURL = appIconsDir.appendingPathComponent("Vellum.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", tmpIconset.path, "-o", icnsURL.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
  fatalError("iconutil failed with status \(iconutil.terminationStatus)")
}

// 3. Web & favicon pack
var icoFrames: [(size: Int, data: Data)] = []
for sz in [16, 32, 48] {
  let img = renderFullBleed(size: sz)
  let outURL = webDir.appendingPathComponent("favicon-\(sz)x\(sz).png")
  try writePNG(img, to: outURL, hasAlpha: false)
  icoFrames.append((sz, try Data(contentsOf: outURL)))
}
try writeICO(pngEntries: icoFrames, to: webDir.appendingPathComponent("favicon.ico"))
try writePNG(renderFullBleed(size: 180), to: webDir.appendingPathComponent("apple-touch-icon-180x180.png"), hasAlpha: false)
try writePNG(renderFullBleed(size: 192), to: webDir.appendingPathComponent("android-chrome-192x192.png"), hasAlpha: false)
try writePNG(renderFullBleed(size: 512), to: webDir.appendingPathComponent("android-chrome-512x512.png"), hasAlpha: false)

// 4. Social media & marketing kit
try writePNG(renderFullBleed(size: 1024), to: socialDir.appendingPathComponent("avatar-1024x1024.png"), hasAlpha: false)
try writePNG(renderFullBleed(size: 400), to: socialDir.appendingPathComponent("avatar-400x400.png"), hasAlpha: false)
try writePNG(renderFullBleed(size: 240), to: socialDir.appendingPathComponent("producthunt-thumbnail-240x240.png"), hasAlpha: false)
try writePNG(renderSocialBanner(width: 1200, height: 630, variant: "og"), to: socialDir.appendingPathComponent("og-card-1200x630.png"), hasAlpha: false)
try writePNG(renderSocialBanner(width: 1280, height: 640, variant: "github"), to: socialDir.appendingPathComponent("github-social-preview-1280x640.png"), hasAlpha: false)
try writePNG(renderSocialBanner(width: 1500, height: 500, variant: "x-header"), to: socialDir.appendingPathComponent("x-header-1500x500.png"), hasAlpha: false)

print("Generated all Vellum brand, App Store, web, and social assets cleanly.")

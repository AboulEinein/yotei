#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation

// Generates Resources/AppIcon.icns from Resources/AppIconSource.png,
// scaling the opaque squircle to Apple's macOS HIG proportion (824 / 1024)
// while preserving full transparency and natural drop shadow.

let fileManager = FileManager.default
let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let sourceURL = rootURL.appendingPathComponent("Resources/AppIconSource.png")
let outputICNS = rootURL.appendingPathComponent("Resources/AppIcon.icns")

guard let sourceData = try? Data(contentsOf: sourceURL),
      let sourceRep = NSBitmapImageRep(data: sourceData),
      let sourceCG = sourceRep.cgImage else {
    fputs("Error: could not load \(sourceURL.path)\n", stderr)
    exit(1)
}

let srcW = sourceRep.pixelsWide
let srcH = sourceRep.pixelsHigh

// Measure solid-icon bounding box (alpha > 0.85) to normalize to Apple HIG 824/1024 ratio.
var minX = srcW, maxX = 0, minY = srcH, maxY = 0
for y in 0..<srcH {
    for x in 0..<srcW {
        if let color = sourceRep.colorAt(x: x, y: y), color.alphaComponent > 0.85 {
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

let solidW = max(1, maxX - minX + 1)
let solidH = max(1, maxY - minY + 1)
let solidSize = Double(max(solidW, solidH))
let centerX = Double(minX + maxX) / 2.0
let centerY = Double(minY + maxY) / 2.0

// Target: solid squircle fills 824 / 1024 (80.47%) of the icon canvas.
let targetRatio = 824.0 / 1024.0
let cropSide = min(Double(min(srcW, srcH)), solidSize / targetRatio)
let cropRect = CGRect(
    x: max(0, min(Double(srcW) - cropSide, centerX - cropSide / 2.0)),
    y: max(0, min(Double(srcH) - cropSide, centerY - cropSide / 2.0)),
    width: cropSide,
    height: cropSide
).integral

guard let croppedCG = sourceCG.cropping(to: cropRect) else {
    fputs("Error: failed to crop source image to \(cropRect)\n", stderr)
    exit(1)
}

func renderIconPNG(size: Int, to url: URL) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "YoteiIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "CGContext init failed"])
    }

    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
    ctx.draw(croppedCG, in: CGRect(x: 0, y: 0, width: size, height: size))

    guard let outCG = ctx.makeImage() else {
        throw NSError(domain: "YoteiIcon", code: 2, userInfo: [NSLocalizedDescriptionKey: "makeImage failed"])
    }
    let rep = NSBitmapImageRep(cgImage: outCG)
    rep.size = NSSize(width: size, height: size)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "YoteiIcon", code: 3, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try pngData.write(to: url)
}

let tempDir = fileManager.temporaryDirectory.appendingPathComponent("yotei-icon-\(UUID().uuidString)")
let iconsetURL = tempDir.appendingPathComponent("AppIcon.iconset")
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: tempDir) }

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, px) in entries {
    try renderIconPNG(size: px, to: iconsetURL.appendingPathComponent(filename))
}

// Optional preview output if --preview <path> is passed
if let idx = CommandLine.arguments.firstIndex(of: "--preview"), idx + 1 < CommandLine.arguments.count {
    let previewURL = URL(fileURLWithPath: CommandLine.arguments[idx + 1])
    try fileManager.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fileManager.copyItem(at: iconsetURL.appendingPathComponent("icon_512x512@2x.png"), to: previewURL)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputICNS.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fputs("Error: iconutil exited with status \(process.terminationStatus)\n", stderr)
    exit(1)
}

print("Generated \(outputICNS.path) from \(sourceURL.lastPathComponent) (crop: \(Int(cropRect.width))x\(Int(cropRect.height)) -> HIG 824/1024)")

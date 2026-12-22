#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Builds Briff Jason’s app icon, top-bar brand mark and README preview
// from the 1024px source artwork.
//
// Run from the project root:
//
//     swift scripts/make_icon.swift
//
// Or point it at another 1024px source:
//
//     swift scripts/make_icon.swift /path/to/appicon.jpg
//
// The source is a 1024 square whose rounded tile occupies x/y 60…963.
// macOS Big Sur through Sequoia’s standard app-icon grid puts an 824px body
// in the center of a 1024px canvas, leaving a 100px gutter. The body uses a
// 185.4px corner radius, and the gutter is fully transparent. The same grid
// is used for every representation in AppIcon.icns and the top-bar BrandMark
// so the icon looks consistent in the Dock, app switcher, About panel, Finder
// and the app window.

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let inputURL = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : root.appendingPathComponent("Design/AppIconSource.jpg")

let buildDirectory = root.appendingPathComponent(".build", isDirectory: true)
let iconset = buildDirectory.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsOutput = root.appendingPathComponent("BriffJason/Resources/AppIcon.icns")
let brandOutput = root.appendingPathComponent("BriffJason/Resources/BrandMark.png")
let previewOutput = root.appendingPathComponent("Screenshots/AppIcon.png")

let canvas: CGFloat = 1024
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185.4

// The tile already drawn in the supplied 1024px artwork (x/y 60…963).
// Cropping to this before placing it into the Apple grid removes its original
// gutter and lets us supply a clean transparent gutter at the standard size.
let sourceTileRect = CGRect(x: 60, y: 60, width: 904, height: 904)

func fail(_ message: String) -> Never {
    fputs("make_icon: \(message)\n", stderr)
    exit(1)
}

guard let imageSource = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
      let sourceImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
    fail("couldn’t read \(inputURL.path)")
}
guard sourceImage.width == 1024, sourceImage.height == 1024 else {
    fail("expected a 1024 × 1024 source, got \(sourceImage.width) × \(sourceImage.height)")
}
guard let tile = sourceImage.cropping(to: sourceTileRect) else {
    fail("couldn’t crop the icon tile from the source")
}

func makeIcon(size: Int) -> CGImage? {
    guard let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    context.clear(CGRect(x: 0, y: 0, width: size, height: size))
    context.interpolationQuality = .high
    context.setShouldAntialias(true)
    context.setAllowsAntialiasing(true)
    context.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)

    let bodyPath = CGPath(roundedRect: body,
                          cornerWidth: cornerRadius,
                          cornerHeight: cornerRadius,
                          transform: nil)
    context.addPath(bodyPath)
    context.clip()
    context.draw(tile, in: body)
    return context.makeImage()
}

func savePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else {
        throw NSError(domain: "JasonIcon", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Couldn’t create \(url.lastPathComponent)."])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "JasonIcon", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "Couldn’t write \(url.lastPathComponent)."])
    }
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: previewOutput.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)

let variants: [(pixels: Int, name: String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

for variant in variants {
    guard let image = makeIcon(size: variant.pixels) else {
        fail("couldn’t render \(variant.name)")
    }
    try savePNG(image, to: iconset.appendingPathComponent(variant.name))
}

guard let brand = makeIcon(size: 256) else { fail("couldn’t render BrandMark.png") }
try savePNG(brand, to: brandOutput)

guard let preview = makeIcon(size: 1024) else { fail("couldn’t render AppIcon.png") }
try savePNG(preview, to: previewOutput)

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", icnsOutput.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fail("iconutil failed") }

print("Source: \(inputURL.path)")
print("Wrote \(icnsOutput.path)")
print("Wrote \(brandOutput.path)")
print("Wrote \(previewOutput.path)")

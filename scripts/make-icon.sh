#!/bin/bash
# Renders assets/icon.svg to Support/AppIcon.icns. Run it after changing the drawing.
set -euo pipefail
cd "$(dirname "$0")/.."
set=$(mktemp -d)/AppIcon.iconset
mkdir "$set"
trap 'rm -rf "$(dirname "$set")"' EXIT
cat > "$set/../render.swift" <<'SWIFT'
import AppKit
let image = NSImage(contentsOfFile: CommandLine.arguments[1])!
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2] + "/" + name))
    }
}
SWIFT
swift "$set/../render.swift" assets/icon.svg "$set"
iconutil -c icns "$set" -o Support/AppIcon.icns

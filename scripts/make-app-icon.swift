import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: make-app-icon.swift <output.png>\n", stderr)
    exit(2)
}

let size = 1024
let bitmap = NSBitmapImageRep(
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

NSGraphicsContext.saveGraphicsState()
let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = graphics
graphics.imageInterpolation = .high

NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let background = NSBezierPath(
    roundedRect: NSRect(x: 34, y: 34, width: 956, height: 956),
    xRadius: 214,
    yRadius: 214
)
NSGradient(colors: [
    NSColor(calibratedRed: 0.05, green: 0.48, blue: 0.91, alpha: 1),
    NSColor(calibratedRed: 0.12, green: 0.73, blue: 0.75, alpha: 1)
])!.draw(in: background, angle: -42)

let house = NSBezierPath()
house.windingRule = .evenOdd
house.move(to: NSPoint(x: 176, y: 510))
house.line(to: NSPoint(x: 512, y: 790))
house.line(to: NSPoint(x: 848, y: 510))
house.line(to: NSPoint(x: 760, y: 510))
house.line(to: NSPoint(x: 760, y: 260))
house.line(to: NSPoint(x: 264, y: 260))
house.line(to: NSPoint(x: 264, y: 510))
house.close()
let door = NSBezierPath(rect: NSRect(x: 444, y: 260, width: 136, height: 210))
house.append(door)
NSColor(calibratedWhite: 1, alpha: 0.97).setFill()
house.fill()

let bolt = NSBezierPath()
bolt.move(to: NSPoint(x: 680, y: 800))
bolt.line(to: NSPoint(x: 610, y: 665))
bolt.line(to: NSPoint(x: 665, y: 665))
bolt.line(to: NSPoint(x: 620, y: 555))
bolt.line(to: NSPoint(x: 760, y: 685))
bolt.line(to: NSPoint(x: 700, y: 685))
bolt.close()
NSColor(calibratedRed: 1, green: 0.84, blue: 0.28, alpha: 1).setFill()
bolt.fill()

NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode app icon PNG\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

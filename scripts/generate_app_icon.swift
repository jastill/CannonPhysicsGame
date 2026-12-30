#!/usr/bin/env swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Generates an Apple App Store compliant 1024x1024 opaque RGB PNG icon (zero alpha channel)
// depicting a bronze siege cannon firing a glowing iron ball along a cyan ballistic arc
// toward a medieval stone castle turret with hanging iron chains.

let width = 1024
let height = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

// CGImageAlphaInfo.noneSkipLast -> opaque RGB bitmap (no transparency)
guard let ctx = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}

let fullRect = CGRect(x: 0, y: 0, width: width, height: height)

// 1. Rich twilight-to-amber sky gradient (bottom-up CoreGraphics coords: y=0 is bottom, y=1024 is top)
let skyColors = [
    color(0.95, 0.56, 0.24), // Warm horizon amber
    color(0.32, 0.44, 0.72), // Dusk cobalt
    color(0.11, 0.21, 0.44), // Deep royal blue
    color(0.06, 0.11, 0.26)  // Zenith navy
] as CFArray
let skyGrad = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.34, 0.72, 1.0])!
ctx.drawLinearGradient(skyGrad, start: CGPoint(x: 512, y: 180), end: CGPoint(x: 512, y: 1024), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

// Subtle radial sun glow behind castle horizon
let sunGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(1.0, 0.78, 0.36, 0.65), color(1.0, 0.55, 0.18, 0.22), color(1.0, 0.50, 0.15, 0.0)] as CFArray,
    locations: [0.0, 0.45, 1.0]
)!
ctx.drawRadialGradient(sunGlow, startCenter: CGPoint(x: 680, y: 340), startRadius: 10, endCenter: CGPoint(x: 680, y: 340), endRadius: 420, options: [])

// 2. Layered emerald battlefield hills
ctx.saveGState()
let backHill = CGMutablePath()
backHill.move(to: CGPoint(x: 0, y: 0))
backHill.addLine(to: CGPoint(x: 0, y: 330))
backHill.addQuadCurve(to: CGPoint(x: 1024, y: 350), control: CGPoint(x: 540, y: 460))
backHill.addLine(to: CGPoint(x: 1024, y: 0))
backHill.closeSubpath()
ctx.addPath(backHill)
ctx.clip()
let backHillGrad = CGGradient(colorsSpace: colorSpace, colors: [color(0.11, 0.24, 0.14), color(0.20, 0.38, 0.21)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(backHillGrad, start: CGPoint(x: 512, y: 0), end: CGPoint(x: 512, y: 440), options: [])
ctx.restoreGState()

ctx.saveGState()
let frontHill = CGMutablePath()
frontHill.move(to: CGPoint(x: 0, y: 0))
frontHill.addLine(to: CGPoint(x: 0, y: 270))
frontHill.addQuadCurve(to: CGPoint(x: 1024, y: 170), control: CGPoint(x: 340, y: 330))
frontHill.addLine(to: CGPoint(x: 1024, y: 0))
frontHill.closeSubpath()
ctx.addPath(frontHill)
ctx.clip()
let frontHillGrad = CGGradient(colorsSpace: colorSpace, colors: [color(0.08, 0.18, 0.10), color(0.19, 0.37, 0.17)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(frontHillGrad, start: CGPoint(x: 512, y: 0), end: CGPoint(x: 512, y: 310), options: [])
ctx.restoreGState()

// 3. Stylized medieval stone castle tower + hanging iron chain on right
func drawStoneBlock(_ rect: CGRect, fill: CGColor, highlight: CGColor) {
    let path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    ctx.setFillColor(fill)
    ctx.addPath(path)
    ctx.fillPath()

    ctx.setStrokeColor(color(0.16, 0.17, 0.20, 0.72))
    ctx.setLineWidth(4)
    ctx.addPath(path)
    ctx.strokePath()

    // Crisp top bevel highlight
    ctx.setStrokeColor(highlight)
    ctx.setLineWidth(3)
    ctx.move(to: CGPoint(x: rect.minX + 6, y: rect.maxY - 3))
    ctx.addLine(to: CGPoint(x: rect.maxX - 6, y: rect.maxY - 3))
    ctx.strokePath()
}

// Castle base courses (shifted right-center, y = 320..660)
let stoneLight = color(0.80, 0.77, 0.71)
let stoneMid   = color(0.67, 0.65, 0.61)
let stoneDark  = color(0.50, 0.52, 0.56)
let stressGlow = color(0.98, 0.44, 0.14) // Subtle educational stress-heatmap accent on impact block!
let highlight  = color(1.0, 0.98, 0.93, 0.42)

// Main tower piers
for row in 0..<4 {
    let y = CGFloat(320 + row * 62)
    drawStoneBlock(CGRect(x: 620, y: y, width: 76, height: 60), fill: row == 0 ? stoneDark : stoneMid, highlight: highlight)
    drawStoneBlock(CGRect(x: 784, y: y, width: 76, height: 60), fill: row == 0 ? stoneDark : stoneMid, highlight: highlight)
}
// Oak lintel beam spanning the piers
let oakMat = color(0.56, 0.36, 0.19)
drawStoneBlock(CGRect(x: 604, y: 568, width: 272, height: 42), fill: oakMat, highlight: color(0.88, 0.68, 0.44, 0.45))

// Upper battlement parapet with stress-glowing center merlon
drawStoneBlock(CGRect(x: 620, y: 612, width: 68, height: 74), fill: stoneLight, highlight: highlight)
drawStoneBlock(CGRect(x: 792, y: 612, width: 68, height: 74), fill: stoneLight, highlight: highlight)
drawStoneBlock(CGRect(x: 606, y: 688, width: 268, height: 42), fill: stoneMid, highlight: highlight)
// Merlons
drawStoneBlock(CGRect(x: 618, y: 732, width: 58, height: 50), fill: stoneLight, highlight: highlight)
drawStoneBlock(CGRect(x: 711, y: 732, width: 58, height: 50), fill: stressGlow, highlight: color(1.0, 0.90, 0.45, 0.7))
drawStoneBlock(CGRect(x: 804, y: 732, width: 58, height: 50), fill: stoneLight, highlight: highlight)

// Hanging iron chain + suspended iron block inside the gate archway
ctx.setStrokeColor(color(0.15, 0.17, 0.21))
ctx.setLineWidth(8)
for link in 0..<4 {
    let ly = CGFloat(540 - link * 28)
    let linkRect = CGRect(x: 730, y: ly, width: 20, height: 32)
    ctx.strokeEllipse(in: linkRect)
}
drawStoneBlock(CGRect(x: 706, y: 392, width: 68, height: 68), fill: color(0.24, 0.27, 0.32), highlight: color(0.62, 0.68, 0.78, 0.55))

// 4. Vibrant cyan RK4 ballistic trajectory arc + flying glowing cannonball!
let arcPoints: [CGPoint] = [
    CGPoint(x: 368, y: 454),
    CGPoint(x: 416, y: 526),
    CGPoint(x: 472, y: 594),
    CGPoint(x: 536, y: 650),
    CGPoint(x: 606, y: 690),
    CGPoint(x: 678, y: 712)
]
for (idx, pt) in arcPoints.enumerated() {
    let r = CGFloat(10 + idx * 1)
    let glow = CGGradient(
        colorsSpace: colorSpace,
        colors: [color(0.32, 0.96, 1.0, 0.95), color(0.10, 0.80, 1.0, 0.35), color(0.10, 0.80, 1.0, 0.0)] as CFArray,
        locations: [0.0, 0.5, 1.0]
    )!
    ctx.drawRadialGradient(glow, startCenter: pt, startRadius: 2, endCenter: pt, endRadius: r * 2.5, options: [])
    ctx.setFillColor(color(0.75, 0.99, 1.0))
    ctx.fillEllipse(in: CGRect(x: pt.x - r * 0.7, y: pt.y - r * 0.7, width: r * 1.4, height: r * 1.4))
}

// Flying forged-iron cannonball near apex
let ballCenter = CGPoint(x: 540, y: 654)
let ballR: CGFloat = 46
let ballGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(1.0, 0.65, 0.16, 0.65), color(0.18, 0.90, 1.0, 0.28), color(0.18, 0.90, 1.0, 0.0)] as CFArray,
    locations: [0.0, 0.5, 1.0]
)!
ctx.drawRadialGradient(ballGlow, startCenter: ballCenter, startRadius: 20, endCenter: ballCenter, endRadius: 96, options: [])

ctx.saveGState()
ctx.addEllipse(in: CGRect(x: ballCenter.x - ballR, y: ballCenter.y - ballR, width: ballR * 2, height: ballR * 2))
ctx.clip()
let ballGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(0.65, 0.70, 0.78), color(0.24, 0.27, 0.32), color(0.08, 0.09, 0.12)] as CFArray,
    locations: [0.0, 0.45, 1.0]
)!
ctx.drawRadialGradient(
    ballGrad,
    startCenter: CGPoint(x: ballCenter.x - 16, y: ballCenter.y + 18),
    startRadius: 3,
    endCenter: ballCenter,
    endRadius: ballR * 1.15,
    options: [.drawsAfterEndLocation]
)
ctx.restoreGState()

// Crisp fiery muzzle flash spark burst
let muzzleTip = CGPoint(x: 348, y: 422)
let flashGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(1.0, 0.96, 0.72, 0.95), color(1.0, 0.56, 0.12, 0.68), color(0.95, 0.22, 0.05, 0.0)] as CFArray,
    locations: [0.0, 0.42, 1.0]
)!
ctx.drawRadialGradient(flashGrad, startCenter: muzzleTip, startRadius: 6, endCenter: muzzleTip, endRadius: 118, options: [])

// 5. Detailed foreground bronze & brass siege cannon + oak spoked wheel
ctx.saveGState()
// Cannon barrel pivot around trunnion (230, 310), angled +42 degrees up-right
ctx.translateBy(x: 230, y: 310)
ctx.rotate(by: 0.72) // ~41.2 deg

// Tapered bronze barrel silhouette
let barrelPath = CGMutablePath()
barrelPath.move(to: CGPoint(x: -135, y: -68))
barrelPath.addLine(to: CGPoint(x: 155, y: -46))
barrelPath.addLine(to: CGPoint(x: 165, y: -54))
barrelPath.addLine(to: CGPoint(x: 185, y: -54))
barrelPath.addLine(to: CGPoint(x: 185, y: 54))
barrelPath.addLine(to: CGPoint(x: 165, y: 54))
barrelPath.addLine(to: CGPoint(x: 155, y: 46))
barrelPath.addLine(to: CGPoint(x: -135, y: 68))
barrelPath.closeSubpath()

// Drop shadow under barrel
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 8, height: -14), blur: 22, color: color(0, 0, 0, 0.55))
ctx.addPath(barrelPath)
ctx.setFillColor(color(0.20, 0.18, 0.15))
ctx.fillPath()
ctx.restoreGState()

// Cylindrical bronze metallic gradient across barrel
ctx.saveGState()
ctx.addPath(barrelPath)
ctx.clip()
let bronzeGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        color(0.11, 0.10, 0.09),
        color(0.32, 0.28, 0.22),
        color(0.76, 0.65, 0.44),
        color(0.36, 0.31, 0.24),
        color(0.14, 0.13, 0.11)
    ] as CFArray,
    locations: [0.0, 0.26, 0.66, 0.84, 1.0]
)!
ctx.drawLinearGradient(bronzeGrad, start: CGPoint(x: 0, y: -72), end: CGPoint(x: 0, y: 72), options: [])
ctx.restoreGState()

// Cascabel breech knob at rear
ctx.setFillColor(color(0.24, 0.21, 0.17))
ctx.fillEllipse(in: CGRect(x: -178, y: -56, width: 88, height: 112))
ctx.setFillColor(color(0.84, 0.66, 0.28))
ctx.fillEllipse(in: CGRect(x: -206, y: -26, width: 52, height: 52))

// Gold/brass reinforcing bands along the barrel
for (bx, halfH): (CGFloat, CGFloat) in [(-86, 67), (16, 59), (112, 51), (168, 56)] {
    let bandRect = CGRect(x: bx - 10, y: -halfH, width: 20, height: halfH * 2)
    let bandPath = CGPath(roundedRect: bandRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
    ctx.saveGState()
    ctx.addPath(bandPath)
    ctx.clip()
    let brassGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [color(0.45, 0.32, 0.10), color(0.96, 0.82, 0.38), color(0.58, 0.42, 0.14)] as CFArray,
        locations: [0.0, 0.62, 1.0]
    )!
    ctx.drawLinearGradient(brassGrad, start: CGPoint(x: bx, y: -halfH), end: CGPoint(x: bx, y: halfH), options: [])
    ctx.restoreGState()
}

// Dark bore interior ellipse at muzzle face
ctx.setFillColor(color(0.05, 0.05, 0.06))
ctx.fillEllipse(in: CGRect(x: 172, y: -36, width: 24, height: 72))
ctx.restoreGState()

// Heavy oak artillery carriage cheek & trail
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 4, height: -10), blur: 16, color: color(0, 0, 0, 0.5))
let carriage = CGMutablePath()
carriage.move(to: CGPoint(x: 68, y: 120))
carriage.addLine(to: CGPoint(x: 325, y: 150))
carriage.addLine(to: CGPoint(x: 335, y: 270))
carriage.addLine(to: CGPoint(x: 195, y: 295))
carriage.addLine(to: CGPoint(x: 54, y: 185))
carriage.closeSubpath()
ctx.addPath(carriage)
ctx.setFillColor(color(0.46, 0.28, 0.14))
ctx.fillPath()
ctx.setStrokeColor(color(0.20, 0.11, 0.05))
ctx.setLineWidth(7)
ctx.addPath(carriage)
ctx.strokePath()
ctx.restoreGState()

// Spoked iron-rimmed artillery wheel in foreground
let wheelCenter = CGPoint(x: 256, y: 205)
let wheelR: CGFloat = 114

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 6, height: -12), blur: 18, color: color(0, 0, 0, 0.55))
// 8 wooden spokes
ctx.setStrokeColor(color(0.58, 0.37, 0.19))
ctx.setLineWidth(14)
for s in 0..<8 {
    let a = CGFloat(s) * (.pi / 4.0)
    ctx.move(to: wheelCenter)
    ctx.addLine(to: CGPoint(x: wheelCenter.x + cos(a) * (wheelR - 14), y: wheelCenter.y + sin(a) * (wheelR - 14)))
}
ctx.strokePath()

// Wooden felloe rim
ctx.setStrokeColor(color(0.54, 0.34, 0.17))
ctx.setLineWidth(24)
ctx.strokeEllipse(in: CGRect(x: wheelCenter.x - wheelR + 14, y: wheelCenter.y - wheelR + 14, width: (wheelR - 14) * 2, height: (wheelR - 14) * 2))

// Forged iron outer tire
ctx.setStrokeColor(color(0.18, 0.20, 0.24))
ctx.setLineWidth(14)
ctx.strokeEllipse(in: CGRect(x: wheelCenter.x - wheelR, y: wheelCenter.y - wheelR, width: wheelR * 2, height: wheelR * 2))

// Brass center hubcap
ctx.setFillColor(color(0.18, 0.20, 0.24))
ctx.fillEllipse(in: CGRect(x: wheelCenter.x - 32, y: wheelCenter.y - 32, width: 64, height: 64))
ctx.setFillColor(color(0.86, 0.68, 0.30))
ctx.fillEllipse(in: CGRect(x: wheelCenter.x - 16, y: wheelCenter.y - 16, width: 32, height: 32))
ctx.restoreGState()

// Export as exact 1024x1024 opaque RGB PNG
guard let cgImage = ctx.makeImage() else { fatalError("Failed to create CGImage") }
let outPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "CannonSiege/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let outURL = URL(fileURLWithPath: outPath)

guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Failed to create PNG destination at \(outPath)")
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to write PNG")
}
print("Generated opaque 1024x1024 App Icon at \(outPath)")

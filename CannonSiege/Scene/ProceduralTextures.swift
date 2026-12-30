import UIKit
import SceneKit

/// Generates crisp procedural PBR textures using CoreGraphics so the app needs zero external assets.
@MainActor
final class ProceduralTextures {
    static let shared = ProceduralTextures()

    private var materialCache: [BlockMaterial: UIImage] = [:]
    private var crackedCache: [String: UIImage] = [:]
    private var groundImage: UIImage?
    private var skyImage: UIImage?
    private var smokePuffImage: UIImage?

    private init() {}

    func diffuseTexture(for material: BlockMaterial) -> UIImage {
        if let cached = materialCache[material] {
            return cached
        }
        let img = renderMaterialTexture(material)
        materialCache[material] = img
        return img
    }

    /// Returns a procedurally cracked version of a material texture (stage 1 = hairline cracks, stage 2 = heavy fractures).
    func crackedTexture(for material: BlockMaterial, stage: Int) -> UIImage {
        guard stage > 0 else { return diffuseTexture(for: material) }
        let clampedStage = min(2, stage)
        let key = "\(material.rawValue)_\(clampedStage)"
        if let cached = crackedCache[key] {
            return cached
        }

        let base = diffuseTexture(for: material)
        let size = base.size
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            base.draw(at: .zero)
            let cg = ctx.cgContext

            // Subtle dark stress bruising around crack center
            cg.setFillColor(UIColor(white: 0.0, alpha: clampedStage == 2 ? 0.20 : 0.09).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            let primaryLines: [[CGPoint]]
            let secondaryLines: [[CGPoint]]

            if material.failureMode == .snapAndSplinter {
                // Wood grain longitudinal splits + jagged cross-grain snap fracture across center
                primaryLines = [
                    [CGPoint(x: 128, y: 12), CGPoint(x: 120, y: 74), CGPoint(x: 138, y: 128), CGPoint(x: 122, y: 184), CGPoint(x: 132, y: 244)],
                    [CGPoint(x: 24, y: 84), CGPoint(x: 122, y: 88), CGPoint(x: 226, y: 80)],
                    [CGPoint(x: 34, y: 172), CGPoint(x: 130, y: 168), CGPoint(x: 232, y: 176)]
                ]
                secondaryLines = [
                    [CGPoint(x: 108, y: 18), CGPoint(x: 118, y: 126), CGPoint(x: 106, y: 238)],
                    [CGPoint(x: 146, y: 22), CGPoint(x: 138, y: 130), CGPoint(x: 152, y: 236)],
                    [CGPoint(x: 12, y: 128), CGPoint(x: 128, y: 132), CGPoint(x: 244, y: 124)]
                ]
            } else {
                primaryLines = [
                    [CGPoint(x: 128, y: 128), CGPoint(x: 92, y: 98), CGPoint(x: 56, y: 74), CGPoint(x: 18, y: 34)],
                    [CGPoint(x: 128, y: 128), CGPoint(x: 164, y: 102), CGPoint(x: 204, y: 76), CGPoint(x: 242, y: 40)],
                    [CGPoint(x: 128, y: 128), CGPoint(x: 146, y: 170), CGPoint(x: 174, y: 210), CGPoint(x: 208, y: 250)],
                    [CGPoint(x: 128, y: 128), CGPoint(x: 90, y: 162), CGPoint(x: 52, y: 196), CGPoint(x: 20, y: 244)]
                ]
                secondaryLines = [
                    [CGPoint(x: 92, y: 98), CGPoint(x: 108, y: 52), CGPoint(x: 126, y: 8)],
                    [CGPoint(x: 164, y: 102), CGPoint(x: 210, y: 126), CGPoint(x: 252, y: 148)],
                    [CGPoint(x: 90, y: 162), CGPoint(x: 42, y: 146), CGPoint(x: 6, y: 132)],
                    [CGPoint(x: 146, y: 170), CGPoint(x: 112, y: 216), CGPoint(x: 98, y: 254)]
                ]
            }

            let drawSet = clampedStage >= 2 ? (primaryLines + secondaryLines) : primaryLines
            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            // Crisp dark fissure
            cg.setStrokeColor(UIColor(white: 0.05, alpha: clampedStage == 2 ? 0.90 : 0.72).cgColor)
            cg.setLineWidth(clampedStage == 2 ? 4.5 : 2.8)
            for poly in drawSet {
                guard let first = poly.first else { continue }
                cg.move(to: first)
                for pt in poly.dropFirst() { cg.addLine(to: pt) }
            }
            cg.strokePath()

            // Faint edge highlight for 3D crack relief
            cg.setStrokeColor(UIColor(white: 1.0, alpha: 0.22).cgColor)
            cg.setLineWidth(1.2)
            for poly in drawSet {
                guard let first = poly.first else { continue }
                cg.move(to: CGPoint(x: first.x + 2, y: first.y + 1))
                for pt in poly.dropFirst() { cg.addLine(to: CGPoint(x: pt.x + 2, y: pt.y + 1)) }
            }
            cg.strokePath()
        }

        crackedCache[key] = img
        return img
    }

    func groundTexture() -> UIImage {
        if let cached = groundImage { return cached }
        let size = CGSize(width: 512, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            // Lush muted highland grass base
            cg.setFillColor(UIColor(red: 0.27, green: 0.42, blue: 0.22, alpha: 1.0).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            // Subtle natural soil & turf mottling
            var seed: UInt64 = 4219
            for _ in 0..<2400 {
                seed = seed &* 6364136223846793005 &+ 1
                let x = CGFloat((seed >> 16) % 512)
                seed = seed &* 6364136223846793005 &+ 1
                let y = CGFloat((seed >> 16) % 512)
                seed = seed &* 6364136223846793005 &+ 1
                let shade = CGFloat((seed >> 24) % 100) / 100.0
                let r = 0.22 + shade * 0.14
                let g = 0.35 + shade * 0.16
                let b = 0.17 + shade * 0.10
                cg.setFillColor(UIColor(red: r, green: g, blue: b, alpha: 0.55).cgColor)
                cg.fill(CGRect(x: x, y: y, width: 6, height: 6))
            }

            // Subtle field grid lines (helps judge distance & scale visually)
            cg.setStrokeColor(UIColor(white: 1.0, alpha: 0.08).cgColor)
            cg.setLineWidth(2)
            cg.stroke(CGRect(x: 1, y: 1, width: 510, height: 510))
        }
        groundImage = image
        return image
    }

    func skyGradientImage() -> UIImage {
        if let cached = skyImage { return cached }
        let size = CGSize(width: 64, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let colors = [
                UIColor(red: 0.11, green: 0.24, blue: 0.48, alpha: 1.0).cgColor,
                UIColor(red: 0.32, green: 0.56, blue: 0.82, alpha: 1.0).cgColor,
                UIColor(red: 0.72, green: 0.84, blue: 0.94, alpha: 1.0).cgColor,
                UIColor(red: 0.88, green: 0.86, blue: 0.80, alpha: 1.0).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.38, 0.72, 1.0]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
        }
        skyImage = image
        return image
    }

    /// Soft radial alpha-feathered circular puff for wispy smoke and masonry dust.
    func smokePuffTexture() -> UIImage {
        if let cached = smokePuffImage { return cached }
        let size = CGSize(width: 64, height: 64)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let colors = [
                UIColor(white: 1.0, alpha: 0.85).cgColor,
                UIColor(white: 0.96, alpha: 0.42).cgColor,
                UIColor(white: 0.90, alpha: 0.0).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.45, 1.0]) {
                ctx.cgContext.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: size.width * 0.5,
                    options: []
                )
            }
        }
        smokePuffImage = image
        return image
    }

    private func renderMaterialTexture(_ material: BlockMaterial) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(material.baseColor.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            switch material {
            case .limestone:
                drawAshlarStone(cg: cg, size: size, mortarColor: UIColor(white: 0.35, alpha: 0.55), rows: 4, seed: 101)
            case .granite:
                drawGraniteSpeckle(cg: cg, size: size, seed: 202)
                drawAshlarStone(cg: cg, size: size, mortarColor: UIColor(white: 0.18, alpha: 0.65), rows: 3, seed: 203)
            case .brick:
                drawBrickPattern(cg: cg, size: size)
            case .oakTimber:
                drawWoodGrain(cg: cg, size: size)
            case .castIron:
                drawForgedIron(cg: cg, size: size)
            case .reinforcedStone:
                drawAshlarStone(cg: cg, size: size, mortarColor: UIColor(white: 0.25, alpha: 0.6), rows: 3, seed: 309)
                drawIronStraps(cg: cg, size: size)
            }
        }
    }

    private func drawAshlarStone(cg: CGContext, size: CGSize, mortarColor: UIColor, rows: Int, seed: UInt64) {
        var rng = seed
        let rowH = size.height / CGFloat(rows)
        for r in 0..<rows {
            let y = CGFloat(r) * rowH
            let cols = 2
            let colW = size.width / CGFloat(cols)
            let offset: CGFloat = (r % 2 == 0) ? 0 : colW * 0.5
            for c in -1...cols {
                let x = CGFloat(c) * colW + offset
                rng = rng &* 6364136223846793005 &+ 1
                let delta = CGFloat(Int((rng >> 20) % 24) - 12) / 255.0
                let rect = CGRect(x: x + 2, y: y + 2, width: colW - 4, height: rowH - 4)
                cg.setFillColor(UIColor(white: delta > 0 ? 1.0 : 0.0, alpha: abs(delta) * 2.2).cgColor)
                cg.fill(rect)

                // Subtle chisel highlight on top edge
                cg.setStrokeColor(UIColor(white: 1.0, alpha: 0.14).cgColor)
                cg.setLineWidth(2)
                cg.move(to: CGPoint(x: rect.minX, y: rect.minY + 1))
                cg.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 1))
                cg.strokePath()
            }
        }
        // Mortar seams
        cg.setStrokeColor(mortarColor.cgColor)
        cg.setLineWidth(4)
        for r in 0...rows {
            let y = CGFloat(r) * rowH
            cg.move(to: CGPoint(x: 0, y: y))
            cg.addLine(to: CGPoint(x: size.width, y: y))
        }
        cg.strokePath()
    }

    private func drawGraniteSpeckle(cg: CGContext, size: CGSize, seed: UInt64) {
        var rng = seed
        for _ in 0..<1800 {
            rng = rng &* 6364136223846793005 &+ 1
            let x = CGFloat((rng >> 16) % 256)
            rng = rng &* 6364136223846793005 &+ 1
            let y = CGFloat((rng >> 16) % 256)
            rng = rng &* 6364136223846793005 &+ 1
            let bright = (rng & 1) == 0
            cg.setFillColor(UIColor(white: bright ? 0.85 : 0.12, alpha: 0.25).cgColor)
            cg.fill(CGRect(x: x, y: y, width: 2.5, height: 2.5))
        }
    }

    private func drawBrickPattern(cg: CGContext, size: CGSize) {
        let rows = 8
        let cols = 4
        let rowH = size.height / CGFloat(rows)
        let colW = size.width / CGFloat(cols)
        cg.setFillColor(UIColor(red: 0.78, green: 0.75, blue: 0.69, alpha: 1.0).cgColor)
        cg.fill(CGRect(origin: .zero, size: size))

        var rng: UInt64 = 7711
        for r in 0..<rows {
            let offset: CGFloat = (r % 2 == 0) ? 0 : colW * 0.5
            for c in -1...cols {
                rng = rng &* 6364136223846793005 &+ 1
                let v = CGFloat((rng >> 18) % 20) / 255.0
                let brickColor = UIColor(red: 0.62 + v, green: 0.28 + v * 0.6, blue: 0.21 + v * 0.4, alpha: 1.0)
                cg.setFillColor(brickColor.cgColor)
                let rect = CGRect(x: CGFloat(c) * colW + offset + 2, y: CGFloat(r) * rowH + 2, width: colW - 4, height: rowH - 4)
                cg.fill(rect)
            }
        }
    }

    private func drawWoodGrain(cg: CGContext, size: CGSize) {
        var rng: UInt64 = 9901
        for y in stride(from: CGFloat(0), to: size.height, by: 3) {
            rng = rng &* 6364136223846793005 &+ 1
            let alpha = 0.06 + CGFloat((rng >> 20) % 12) / 100.0
            let dark = (rng & 2) == 0
            cg.setStrokeColor(UIColor(white: dark ? 0.1 : 0.9, alpha: alpha).cgColor)
            cg.setLineWidth(2)
            cg.move(to: CGPoint(x: 0, y: y))
            cg.addLine(to: CGPoint(x: size.width, y: y + CGFloat(Int((rng >> 10) % 5) - 2)))
            cg.strokePath()
        }
        // Timber plank boundary + iron bolts
        cg.setStrokeColor(UIColor(white: 0.1, alpha: 0.45).cgColor)
        cg.setLineWidth(3)
        for y in [size.height * 0.33, size.height * 0.66] {
            cg.move(to: CGPoint(x: 0, y: y))
            cg.addLine(to: CGPoint(x: size.width, y: y))
        }
        cg.strokePath()
    }

    private func drawForgedIron(cg: CGContext, size: CGSize) {
        drawGraniteSpeckle(cg: cg, size: size, seed: 5512)
        // Border frame & rivets
        cg.setStrokeColor(UIColor(white: 0.12, alpha: 0.7).cgColor)
        cg.setLineWidth(10)
        cg.stroke(CGRect(x: 5, y: 5, width: size.width - 10, height: size.height - 10))

        cg.setFillColor(UIColor(white: 0.48, alpha: 0.85).cgColor)
        for x in [22.0, 128.0, 234.0] {
            for y in [22.0, 234.0] {
                cg.fillEllipse(in: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
            }
        }
    }

    private func drawIronStraps(cg: CGContext, size: CGSize) {
        cg.setFillColor(UIColor(red: 0.20, green: 0.22, blue: 0.25, alpha: 0.92).cgColor)
        cg.fill(CGRect(x: 0, y: 20, width: size.width, height: 22))
        cg.fill(CGRect(x: 0, y: size.height - 42, width: size.width, height: 22))

        cg.setFillColor(UIColor(white: 0.55, alpha: 0.9).cgColor)
        for x in stride(from: 24.0, to: 240.0, by: 48.0) {
            cg.fillEllipse(in: CGRect(x: x - 4, y: 27, width: 8, height: 8))
            cg.fillEllipse(in: CGRect(x: x - 4, y: size.height - 35, width: 8, height: 8))
        }
    }
}

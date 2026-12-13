import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// b brightness, c contrast, s saturation, w warmth, t green tint, f faded blacks, g grain.
struct FilterParams: Equatable {
    var b: CGFloat = 1, c: CGFloat = 1, s: CGFloat = 1
    var w: CGFloat = 0, t: CGFloat = 0, f: CGFloat = 0, g: CGFloat = 0

    func scaled(_ a: CGFloat) -> FilterParams {
        let d = FilterParams()
        return FilterParams(b: d.b + (b - d.b) * a, c: d.c + (c - d.c) * a, s: d.s + (s - d.s) * a,
                            w: d.w + (w - d.w) * a, t: d.t + (t - d.t) * a, f: d.f + (f - d.f) * a,
                            g: d.g + (g - d.g) * a)
    }

    var isNeutral: Bool { self == FilterParams() }
}

struct PhotoFilter: Identifiable {
    let id: String
    let name: String
    let params: FilterParams
}

enum Filters {
    static let all: [PhotoFilter] = [
        PhotoFilter(id: "none", name: "Gốc", params: FilterParams()),
        PhotoFilter(id: "matcha", name: "Matcha", params: FilterParams(b: 1.03, c: 0.94, s: 0.82, w: 0.15, t: 0.35, f: 0.14)),
        PhotoFilter(id: "film", name: "Film", params: FilterParams(c: 1.08, s: 0.88, w: 0.3, f: 0.18, g: 0.06)),
        PhotoFilter(id: "dreamy", name: "Mơ màng", params: FilterParams(b: 1.08, c: 0.86, s: 0.9, w: 0.12, t: -0.1, f: 0.28)),
        PhotoFilter(id: "sea", name: "Biển", params: FilterParams(c: 1.06, s: 1.12, w: -0.35, t: -0.05)),
        PhotoFilter(id: "sunset", name: "Hoàng hôn", params: FilterParams(b: 1.02, c: 1.06, s: 1.15, w: 0.55)),
        PhotoFilter(id: "mono", name: "Đen trắng", params: FilterParams(c: 1.15, s: 0, f: 0.05)),
    ]

    static func params(_ id: String, amount: Double) -> FilterParams {
        (all.first { $0.id == id } ?? all[0]).params.scaled(CGFloat(amount))
    }

    static func apply(_ p: FilterParams, to input: CIImage) -> CIImage {
        if p.isNeutral { return input }
        var img = input

        if abs(p.b - 1) > 0.001 {
            let e = CIFilter.exposureAdjust()
            e.inputImage = img
            e.ev = Float(log2(p.b))
            img = e.outputImage ?? img
        }

        let cc = CIFilter.colorControls()
        cc.inputImage = img
        cc.contrast = Float(p.c)
        cc.saturation = Float(p.s)
        cc.brightness = 0
        img = cc.outputImage ?? img

        // Warmth / tint shift, then lift the blacks for a faded look.
        let lift = p.f * 45 / 255, sc = 1 - lift
        let wr = p.w * 28 / 255 - p.t * 6 / 255
        let wg = p.t * 18 / 255
        let wb = -p.w * 28 / 255 - p.t * 6 / 255
        let m = CIFilter.colorMatrix()
        m.inputImage = img
        m.rVector = CIVector(x: sc, y: 0, z: 0, w: 0)
        m.gVector = CIVector(x: 0, y: sc, z: 0, w: 0)
        m.bVector = CIVector(x: 0, y: 0, z: sc, w: 0)
        m.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        m.biasVector = CIVector(x: wr * sc + lift, y: wg * sc + lift, z: wb * sc + lift, w: 0)
        img = m.outputImage ?? img

        if p.g > 0.001, let noise = CIFilter.randomGenerator().outputImage?.cropped(to: input.extent) {
            let gray = CIFilter.colorMatrix()
            gray.inputImage = noise
            gray.rVector = CIVector(x: 1, y: 0, z: 0, w: 0)
            gray.gVector = CIVector(x: 1, y: 0, z: 0, w: 0)
            gray.bVector = CIVector(x: 1, y: 0, z: 0, w: 0)
            gray.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            gray.biasVector = CIVector(x: 0, y: 0, z: 0, w: min(1, p.g * 2.5))
            let blend = CIFilter.softLightBlendMode()
            blend.inputImage = gray.outputImage
            blend.backgroundImage = img
            img = blend.outputImage ?? img
        }
        return img.cropped(to: input.extent)
    }
}

/// A small drawn beach scene used for the filter thumbnails.
enum SampleScene {
    static func make(size: CGSize) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 2
        return UIGraphicsImageRenderer(size: size, format: fmt).image { r in
            let c = r.cgContext
            let W = size.width, H = size.height
            let space = CGColorSpaceCreateDeviceRGB()
            func grad(_ a: UIColor, _ b: UIColor, _ y0: CGFloat, _ y1: CGFloat) {
                c.saveGState()
                c.clip(to: CGRect(x: 0, y: y0, width: W, height: y1 - y0))
                if let g = CGGradient(colorsSpace: space, colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1]) {
                    c.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
                }
                c.restoreGState()
            }
            grad(UIColor(red: 0.50, green: 0.71, blue: 0.86, alpha: 1), UIColor(red: 0.95, green: 0.86, blue: 0.75, alpha: 1), 0, H * 0.63)
            c.setFillColor(UIColor(red: 1, green: 0.95, blue: 0.84, alpha: 1).cgColor)
            c.fillEllipse(in: CGRect(x: W * 0.65, y: H * 0.33, width: W * 0.16, height: W * 0.16))
            grad(UIColor(red: 0.25, green: 0.62, blue: 0.69, alpha: 1), UIColor(red: 0.49, green: 0.78, blue: 0.77, alpha: 1), H * 0.63, H * 0.75)
            grad(UIColor(red: 0.92, green: 0.84, blue: 0.70, alpha: 1), UIColor(red: 0.79, green: 0.67, blue: 0.50, alpha: 1), H * 0.75, H)
            c.setStrokeColor(UIColor(red: 0.36, green: 0.27, blue: 0.20, alpha: 1).cgColor)
            c.setLineWidth(W * 0.025)
            c.setLineCap(.round)
            c.move(to: CGPoint(x: W * 0.16, y: H))
            c.addQuadCurve(to: CGPoint(x: W * 0.28, y: H * 0.43), control: CGPoint(x: W * 0.19, y: H * 0.67))
            c.strokePath()
            c.setFillColor(UIColor(red: 0.24, green: 0.42, blue: 0.23, alpha: 1).cgColor)
            for i in 0..<7 {
                c.saveGState()
                c.translateBy(x: W * 0.28, y: H * 0.43)
                c.rotate(by: -.pi + CGFloat(i) * .pi / 6.5)
                c.fillEllipse(in: CGRect(x: 0, y: -W * 0.025, width: W * 0.26, height: W * 0.05))
                c.restoreGState()
            }
        }
    }
}

enum FilterThumbs {
    static let images: [String: UIImage] = {
        var out: [String: UIImage] = [:]
        let base = SampleScene.make(size: CGSize(width: 64, height: 80))
        guard let ci = CIImage(image: base) else { return out }
        let ctx = CIContext()
        for f in Filters.all {
            if let cg = ctx.createCGImage(Filters.apply(f.params, to: ci), from: ci.extent) {
                out[f.id] = UIImage(cgImage: cg, scale: base.scale, orientation: .up)
            }
        }
        return out
    }()
}

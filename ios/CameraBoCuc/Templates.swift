import SwiftUI

/// Draws composition guides in normalised coordinates (0...1 of the frame's width and height).
struct Pen {
    let ctx: GraphicsContext
    let size: CGSize
    let k: CGFloat

    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * size.width, y: y * size.height)
    }

    func stroke(_ path: Path, dashed: Bool) {
        let style = dashed
            ? StrokeStyle(lineWidth: 2 * k, lineCap: .butt, dash: [6 * k, 5 * k])
            : StrokeStyle(lineWidth: 1.3 * k)
        ctx.stroke(path, with: .color(.white.opacity(0.92)), style: style)
    }

    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, dashed: Bool = false) {
        var p = Path()
        p.move(to: pt(x1, y1))
        p.addLine(to: pt(x2, y2))
        stroke(p, dashed: dashed)
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, dashed: Bool = false) {
        let r = CGRect(x: x * size.width, y: y * size.height, width: w * size.width, height: h * size.height)
        stroke(Path(r), dashed: dashed)
    }

    func poly(_ pts: [CGPoint], dashed: Bool = false, closed: Bool = false) {
        var p = Path()
        for (i, q) in pts.enumerated() {
            if i == 0 { p.move(to: pt(q.x, q.y)) } else { p.addLine(to: pt(q.x, q.y)) }
        }
        if closed { p.closeSubpath() }
        stroke(p, dashed: dashed)
    }

    func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, dashed: Bool = false) {
        let r = CGRect(x: (cx - rx) * size.width, y: (cy - ry) * size.height,
                       width: 2 * rx * size.width, height: 2 * ry * size.height)
        stroke(Path(ellipseIn: r), dashed: dashed)
    }

    func dot(_ x: CGFloat, _ y: CGFloat) {
        let c = pt(x, y), r = 3.5 * k
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
    }

    /// Free-form path in pixel coordinates.
    func path(dashed: Bool = false, _ build: (inout Path, CGSize) -> Void) {
        var p = Path()
        build(&p, size)
        stroke(p, dashed: dashed)
    }

    func thirds() {
        let ts: [CGFloat] = [1.0 / 3.0, 2.0 / 3.0]
        for t in ts {
            line(t, 0, t, 1)
            line(0, t, 1, t)
        }
    }
}

struct Template: Identifiable {
    let id: String
    let name: String
    let tip: String
    let draw: (Pen) -> Void
}

enum Templates {
    static let all: [Template] = [
        Template(id: "none", name: "Tắt", tip: "") { _ in },
        Template(id: "thirds", name: "1/3", tip: "Đặt chủ thể vào một giao điểm của các đường 1/3.") { g in
            g.thirds()
            g.dot(2.0 / 3.0, 1.0 / 3.0)
        },
        Template(id: "triangle", name: "Tam giác", tip: "Đặt vật vào khung nét đứt, cho cạnh bàn chạy theo hai cạnh tam giác.") { g in
            g.thirds()
            g.poly([CGPoint(x: 0, y: 0.47), CGPoint(x: 0.5, y: 0.2), CGPoint(x: 1, y: 0.47)], dashed: true)
            g.rect(0.36, 0.31, 0.28, 0.37, dashed: true)
        },
        Template(id: "center", name: "Trung tâm", tip: "Chủ thể ở chính giữa, khoảng trống hai bên bằng nhau.") { g in
            g.line(0.5, 0.44, 0.5, 0.56)
            g.line(0.44, 0.5, 0.56, 0.5)
            g.rect(0.27, 0.29, 0.46, 0.42, dashed: true)
        },
        Template(id: "diag", name: "Đường chéo", tip: "Cho con đường, bờ biển hoặc cạnh vật chạy theo đường chéo.") { g in
            g.line(0, 1, 1, 0)
            g.path(dashed: true) { p, s in
                let w = s.width, h = s.height, q = w * w + h * h
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: w * h * h / q, y: h - h * h * h / q))
                p.move(to: CGPoint(x: w, y: h))
                p.addLine(to: CGPoint(x: w * w * w / q, y: h - h * w * w / q))
            }
        },
        Template(id: "spiral", name: "Xoắn ốc", tip: "Đặt điểm nhấn ở tâm xoắn ốc, để phần còn lại dẫn mắt vào.") { g in
            let ts: [CGFloat] = [0.382, 0.618]
            for t in ts {
                g.line(t, 0, t, 1, dashed: true)
                g.line(0, t, 1, t, dashed: true)
            }
            g.path { p, s in
                let b: CGFloat = log(1.618) / (CGFloat.pi / 2)
                for i in 0...240 {
                    let th: CGFloat = -CGFloat(i) / 240 * 4.5 * CGFloat.pi
                    let r: CGFloat = 0.78 * exp(b * th)
                    let x = (0.618 + r * cos(th + CGFloat.pi)) * s.width
                    let y = (0.618 + r * sin(th + CGFloat.pi) * 0.75) * s.height
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
        },
        Template(id: "sym", name: "Đối xứng", tip: "Căn trục đối xứng của cảnh vào đường giữa.") { g in
            g.line(0.5, 0, 0.5, 1)
            g.line(0, 0.5, 1, 0.5, dashed: true)
        },
        Template(id: "horizon", name: "Chân trời", tip: "Trời chiếm 2/3 khung, đặt người nhỏ trên đường dọc 1/3 bên phải.") { g in
            g.line(0, 0.66, 1, 0.66)
            g.line(2.0 / 3.0, 0, 2.0 / 3.0, 1, dashed: true)
            g.rect(0.635, 0.53, 0.065, 0.13, dashed: true)
        },
        Template(id: "portrait", name: "Chân dung", tip: "Đặt mắt lên đường 1/3 phía trên, chừa khoảng trống trên đầu.") { g in
            g.line(0, 1.0 / 3.0, 1, 1.0 / 3.0, dashed: true)
            g.ellipse(0.5, 0.33, 0.17, 0.13, dashed: true)
            g.path(dashed: true) { p, s in
                func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s.width, y: y * s.height) }
                p.move(to: P(0.1, 1))
                p.addCurve(to: P(0.5, 0.56), control1: P(0.12, 0.62), control2: P(0.3, 0.56))
                p.addCurve(to: P(0.9, 1), control1: P(0.7, 0.56), control2: P(0.88, 0.62))
            }
        },
        Template(id: "frame", name: "Khung trong khung", tip: "Dùng cửa, vòm hoặc cành lá làm khung bao quanh chủ thể.") { g in
            g.rect(0.12, 0.1, 0.76, 0.8, dashed: true)
            g.rect(0.38, 0.4, 0.24, 0.26)
        },
        Template(id: "lead", name: "Đường dẫn", tip: "Cho đường đi, hàng rào hoặc ray tàu hội tụ về điểm đánh dấu.") { g in
            let v = CGPoint(x: 0.5, y: 0.38)
            g.poly([CGPoint(x: 0, y: 1), v, CGPoint(x: 1, y: 1)])
            g.line(0, 0.72, v.x, v.y, dashed: true)
            g.line(1, 0.72, v.x, v.y, dashed: true)
            g.dot(v.x, v.y)
        },
    ]

    static func find(_ id: String) -> Template {
        all.first { $0.id == id } ?? all[0]
    }
}

struct GuideOverlay: View {
    let template: Template
    var thumbnail = false

    var body: some View {
        Canvas { ctx, size in
            ctx.addFilter(.shadow(color: .black.opacity(0.45), radius: thumbnail ? 0.5 : 1.5))
            let k: CGFloat = thumbnail ? 0.55 : min(1.4, max(0.8, size.width / 360))
            template.draw(Pen(ctx: ctx, size: size, k: k))
        }
        .allowsHitTesting(false)
    }
}

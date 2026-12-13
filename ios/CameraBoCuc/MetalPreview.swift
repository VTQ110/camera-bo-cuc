import CoreImage
import MetalKit
import SwiftUI

/// Draws the camera feed with the live filter straight to a Metal view on the GPU.
/// The frame is aspect-filled and centre-cropped, matching how photos are cropped when saved.
final class PreviewRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let ciContext: CIContext
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)

    private let lock = NSLock()
    private var pending: CIImage?
    private var lastImage: CIImage?
    private var params = FilterParams()
    private var drawScheduled = false

    weak var view: MTKView?

    static func make() -> PreviewRenderer? {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        return PreviewRenderer(device: d, queue: q)
    }

    private init(device: MTLDevice, queue: MTLCommandQueue) {
        self.device = device
        self.queue = queue
        ciContext = CIContext(mtlCommandQueue: queue, options: [.cacheIntermediates: false, .name: "preview"])
        super.init()
    }

    func setParams(_ p: FilterParams) {
        lock.lock(); params = p; lock.unlock()
        requestDraw()
    }

    /// Called from the camera queue for every frame.
    func push(_ image: CIImage) {
        lock.lock(); pending = image; lock.unlock()
        requestDraw()
    }

    private func requestDraw() {
        lock.lock()
        if drawScheduled { lock.unlock(); return }
        drawScheduled = true
        lock.unlock()
        DispatchQueue.main.async {
            self.lock.lock(); self.drawScheduled = false; self.lock.unlock()
            self.view?.draw()
        }
    }

    func clear() {
        lock.lock(); pending = nil; lastImage = nil; lock.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        requestDraw()
    }

    func draw(in view: MTKView) {
        lock.lock()
        let image = pending ?? lastImage
        pending = nil
        lastImage = image
        let p = params
        lock.unlock()

        let size = view.drawableSize
        guard let image, size.width > 0, size.height > 0,
              let drawable = view.currentDrawable,
              let cb = queue.makeCommandBuffer() else { return }

        // Aspect-fill: scale so the frame covers the view, then centre it.
        let e = image.extent
        let s = max(size.width / e.width, size.height / e.height)
        let dx = (size.width - e.width * s) / 2, dy = (size.height - e.height * s) / 2
        let placed = image
            .transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: s, y: s))
            .transformed(by: CGAffineTransform(translationX: dx, y: dy))
            .cropped(to: CGRect(origin: .zero, size: size))
        let out = Filters.apply(p, to: placed)

        let dest = CIRenderDestination(width: Int(size.width), height: Int(size.height),
                                       pixelFormat: view.colorPixelFormat, commandBuffer: cb) { drawable.texture }
        dest.colorSpace = colorSpace
        _ = try? ciContext.startTask(toRender: out, from: CGRect(origin: .zero, size: size), to: dest, at: .zero)
        cb.present(drawable)
        cb.commit()
    }
}

struct MetalPreview: UIViewRepresentable {
    let renderer: PreviewRenderer?

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: renderer?.device)
        v.framebufferOnly = false
        v.colorPixelFormat = .bgra8Unorm
        v.isPaused = true
        v.enableSetNeedsDisplay = false
        v.autoResizeDrawable = true
        v.backgroundColor = .black
        v.isOpaque = true
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        v.delegate = renderer
        renderer?.view = v
        return v
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}
}

import AVFoundation
import CoreImage
import Photos
import UIKit

struct Shot: Identifiable {
    let id = UUID()
    let before: UIImage
    let after: UIImage
    let templateName: String
    let filterName: String
}

/// Holds the latest filtered preview frame on its own, so 30 fps updates only redraw the preview.
final class FrameStore: ObservableObject {
    @Published var image: CGImage?
}

final class CameraModel: NSObject, ObservableObject {
    enum Status { case starting, running, denied, unavailable }

    @Published var status: Status = .starting
    @Published var zoomOptions: [CGFloat] = [1, 2, 3]
    @Published var zoom: CGFloat = 1
    @Published var maxZoom: CGFloat = 10
    @Published var position: AVCaptureDevice.Position = .back

    let frames = FrameStore()

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let videoQueue = DispatchQueue(label: "camera.video")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var input: AVCaptureDeviceInput?
    private var zoomBase: CGFloat = 1
    private var outputsAdded = false
    private let ciContext = CIContext(options: [.cacheIntermediates: false])

    private let lock = NSLock()
    private var liveParams = FilterParams()
    private var pending: (aspect: CGFloat, params: FilterParams, completion: (UIImage?, UIImage?) -> Void)?

    // MARK: - Lifecycle

    func setFilter(_ p: FilterParams) {
        lock.lock(); liveParams = p; lock.unlock()
    }

    private func currentParams() -> FilterParams {
        lock.lock(); defer { lock.unlock() }
        return liveParams
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    if ok { self.run() } else { self.status = .denied }
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func run() {
        let pos = position
        sessionQueue.async {
            if self.input == nil { self.configure(position: pos) }
            if self.input != nil && !self.session.isRunning { self.session.startRunning() }
            let ok = self.input != nil
            DispatchQueue.main.async { self.status = ok ? .running : .unavailable }
        }
    }

    func flip() {
        let newPos: AVCaptureDevice.Position = position == .back ? .front : .back
        position = newPos
        sessionQueue.async { self.configure(position: newPos) }
    }

    // MARK: - Configuration (session queue)

    private func configure(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        if let old = input {
            session.removeInput(old)
            input = nil
        }

        let types: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            : [.builtInWideAngleCamera]
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position).devices
        var chosen: AVCaptureDevice?
        for t in types {
            if let d = found.first(where: { $0.deviceType == t }) { chosen = d; break }
        }
        guard let dev = chosen,
              let inp = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(inp) else { return }
        session.addInput(inp)
        input = inp
        device = dev

        if !outputsAdded {
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
            if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
            photoOutput.maxPhotoQualityPrioritization = .quality
            outputsAdded = true
        }

        let outputs: [AVCaptureOutput] = [videoOutput, photoOutput]
        for out in outputs {
            guard let c = out.connection(with: .video) else { continue }
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = position == .front
            }
        }

        // Virtual multi-lens cameras start at the ultra-wide lens; "1×" is the first switch-over factor.
        let hasUltraWide = dev.deviceType == .builtInTripleCamera || dev.deviceType == .builtInDualWideCamera
        let base: CGFloat = hasUltraWide ? CGFloat(dev.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 2) : 1
        let maxDisplay = min(dev.maxAvailableVideoZoomFactor, 15 * base) / base
        let wanted: [CGFloat] = hasUltraWide ? [0.5, 1, 2, 3] : [1, 2, 3]
        let opts = wanted.filter { $0 <= maxDisplay + 0.01 }

        do {
            try dev.lockForConfiguration()
            dev.videoZoomFactor = max(dev.minAvailableVideoZoomFactor, min(base, dev.maxAvailableVideoZoomFactor))
            if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
            if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            dev.unlockForConfiguration()
        } catch {}

        DispatchQueue.main.async {
            self.zoomBase = base
            self.zoomOptions = opts.isEmpty ? [1] : opts
            self.maxZoom = max(1, min(10, maxDisplay))
            self.zoom = 1
        }
    }

    // MARK: - Zoom

    /// `display` is the zoom the user sees (0.5×, 1×, 2×…).
    func setZoom(_ display: CGFloat, animated: Bool = true) {
        zoom = display
        let factor = display * zoomBase
        sessionQueue.async {
            guard let d = self.device else { return }
            do {
                try d.lockForConfiguration()
                let f = max(d.minAvailableVideoZoomFactor, min(factor, d.maxAvailableVideoZoomFactor))
                if animated { d.ramp(toVideoZoomFactor: f, withRate: 12) } else { d.videoZoomFactor = f }
                d.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - Capture

    /// Calls back on the main thread with (original, filtered), both cropped to `aspect` (width / height).
    func capture(aspect: CGFloat, params: FilterParams, completion: @escaping (UIImage?, UIImage?) -> Void) {
        guard status == .running, pending == nil else { completion(nil, nil); return }
        pending = (aspect, params, completion)
        sessionQueue.async {
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .balanced
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    static func cropCenter(_ img: CIImage, aspect: CGFloat) -> CIImage {
        let e = img.extent
        var w = e.width, h = w / aspect
        if h > e.height { h = e.height; w = h * aspect }
        let r = CGRect(x: e.midX - w / 2, y: e.midY - h / 2, width: w, height: h).integral
        return img.cropped(to: r).transformed(by: CGAffineTransform(translationX: -r.minX, y: -r.minY))
    }

    private func render(_ img: CIImage) -> UIImage? {
        guard let cg = ciContext.createCGImage(img, from: img.extent.integral) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func saveToPhotos(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { ok, _ in
                DispatchQueue.main.async { completion(ok) }
            }
        }
    }
}

extension CameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var img = CIImage(cvPixelBuffer: pb)
        let target: CGFloat = 1080
        if img.extent.height > target {
            let s = target / img.extent.height
            img = img.transformed(by: CGAffineTransform(scaleX: s, y: s))
        }
        img = Filters.apply(currentParams(), to: img)
        guard let cg = ciContext.createCGImage(img, from: img.extent.integral) else { return }
        DispatchQueue.main.async { self.frames.image = cg }
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        DispatchQueue.main.async {
            guard let job = self.pending else { return }
            self.pending = nil
            DispatchQueue.global(qos: .userInitiated).async {
                var before: UIImage?, after: UIImage?
                if error == nil, let data = photo.fileDataRepresentation(),
                   let raw = CIImage(data: data, options: [.applyOrientationProperty: true]) {
                    let cropped = CameraModel.cropCenter(raw, aspect: job.aspect)
                    before = self.render(cropped)
                    after = job.params.isNeutral ? before : self.render(Filters.apply(job.params, to: cropped))
                }
                DispatchQueue.main.async { job.completion(before, after) }
            }
        }
    }
}

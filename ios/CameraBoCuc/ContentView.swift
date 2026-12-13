import SwiftUI
import UIKit

let accent = Color(red: 0.663, green: 0.729, blue: 0.439)
let chipBG = Color.white.opacity(0.09)

private let aspects: [(label: String, value: CGFloat)] = [("3:4", 3.0 / 4.0), ("1:1", 1), ("9:16", 9.0 / 16.0), ("4:3", 4.0 / 3.0)]

struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("tpl") private var tplID = "triangle"
    @AppStorage("flt") private var fltID = "matcha"
    @AppStorage("amt") private var amount = 0.8
    @AppStorage("asp") private var aspIndex = 0
    @AppStorage("guide") private var showGuide = true

    @State private var tab = 0
    @State private var shots: [Shot] = []
    @State private var viewing: Shot?
    @State private var tip = ""
    @State private var tipVisible = false
    @State private var tipToken = UUID()
    @State private var flash = 0.0
    @State private var pinchStart: CGFloat?
    @State private var busy = false

    private var aspect: CGFloat { aspects[min(max(aspIndex, 0), aspects.count - 1)].value }
    private var template: Template { Templates.find(tplID) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            GeometryReader { geo in
                viewfinder(in: geo.size)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            if tab == 0 { templateStrip } else { filterPanel }
            bottomBar
        }
        .background(Color(red: 0.043, green: 0.043, blue: 0.035).ignoresSafeArea())
        .foregroundStyle(Color(red: 0.95, green: 0.94, blue: 0.91))
        .onAppear {
            syncFilter()
            cam.start()
            showTip()
        }
        .onChange(of: fltID) { syncFilter() }
        .onChange(of: amount) { syncFilter() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { cam.start() } else if scenePhase == .background { cam.stop() }
        }
        .fullScreenCover(item: $viewing) { shot in
            ShotViewer(shot: shot,
                       index: (shots.firstIndex { $0.id == shot.id } ?? 0) + 1,
                       total: shots.count,
                       onDelete: {
                           shots.removeAll { $0.id == shot.id }
                           viewing = nil
                       },
                       onClose: { viewing = nil })
        }
    }

    private func syncFilter() {
        cam.setFilter(Filters.params(fltID, amount: amount))
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { aspIndex = (aspIndex + 1) % aspects.count } label: {
                Text(aspects[min(max(aspIndex, 0), aspects.count - 1)].label)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12).frame(height: 44)
                    .background(chipBG, in: Capsule())
            }
            .accessibilityLabel("Đổi tỉ lệ khung")
            Button { showGuide.toggle() } label: {
                Image(systemName: "grid").frame(width: 44, height: 44)
                    .background(chipBG, in: Circle())
                    .opacity(showGuide ? 1 : 0.45)
            }
            .accessibilityLabel(showGuide ? "Ẩn khung bố cục" : "Hiện khung bố cục")
            Spacer()
            Text("Camera bố cục").font(.system(size: 15, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 44, height: 44)
            Button { cam.flip() } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera").frame(width: 44, height: 44)
                    .background(chipBG, in: Circle())
            }
            .accessibilityLabel("Đổi camera trước/sau")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12).padding(.vertical, 6)
    }

    // MARK: Viewfinder

    @ViewBuilder
    private func viewfinder(in size: CGSize) -> some View {
        let fit = fitSize(size)
        ZStack {
            Color.black
            LivePreview(store: cam.frames)
            statusMessage
            if showGuide { GuideOverlay(template: template) }
            VStack {
                if tipVisible && !tip.isEmpty {
                    Text(tip)
                        .font(.system(size: 13))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        .padding(12)
                        .transition(.opacity)
                }
                Spacer()
                zoomChips.padding(.bottom, 12)
            }
            Color.white.opacity(flash).allowsHitTesting(false)
        }
        .frame(width: fit.width, height: fit.height)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .gesture(
            MagnifyGesture()
                .onChanged { v in
                    if pinchStart == nil { pinchStart = cam.zoom }
                    let lo = cam.zoomOptions.first ?? 1
                    let z = min(cam.maxZoom, max(lo, (pinchStart ?? 1) * v.magnification))
                    cam.setZoom(z, animated: false)
                }
                .onEnded { _ in pinchStart = nil }
        )
    }

    private func fitSize(_ size: CGSize) -> CGSize {
        var w = max(0, size.width - 20), h = w / aspect
        if h > size.height - 8 {
            h = max(0, size.height - 8)
            w = h * aspect
        }
        return CGSize(width: w, height: h)
    }

    @ViewBuilder
    private var statusMessage: some View {
        switch cam.status {
        case .denied:
            VStack(spacing: 12) {
                Text("Chưa có quyền dùng camera").font(.system(size: 15, weight: .semibold))
                Text("Vào Cài đặt để cho phép Camera bố cục dùng camera.")
                    .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Mở Cài đặt") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
            }
            .padding(24)
        case .unavailable:
            Text("Không tìm thấy camera.\nHãy chạy app trên iPhone thật (Simulator không có camera).")
                .font(.system(size: 13)).multilineTextAlignment(.center).foregroundStyle(.secondary).padding(24)
        case .starting:
            ProgressView()
        case .running:
            EmptyView()
        }
    }

    private var zoomChips: some View {
        HStack(spacing: 4) {
            ForEach(cam.zoomOptions, id: \.self) { z in
                let on = abs(cam.zoom - z) < 0.05
                Button { cam.setZoom(z) } label: {
                    Text(zoomLabel(z, on: on))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? accent : Color(white: 0.87))
                        .frame(width: 38, height: 38)
                        .background(on ? Color.black.opacity(0.55) : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.black.opacity(0.38), in: Capsule())
    }

    private func zoomLabel(_ z: CGFloat, on: Bool) -> String {
        if z < 1 { return on ? "0.5×" : ".5" }
        let s = z == z.rounded() ? String(Int(z)) : String(format: "%.1f", z)
        return on ? s + "×" : s
    }

    // MARK: Strips

    private var templateStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Templates.all) { t in
                    let on = t.id == tplID
                    Button {
                        tplID = t.id
                        showGuide = true
                        showTip()
                    } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                LinearGradient(colors: [Color(red: 0.29, green: 0.31, blue: 0.22), Color(red: 0.15, green: 0.15, blue: 0.11)],
                                               startPoint: .top, endPoint: .bottom)
                                GuideOverlay(template: t, thumbnail: true)
                            }
                            .frame(width: 64, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? accent : .clear, lineWidth: 2))
                            Text(t.name)
                                .font(.system(size: 12, weight: on ? .medium : .regular))
                                .foregroundStyle(on ? Color.white : Color.gray)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(width: 68)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)
        }
    }

    private var filterPanel: some View {
        VStack(spacing: 2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Filters.all) { f in
                        let on = f.id == fltID
                        Button { fltID = f.id } label: {
                            VStack(spacing: 5) {
                                Group {
                                    if let img = FilterThumbs.images[f.id] {
                                        Image(uiImage: img).resizable().scaledToFill()
                                    } else {
                                        Color.gray
                                    }
                                }
                                .frame(width: 64, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? accent : .clear, lineWidth: 2))
                                Text(f.name)
                                    .font(.system(size: 12, weight: on ? .medium : .regular))
                                    .foregroundStyle(on ? Color.white : Color.gray)
                                    .lineLimit(1)
                            }
                            .frame(width: 68)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)
            }
            HStack(spacing: 10) {
                Text("Độ mạnh").font(.system(size: 12)).foregroundStyle(.gray)
                Slider(value: $amount, in: 0...1).tint(accent)
                Text("\(Int((amount * 100).rounded()))").font(.system(size: 12)).monospacedDigit().frame(width: 30, alignment: .trailing)
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            HStack(spacing: 0) {
                segButton("Bố cục", 0)
                segButton("Filter", 1)
            }
            .padding(3)
            .background(chipBG, in: Capsule())
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: shoot) {
                ZStack {
                    Circle().stroke(accent, lineWidth: 3).frame(width: 78, height: 78)
                    Circle().fill(busy ? Color.gray : Color.white).frame(width: 62, height: 62)
                }
            }
            .buttonStyle(ShutterStyle())
            .accessibilityLabel("Chụp ảnh")

            Button {
                viewing = shots.first
            } label: {
                Group {
                    if let s = shots.first {
                        Image(uiImage: s.after).resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(shots.isEmpty ? Color.white.opacity(0.25) : Color.white.opacity(0.7),
                                style: StrokeStyle(lineWidth: shots.isEmpty ? 1.5 : 2, dash: shots.isEmpty ? [4, 3] : []))
                )
            }
            .buttonStyle(.plain)
            .disabled(shots.isEmpty)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel("Xem ảnh đã chụp")
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
    }

    private func segButton(_ title: String, _ i: Int) -> some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { tab = i } } label: {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tab == i ? Color.black : Color(white: 0.81))
                .padding(.horizontal, 12).frame(height: 38)
                .background(tab == i ? accent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func showTip() {
        tip = template.tip
        withAnimation { tipVisible = !tip.isEmpty && showGuide }
        let token = UUID()
        tipToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            if tipToken == token { withAnimation { tipVisible = false } }
        }
    }

    private func shoot() {
        guard !busy, cam.status == .running else { return }
        busy = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        flash = 0.85
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.35)) { flash = 0 } }
        let tName = template.name
        let fName = Filters.all.first { $0.id == fltID }?.name ?? ""
        cam.capture(aspect: aspect, params: Filters.params(fltID, amount: amount)) { before, after in
            busy = false
            guard let before, let after else { return }
            withAnimation(.spring(duration: 0.3)) {
                shots.insert(Shot(before: before, after: after, templateName: tName, filterName: fName), at: 0)
            }
        }
    }
}

struct ShutterStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// The filtered camera feed, aspect-filled so the visible area matches the saved crop.
struct LivePreview: View {
    @ObservedObject var store: FrameStore

    var body: some View {
        GeometryReader { geo in
            if let img = store.image {
                Image(decorative: img, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
        }
    }
}

#Preview {
    ContentView()
}

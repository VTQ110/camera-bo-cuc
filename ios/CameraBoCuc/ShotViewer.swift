import SwiftUI

struct ShotViewer: View {
    let shot: Shot
    let index: Int
    let total: Int
    let onDelete: () -> Void
    let onClose: () -> Void

    @State private var toast = ""
    @State private var saving = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                roundButton("xmark", label: "Đóng", action: onClose)
                Text("\(index)/\(total) · \(shot.templateName) · \(shot.filterName)")
                    .font(.system(size: 13)).foregroundStyle(.gray)
                    .frame(maxWidth: .infinity)
                    .lineLimit(1)
                roundButton("trash", label: "Xoá ảnh", action: onDelete)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)

            CompareView(before: shot.before, after: shot.after)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text("Chụp tiếp").font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(chipBG, in: RoundedRectangle(cornerRadius: 14))
                }
                Button(action: save) {
                    Text(saving ? "Đang lưu…" : "Lưu ảnh").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(accent, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(saving)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 16)
        }
        .foregroundStyle(Color(red: 0.95, green: 0.94, blue: 0.91))
        .background(Color(red: 0.03, green: 0.03, blue: 0.024).ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if !toast.isEmpty {
                Text(toast)
                    .font(.system(size: 13))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color(white: 0.15).opacity(0.95), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 44, height: 44).background(chipBG, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save() {
        saving = true
        CameraModel.saveToPhotos(shot.after) { ok in
            saving = false
            show(ok ? "Đã lưu vào app Ảnh" : "Chưa có quyền lưu ảnh. Vào Cài đặt › Camera bố cục › Ảnh.")
        }
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            withAnimation { toast = "" }
        }
    }
}

/// Before / after slider: the original shows on the left of the handle, the filtered photo on the right.
struct CompareView: View {
    let before: UIImage
    let after: UIImage
    @State private var x: CGFloat = 0.5

    var body: some View {
        Image(uiImage: after)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: before)
                            .resizable()
                            .frame(width: w, height: h)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: max(0, w * x))
                            }
                        Rectangle().fill(.white).frame(width: 2, height: h).offset(x: w * x - 1)
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(width: 38, height: 38)
                            .background(.white, in: Circle())
                            .offset(x: w * x - 19, y: h / 2 - 19)
                    }
                    .frame(width: w, height: h)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        x = min(1, max(0, v.location.x / max(w, 1)))
                    })
                }
            }
            .overlay(alignment: .bottomLeading) { tag("Trước") }
            .overlay(alignment: .bottomTrailing) { tag("Sau") }
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func tag(_ s: String) -> some View {
        Text(s).font(.system(size: 12))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(.black.opacity(0.5), in: Capsule())
            .padding(10)
            .allowsHitTesting(false)
    }
}

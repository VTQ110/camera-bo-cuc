# Camera bố cục

Webapp camera chạy trên trình duyệt, hiện sẵn khung bố cục (1/3, tam giác, xoắn ốc vàng, đường dẫn, chân dung…) đè lên khung ngắm để chụp đúng bố cục ngay từ đầu, kèm filter và so sánh Trước/Sau.

## Dùng thử
Mở link GitHub Pages của repo trên điện thoại → bấm **Cho phép** khi trình duyệt hỏi quyền camera.

> Camera chỉ hoạt động trên HTTPS (GitHub Pages) hoặc `localhost`.

## Tính năng
- 11 khung bố cục, mỗi khung có mẹo đặt chủ thể
- 7 filter + thanh chỉnh độ mạnh
- Zoom 1× / 1.5× / 2× / 3×, tỉ lệ 3:4 · 1:1 · 9:16 · 4:3, đổi camera trước/sau
- Ảnh lưu ra không dính đường khung; xem Trước/Sau bằng thanh kéo
- Không có camera thì tự dùng ảnh mẫu / ảnh chọn từ máy

## Thêm khung mới
Thêm một dòng vào mảng `T` trong `index.html`. Toạ độ tính từ 0 đến 1 theo chiều ngang/dọc khung:

```js
{id:'my', n:'Tên', tip:'Mẹo hiển thị', d:g=>{ g.thirds(); g.R(.3,.3,.4,.4,1) }}
```
`g.L` đường thẳng · `g.R` hình chữ nhật · `g.P` đa giác · `g.E` elip · `g.dot` chấm — tham số cuối `1` = nét đứt.

## Chạy local
```bash
python3 -m http.server 8000
# mở http://localhost:8000
```

## App iOS (thư mục `ios/`)
App SwiftUI native, iOS 17+. Dùng camera thật (có ống siêu rộng 0.5× trên máy hỗ trợ), xem filter trực tiếp, lưu ảnh vào app Ảnh.

1. Mở `ios/CameraBoCuc.xcodeproj` bằng Xcode.
2. Chọn target **CameraBoCuc** → **Signing & Capabilities** → **Team**: chọn Apple ID của bạn (Xcode › Settings › Accounts để thêm). Nếu báo trùng Bundle ID, đổi `com.vtq110.camerabocuc` thành tên khác.
3. Cắm iPhone, chọn iPhone ở thanh trên cùng → bấm ▶︎ Run.
4. Lần đầu: trên iPhone vào **Cài đặt › Cài đặt chung › VPN & Quản lý thiết bị** → tin cậy Apple ID của bạn; bật **Chế độ nhà phát triển** nếu được hỏi.

Với Apple ID miễn phí, app chạy được 7 ngày rồi cần Run lại từ Xcode. Tài khoản Apple Developer (99 USD/năm) để cài lâu dài và đưa lên TestFlight/App Store.

| File | Nội dung |
|---|---|
| `CameraModel.swift` | AVFoundation: chọn ống kính, zoom, xoay, chụp, lưu ảnh |
| `Templates.swift` | 11 khung bố cục (toạ độ 0–1) và lớp vẽ khung |
| `Filters.swift` | 7 filter CoreImage, ảnh mẫu cho thumbnail |
| `ContentView.swift` | Giao diện camera |
| `ShotViewer.swift` | Xem ảnh, so sánh Trước/Sau, lưu |

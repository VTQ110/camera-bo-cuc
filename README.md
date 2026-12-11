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

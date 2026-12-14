# KotobaPet 🐾

Ô từ vựng tiếng Nhật nổi ở góc màn hình macOS, tự đổi từ sau mỗi khoảng thời gian, kèm một con mèo pixel.

## Build & chạy

```bash
scripts/test.sh          # unit tests
scripts/build-app.sh     # tạo build/KotobaPet.app
open build/KotobaPet.app
```

Muốn dùng lâu dài: kéo `build/KotobaPet.app` vào `/Applications`, rồi bật "Khởi động cùng máy" trong menu 🐾.

## Nạp từ vựng

Thả file `.json` vào `~/Documents/KotobaPet/` (app tự nạp lại sau ~2 giây):

```json
{
  "name": "JLPT N3 - Bài 1",
  "words": [
    { "word": "勉強", "reading": "べんきょう", "meaning": "học tập",
      "example": "毎日日本語を勉強します。", "exampleMeaning": "Mỗi ngày tôi học tiếng Nhật." },
    { "word": "約束", "reading": "やくそく", "meaning": "lời hứa, hẹn" }
  ]
}
```

Bắt buộc: `word`, `meaning`. Tuỳ chọn: `reading`, `example`, `exampleMeaning`.

## Điều khiển

- Rê chuột vào ô: ◀ ▶ đổi từ, 🔊 phát âm, ✓ đánh dấu đã thuộc
- Click vào mèo để chọc nó
- ⌥J: ẩn/hiện ô (đồng hồ tạm dừng khi ẩn)
- Menu 🐾: chọn bộ từ, thời gian, thứ tự, reset tiến độ…

Tiến độ lưu ở `~/Library/Application Support/KotobaPet/progress.json`.

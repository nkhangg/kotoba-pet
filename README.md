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

## Chế độ (menu 🐾 › Chế độ)

- **Đi dọc mép dưới** (mặc định): mèo cầm bảng từ vựng đi qua lại trên Dock
- **Đi khắp màn hình**: mèo đi lang thang tới các điểm ngẫu nhiên
- **Ngồi ở góc**: ô từ vựng cố định, kéo đi đâu cũng được

Khi mèo đang đi, click xuyên qua được. Rê chuột vào mèo → mèo đứng lại và mở thẻ đầy đủ.

Lúc nghỉ, mèo tự làm ngẫu nhiên: liếm chân, gãi, ngáp, meo, vồ, ăn, nằm, ngủ trưa, xù lông, nhảy,
đứng hai chân, ngoảnh lưng… (hướng theo chiều vừa đi). Thỉnh thoảng nó chạy thay vì đi; ở chế độ
đi khắp màn hình nó đi lên/xuống bằng dáng nhìn trước/sau.

Menu 🐾 › **Mèo**: chọn mèo cam, đen hoặc trắng. Sprite lấy từ pack trong `PACK/`
(bản dùng trong app nằm ở `Resources/Cats/`, được chép vào `.app` khi build).

## Điều khiển

- Rê chuột vào ô / mèo: ◀ ▶ đổi từ, 🔊 phát âm, ✓ đánh dấu đã thuộc
- Click vào mèo để chọc nó
- ⌥J: ẩn/hiện ô (đồng hồ tạm dừng khi ẩn)
- Menu 🐾: chọn bộ từ, thời gian, thứ tự, reset tiến độ…

Tiến độ lưu ở `~/Library/Application Support/KotobaPet/progress.json`.

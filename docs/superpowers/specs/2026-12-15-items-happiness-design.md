# Vật phẩm và thanh Vui — Thiết kế

## Mục tiêu

1. **Vật phẩm**: bát ăn, bóng, nệm, hộp. Chủ đặt ra màn hình; mèo tự tới dùng. Bát: chủ đổ đồ ăn từ túi chung, mèo đói tự lại ăn.
2. **Thanh Vui** (0–100) riêng từng con, tách khỏi thanh No. Vui quyết định cách mèo cư xử (nghịch ↔ ù lì); No chỉ lo chuyện ăn và kéo Vui xuống khi đói.

Chỉ áp dụng cho hai chế độ đi lại (mép dưới, khắp màn hình). Chế độ góc không có vật phẩm (thanh Vui vẫn tính).

## Thanh Vui

| Sự kiện | Vui |
|---|---|
| Mèo mới (kể cả các con đã có trong `pet-life.json`) | bắt đầu **100** |
| Trả lời sai | **−10** |
| Hết giờ không trả lời | **−5** |
| Trả lời đúng | 0 |
| Ăn (tay hoặc bát) | **+5**; súp thưởng **+15** |
| Đập bóng (mỗi lượt) | **+8** |
| Ngủ trên nệm / ngồi trong hộp (khi xong) | **+5** |
| Bấm vuốt ve mèo | **+2**, tối đa 1 lần / phút / con |
| Đang đói (No < 30) | **−4 / giờ** (tính cả lúc tắt app, chỉ phần thời gian No < 30) |

Kẹp 0–100. Ngưỡng: **≥ 70 Vui** (nghịch, quấn chủ nhiều), **30–69 Bình thường**, **< 30 Ù lì** (nằm/ngủ nhiều, đi chậm, không chơi bóng, không tham gia vờn/đuổi).

`Mood` giờ suy ra từ **Vui**, không còn từ No. Đói (No < 30) vẫn hiện bong bóng bát rỗng và làm mèo tìm bát.

Ô cho ăn hiện cả hai: biểu tượng mood · `No 60 · Vui 85`.

## Vật phẩm

### Chung
- Có sẵn, mỗi loại 1 cái. 🐾 › **Vật phẩm…** mở cửa sổ: 4 món, nút "Đặt ra" / "Cất đi", bát đang chứa gì.
- "Đặt ra": hiện ở mép dưới màn hình chính, chỗ trống gần giữa.
- Rê chuột vào vật phẩm → lớp phủ nhận chuột → kéo được (khắp màn hình ở chế độ wander; dọc mép dưới ở chế độ mép dưới).
- Bấm vật phẩm → ô nhỏ: nút **Cất đi**; bát thêm các nút đổ đồ ăn. Bấm bóng = ném (ô nhỏ của bóng mở bằng chuột phải / giữ ⌥ — xem dưới).
- Chỉ mèo cùng màn hình mới dùng vật phẩm đó. Mỗi vật phẩm mỗi lúc chỉ một con dùng.
- Vị trí (màn hình + toạ độ), đồ trong bát được lưu trong `pet-life.json`.

### Bát ăn
- Tối đa **5 phần**, một loại. Mỗi lần bấm đổ = 1 phần = trừ 1 món trong túi. Đang chứa loại khác → phải ăn hết mới đổ loại mới.
- Mèo **No < 50**, rảnh, cùng màn hình → đi lại ăn; con đói nhất trước; mỗi lượt 1 con 1 phần, ăn ~3 s, cộng No như cho ăn tay, cộng Vui +5 (+15 súp).
- Hình: bát trống / bát có đồ.

### Bóng (cuộn len)
- Mèo Vui/Bình thường, rảnh, thỉnh thoảng tới chơi: rình (hàng 34/35) → vồ (63/64) → đập (39–42). Đập: bóng lăn, chậm dần, nảy ở mép, dừng. Con đó có thể đuổi theo đập tiếp 1–2 lần. Mỗi lượt đập Vui +8.
- **Bấm bóng = ném** theo hướng ngẫu nhiên; 1–2 con gần đó (không ù lì) chạy theo. Ô "Cất đi" của bóng mở bằng **chuột phải**.
- Mèo ù lì (Vui < 30) không chơi bóng.

### Nệm
- Khi IdleDirector sắp chọn ngủ trưa và nệm trống, mèo đi tới nệm ngủ 15–25 s (cuộn tròn). Mèo ù lì / buồn ngủ hay tìm nệm hơn. Xong: Vui +5.

### Hộp
- Thỉnh thoảng một con rảnh chui vào hộp, ngồi 8–15 s (chỉ ló đầu: vẽ mặt trước hộp đè lên nửa dưới mèo), rồi ra. Xong: Vui +5.

## Kiến trúc

### KotobaCore (có test)
1. **`PetNeeds`** thêm `happiness` (0–100, mặc định 100) và các hàm: `cheer(_ amount:now:)`, `upset(_ amount:now:)`; decay Vui khi đói tính theo khoảng thời gian No < 30 (No giảm tuyến tính nên tính được chính xác). `mood(at:)` dựa trên Vui. Giải mã file cũ thiếu `happiness` → 100.
2. **`Item`** — `kind` (`bowl`, `ball`, `bed`, `box`), `screen` (index), `position`, `bowl: BowlContents?` (`foodID`, `portions`). Bát: `fill(_ food) -> Bool`, `takePortion() -> Food?`, `static capacity = 5`.
3. **`BallPhysics`** — vị trí, vận tốc; `kick(direction:speed:)`, `step(dt:bounds:horizontalOnly:)` (ma sát, nảy mép, dừng khi chậm).
4. **`ItemDirector`** — giống `SocialDirector`: vào = mèo (id, vị trí, rảnh, No, mood, sắp ngủ trưa, màn hình) + vật phẩm; ra = kịch bản theo slot. Quy tắc trên; cờ "đang dùng" mỗi món.
5. **`ScriptStep`** thêm: `.eatFromBowl`, `.kickBall`, `.sitInBox(TimeInterval)`, `.sleepOnBed(TimeInterval)`.
6. **`PetLifeData`** thêm `items: [Item]` (thiếu → `[]`).

### KotobaPet
- **`ItemController`** (file riêng, `FlockController` đã ~660 dòng): view mỗi vật phẩm trên overlay, hover/kéo/bấm, chạy `ItemDirector` ~2 Hz, cập nhật bóng 15 Hz khi lăn, thực thi bước kịch bản mới (gọi `AppModel` để trừ phần ăn, cộng No/Vui).
- **`AppModel`**: thanh Vui (cộng/trừ theo sự kiện), API vật phẩm (đặt, cất, di chuyển, đổ bát, ăn từ bát), lưu.
- **`ItemsWindow`** (🐾 › Vật phẩm…).
- **Hộp**: `WalkerState.inBox` → `WalkerView` vẽ mặt trước hộp đè nửa dưới mèo; hình hộp gốc ẩn trong lúc đó.
- **Hình**: thêm vào `scripts/make-pixel-icons.py`: `item-bowl-empty`, `item-bowl-full`, `item-ball`, `item-bed`, `item-box-back`, `item-box-front`.

## Trường hợp biên
- Rút màn hình chứa vật phẩm → vật phẩm về mép dưới màn chính.
- Chuyển sang chế độ góc → ẩn vật phẩm (không cất); quay lại → hiện đúng chỗ.
- Cất / kéo vật phẩm đang được dùng → huỷ kịch bản; mèo đang ăn ăn xong phần đã lấy.
- Có câu hỏi hoặc hover mèo → huỷ kịch bản vật phẩm (như tương tác).
- Đổ bát khi túi hết món / bát đầy / khác loại → nút mờ kèm lý do.
- Bóng luôn bị kẹp trong vùng đi lại.
- Đi tới vật phẩm quá hạn (thời gian dự tính + 2 s) → bỏ.

## Test
- `PetNeeds`: Vui mặc định 100, cộng/trừ kẹp 0–100, giảm 4/giờ chỉ phần thời gian đói, mood theo Vui, đọc file cũ.
- `Item` bát: đầy 5, khác loại, lấy phần cuối → trống.
- `BallPhysics`: chậm dần dừng, nảy mép, mép dưới không lên, luôn trong vùng.
- `ItemDirector`: chọn con đói nhất < 50; bát trống không ai đi; không hai con một món; ù lì không chơi bóng; bận / khác màn không được chọn; sắp ngủ trưa → nệm.
- Lưu: round-trip `items`; file cũ không có `items`.
- Bằng tay: kéo, ném bóng, đổ bát, mèo ngồi hộp, hai màn hình.

## Ngoài phạm vi
- Bàn cào móng (sheet không có cử động phù hợp).
- Mở khoá / mua vật phẩm, nhiều cái mỗi loại.
- Vật phẩm ở chế độ góc.

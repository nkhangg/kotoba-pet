# Đố từ, cảm xúc và cho ăn — Thiết kế

## Mục tiêu

Thỉnh thoảng mèo hỏi lại từ thay vì chỉ hiện từ. Trả lời đúng thì rớt đồ ăn vào túi chung, chủ bấm vào mèo để cho ăn. Mỗi con có điểm no riêng, giảm dần theo thời gian và ảnh hưởng đến cách mèo cư xử. Học chăm → mèo khoẻ.

## Luật chơi

### Đố từ
- Khi một con đến lượt đổi từ: **15%** (chỉnh được) nó vào chế độ hỏi thay vì đổi từ.
- Mỗi lúc tối đa **1 con** đang hỏi trong cả đàn.
- Bảng hiện từ tiếng Nhật + cách đọc, và **4 đáp án nghĩa tiếng Việt**. Đáp án sai lấy ngẫu nhiên từ từ khác trong cùng bộ, không trùng nghĩa với đáp án đúng (so sánh `meaning` sau khi trim).
- Mèo ngồi yên chờ **30 giây** (chỉnh được), có thanh đếm ngược.
- **Đúng**: ô đúng tô xanh, rớt 1 món đồ ăn (hiện món rớt trên bảng), mèo vui ngắn.
- **Sai**: ô chọn tô đỏ, ô đúng tô xanh, không thưởng.
- **Hết giờ**: lật bảng ra đáp án đúng, không thưởng.
- Sau khi có kết quả, bảng giữ **3 giây** rồi mèo đổi sang từ mới như bình thường và đi tiếp.
- Con đang hỏi không đi, không tham gia tương tác xã hội (vờn, đuổi, chào, đổi từ…).

### Đồ ăn (rớt khi trả lời đúng)

| id | Tên | Hình tạm | Tỉ lệ | Cộng no |
|---|---|---|---|---|
| `kibble` | Hạt | 🌰 | 80% | +15 |
| `fish` | Cá khô | 🐟 | 17% | +30 |
| `soup` | Súp thưởng | 🍲 | 3% | +60, mèo mừng rỡ (celebrate) |

Bảng món nằm trong `FoodCatalog` — thêm món / đổi hình chỉ sửa ở đó. Hình tạm là emoji; sau này thay bằng ảnh thật trong `Resources/`.

### Cảm xúc (riêng từng con)
- Điểm **no 0–100**, giảm **5 điểm/giờ**, tính cả khi app tắt (dựa trên mốc thời gian lưu), không dưới 0.
- **Vui** (≥ 70): tăng tỉ lệ nhảy / hoạt động vui và tỉ lệ quấn chủ.
- **Bình thường** (30–69): như hiện tại.
- **Đói** (< 30): tăng tỉ lệ ngủ / nằm, đi chậm hơn, thỉnh thoảng hiện bong bóng 🍚.
- Con mới (hoặc chưa có dữ liệu) bắt đầu ở **60**.

### Cho ăn
- Bấm vào mèo: giữ phản ứng `poked` như cũ **và** mở ô nhỏ cạnh mèo liệt kê món trong túi kèm số lượng (chỉ món có số lượng > 0).
- Bấm món: trừ 1 khỏi túi, mèo ăn ~2 giây (tạm dùng clip có sẵn trong pack), cộng điểm no (kẹp 100), đóng ô.
- No 100: mèo lắc đầu (`refusing`), không trừ món.
- Túi trống: ô ghi "Trả lời đúng để kiếm đồ ăn".
- Túi đồ **dùng chung** cả đàn.

## Kiến trúc

### KotobaCore (thuần Swift, có test)
1. **`QuizMaker`** — `make(for word:, in set:, pick:) -> Quiz?`. `Quiz` gồm `word`, `choices: [String]` (4), `correctIndex`. Trả `nil` nếu bộ có < 4 nghĩa khác nhau.
2. **`QuizSession`** — một câu đang chạy. Trạng thái: `asking`, `correct(Food)`, `wrong(chosen)`, `timedOut`, `done`. `answer(i, now)`, `tick(now)`. Thời gian truyền vào. Trả lời sau khi đã có kết quả bị bỏ qua.
3. **`FoodCatalog`** — danh sách `Food(id, name, emoji, weight, fullness)` và `roll(pick:) -> Food`.
4. **`CatNeeds`** — `fullness(at now)`, `mood(at now) -> Mood {happy, normal, hungry}`, `feed(_ food, now) -> FeedResult {ate, full}`. Lưu dạng (giá trị, mốc thời gian).
5. **`PetLifeStore`** — lưu `pet-life.json` cạnh `progress.json` (Application Support/KotobaPet): `{ inventory: {foodId: count}, cats: {skinId: {fullness, at}} }`. Điểm no gắn theo **loại mèo (skin id)**, không theo slot, để bật/tắt con khác không làm lẫn điểm. Mọi thay đổi lưu ngay. File hỏng → đổi tên `pet-life.corrupt-<ts>.json`, bắt đầu mới.

### Sửa code có sẵn
- **`AppModel`**: khi đến lượt đổi từ của một slot, gieo tỉ lệ hỏi; nếu trúng và không con nào đang hỏi và bật tính năng → tạo `QuizSession` cho slot đó. Xử lý trả lời, rớt đồ, cho ăn, tick đếm ngược, huỷ câu hỏi khi đổi bộ / số mèo / chế độ.
- **`PetBrain`**: thêm `.quizzing`, `.eating`, `.refusing`.
- **`IdleDirector` / `SocialDirector` / `WalkPlanner` / `FlockController`**: slot đang hỏi hoặc đang ăn thì đứng yên, bị loại khỏi tương tác. Mood điều chỉnh trọng số hoạt động, tỉ lệ quấn chủ và tốc độ đi.
- **`AppSettings` + `SettingsView`**: mục **Đố từ** — bật/tắt, tỉ lệ hỏi (%), số giây chờ.

### KotobaPet (UI)
- **`QuizCardView`** — thay `VocabCardView` khi slot đang hỏi: từ, cách đọc, 4 nút, thanh đếm ngược, kết quả.
- **`FeedPopover`** — ô cho ăn cạnh mèo.
- **Bong bóng 🍚** trên con đói.
- Cửa sổ đi lại chỉ nhận chuột khi đang hover một con (thẻ mở rộng). Vì vậy: bảng thu gọn hiện câu hỏi + 4 đáp án (chỉ để đọc); hover vào mèo thì thẻ mở rộng hiện 4 nút bấm được. Ô cho ăn cũng nằm trong thẻ mở rộng, đóng khi chuột rời mèo.

## Trường hợp biên
- Bộ < 4 nghĩa khác nhau → không hỏi.
- Đổi bộ từ, bớt mèo, đổi chế độ khi đang hỏi → huỷ câu, không thưởng.
- Chế độ góc (1 con) → vẫn hỏi và cho ăn được.
- Tắt app lâu → điểm no trừ theo giờ đã qua, sàn 0.
- `pet-life.json` thiếu / hỏng → khởi tạo mới, mỗi con 60.

## Test
- `QuizMaker`: 4 đáp án, đúng 1 đáp án đúng, không trùng nghĩa, bộ thiếu → `nil`.
- `QuizSession`: đúng / sai / hết giờ đúng thời điểm; trả lời sau kết quả bị bỏ qua.
- `FoodCatalog.roll`: đúng món theo pick cố định.
- `CatNeeds`: trừ theo giờ, kẹp 0–100, ngưỡng mood, cho ăn khi no bị từ chối.
- `PetLifeStore`: lưu / đọc lại, file hỏng được sao lưu.
- Chọn slot hỏi: không bao giờ 2 con cùng hỏi.
- `PetBrain`: chuyển trạng thái quizzing / eating / refusing.
- Bằng tay: bấm đáp án trên màn thứ hai, mở ô cho ăn khi mèo đang đi.

## Ngoài phạm vi
- Ảnh thật cho đồ ăn và cảnh ăn (chủ sẽ đưa sau).
- Thống kê đúng/sai, lặp lại từ hay sai.
- Mèo chết / bỏ đi khi đói lâu.

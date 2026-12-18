# KotobaPet 🐾

Ô từ vựng tiếng Nhật nổi ở góc màn hình macOS, tự đổi từ sau mỗi khoảng thời gian, kèm một con mèo pixel.

## Build & chạy

```bash
scripts/test.sh          # unit tests
scripts/build-app.sh     # tạo build/KotobaPet.app
open build/KotobaPet.app
```

Muốn dùng lâu dài: kéo `build/KotobaPet.app` vào `/Applications`, rồi bật "Khởi động cùng máy" trong 🐾 › Cài đặt… › Hệ thống.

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

## Đố từ & cho ăn

Thỉnh thoảng (mặc định 15% mỗi lần đổi từ) một con mèo hỏi lại nghĩa của từ vừa hiện. Rê chuột vào mèo để chọn đáp án trong 30 giây. Trả lời đúng thì rớt đồ ăn (🌰 Hạt, 🐟 Cá khô, hiếm có 🍲 Súp thưởng) vào túi chung. Bấm vào mèo để cho ăn. Mỗi con có điểm no riêng, giảm dần theo thời gian: no thì vui và nghịch hơn, đói thì nằm nhiều và đi chậm. Chỉnh trong 🐾 › Cài đặt… › Đố từ. Dữ liệu lưu ở `~/Library/Application Support/KotobaPet/pet-life.json`.

## Ôn tập (lặp lại ngắt quãng)

Mỗi từ đã gặp nằm trong một hộp 1–5. Trả lời đúng thì lên hộp và lâu sau mới gặp lại (10 phút → 1 giờ →
1 ngày → 3 ngày → 1 tuần); sai thì về hộp 1, vài phút sau hỏi lại; hết giờ (không ai trả lời) thì giữ hộp, 10 phút sau hỏi lại. Mèo cầm **từ đến hạn ôn**
trước; không có từ nào đến hạn thì cầm từ bất kỳ trong bộ. Mỗi ngày chỉ 20 từ mới (chỉnh được) được đưa vào
lịch ôn; hết suất thì từ mới vẫn hiện nhưng chỉ để xem, không bị nhắc lại. Từ đến hạn rời
bảng thì 80% bị đố.

Bảng lúc đầu chỉ hiện chữ Nhật ("nghĩa là gì nhỉ?"): đoán trước, vài giây sau (mặc định 5 giây) cách đọc
và nghĩa mới hiện. Rê chuột vào mèo để xem ngay. Chỉnh ở Cài đặt › Bộ từ › Ôn tập, kèm số từ chưa gặp /
đang học / đã nhớ / cần ôn. Tiến độ lưu trong `progress.json`, theo từng bộ.

## Vật phẩm & thanh Vui

🐾 › Cài đặt… › Vật phẩm để đặt ra màn hình bát ăn, cuộn len, nệm, hộp, máy cho ăn, tháp nước và trụ cào (chỉ ở chế độ đi lại); mỗi thứ đặt được nhiều cái (tối đa 10), bấm "Thêm". Rê chuột vào đồ để kéo; bấm bát để đổ đồ ăn từ túi (tối đa 5 phần, một loại) hoặc đổ nước (miễn phí, đầy bát) — thỉnh thoảng mèo rảnh lại uống, vui thêm chút — mèo nào No dưới 50 sẽ tự lại ăn, con đói nhất trước, mỗi bát một con, tới bát gần nhất (đang ngủ gật cũng dậy đi ăn; mèo để chế độ Ngủ thì không). **Tháp nước**: nước sạch luôn đầy, không cần đổ; mèo rảnh thỉnh thoảng lại uống. **Máy cho ăn**: bấm vào máy chọn một món trong túi; máy đổ đầy 5 phần, mèo ăn hết thì máy tự lấy trong túi đổ thêm, túi hết món đó thì dừng (có lại thì tự đổ tiếp). Bát và máy có bong bóng chat: báo đổ đầy, còn mấy phần, hết sạch, túi hết món, và nhắc mỗi 3 phút khi trống. Bấm cuộn len để ném, chuột phải để cất (cất từng cái; Cài đặt có nút cất hết). Mèo tự tìm tới nệm khi ngủ trưa: nằm xuống, nằm ổ bánh mì chớp mắt hoặc liếm lông, rồi ngủ (nằm nghiêng, cuộn tròn, rúc mình hay duỗi dài, có khi trở mình đổi tư thế), thỉnh thoảng kêu "Gừ gừ~", cuối cùng ngáp dậy; mèo uể oải ngủ lâu hơn. Thỉnh thoảng mèo chui vào hộp. **Trụ cào**: mèo rảnh (không uể oải) thỉnh thoảng lại cào trụ, hoặc trèo lên tầng giữa rồi nhảy lên đỉnh, ngồi ngắm hay ngủ một giấc trên đó rồi nhảy xuống; rê chuột vào mèo đang ở trên trụ thì nó vẫn ngồi yên trên đó. **Cuộn len treo trụ cào**: kéo cuộn len thả lên trụ cào (hoặc bấm trụ › Gắn cuộn len) để treo nó lên; mỗi trụ treo được 3 cuộn: dưới tầng giữa, dưới tầng đỉnh bên phải (dây dài) và bên trái (dây ngắn, mèo trèo lên tầng giữa mới vả tới). Mèo rảnh thỉnh thoảng lại vả cho đung đưa. Sau khoảng 8 cú vả, mỗi cú có thể làm đứt dây: cuộn len văng ra lăn trên sàn, mèo gần đó đuổi theo; gắn lại như cũ. Bấm trụ › Gỡ cuộn len … để lấy từng cuộn xuống; cất trụ thì cuộn len rơi xuống chỗ trụ. Chỉ mèo cùng màn hình mới dùng đồ.

Mỗi con có thanh **Vui** (bắt đầu 100): trả lời sai −10, hết giờ −5, được ăn/chơi bóng/nằm nệm/vào hộp/vuốt ve thì tăng, đói (No dưới 30) thì mỗi giờ −4. Vui thấp (dưới 30) thì mèo ù lì: nằm nhiều, đi chậm, không chơi bóng, không chơi với mèo khác.

## Chế độ (menu 🐾 › Chế độ)

- **Đi dọc mép dưới** (mặc định): mèo cầm bảng từ vựng đi qua lại trên Dock
- **Đi khắp màn hình**: mèo đi lang thang tới các điểm ngẫu nhiên
- **Ngồi ở góc**: ô từ vựng cố định, kéo đi đâu cũng được

Khi mèo đang đi, click xuyên qua được. Rê chuột vào mèo → mèo đứng lại và mở thẻ đầy đủ.

**Quấn chủ** (Cài đặt › Hiển thị, mặc định bật): khoảng một nửa số lần chọn chỗ đi, mèo đi về phía con trỏ chuột (vị trí mới nhất) và dừng cách nó
chừng 100 pt; chuột ở màn bên cạnh thì mèo đi sang màn đó. Nửa còn lại nó đi lang thang ngẫu nhiên. Tắt đi thì mèo chỉ đi lang thang.

Lúc nghỉ, mèo tự làm ngẫu nhiên: liếm chân, gãi, ngáp, meo, vồ, ăn, nằm, ngủ trưa, xù lông, nhảy,
đứng hai chân, ngoảnh lưng… (hướng theo chiều vừa đi). Thỉnh thoảng nó chạy thay vì đi; ở chế độ
đi khắp màn hình nó đi lên/xuống bằng dáng nhìn trước/sau.

## Đàn mèo (🐾 › Cài đặt… › Mèo)

Ở chế độ đi lại, bật bao nhiêu con thì bấy nhiêu con cùng đi. Mỗi con cầm một từ riêng, đổi từ theo
nhịp riêng (so le nhau), và không bao giờ có hai con cùng một từ. Ở chế độ góc chỉ có một con: chọn
con nào trong Cài đặt.

Bấm vào thẻ một con để mở hồ sơ (No, Vui, thành tích). Trong hồ sơ chọn **Tự do** (đi lại, chơi, đố
như thường) hoặc **Ngủ**: con đó nằm ngủ tại chỗ, không đi, không chơi, không đố, không nói; vuốt ve,
chọc hay cho ăn thì nó vẫn phản ứng rồi ngủ tiếp. Lựa chọn được nhớ qua các lần mở app.

Các con tự tương tác với nhau (bật/tắt từng kiểu trong Cài đặt):
- **Chào nhau**: gặp nhau thì ngồi nhìn nhau, kêu meo
- **Đổi từ**: chào xong thì đổi bảng từ cho nhau
- **Đùa nghịch**: vờn nhau rồi đuổi nhau chạy
- **Ngủ chung**: thấy bạn ngủ thì lại nằm cạnh
- **Đi theo**: lẽo đẽo theo sau con khác

Bảng từ của các con đứng gần nhau tự xếp chồng lên cho khỏi đè nhau. Rê chuột vào con nào thì con đó
mở thẻ (mỗi lúc một con) và bỏ dở trò đang chơi.

Số mèo = số sprite sheet có sẵn: thêm file `Resources/Pets/cat-<tên>.png` (cùng bố cục với pack trong
`PACK/`) rồi build lại là có thêm con mới.
Có sẵn 12 con: cam, đen, trắng, xanh xám, bò sữa, kem, socola, xám bạc, tam thể, Xiêm, mướp, Anh lông ngắn (mắt đồng). Các con
từ kem trở đi được tô lại từ mèo trắng bằng `python3 scripts/make-cat-variants.py` (chạy ở thư mục gốc).

## Nhiều màn hình

Mèo đi qua cạnh chung giữa các màn hình đặt sát nhau (Cài đặt › Hiển thị › "Đi qua các màn hình",
mặc định bật). Ở mép dưới, mèo đi hết đáy màn này thì trượt sang đáy màn bên cạnh; ở chế độ đi khắp
màn hình, thỉnh thoảng nó chọn đi sang màn kia ở cùng độ cao. Lúc mở app, các con được chia đều cho
các màn. Mèo chỉ tương tác với nhau khi ở cùng một màn. Cắm/rút màn hình thì đàn mèo được dựng lại.

## Điều khiển

- Rê chuột vào ô / mèo: ◀ ▶ đổi từ, 🔊 phát âm, ✓ đánh dấu đã thuộc
- Click vào mèo để chọc nó
- Vuốt ve: rê chuột qua lại trên người mèo — nó nằm lăn ra, thả tim (+2 Vui, mỗi phút một lần)
- Cần câu (Cài đặt › Vật phẩm › Cầm lên): túm lông đung đưa dưới chuột, mèo gần đó (không ù lì) chạy theo vồ; vồ trúng +5 Vui (mỗi con 15 giây một lần). Bấm lại để cất, hoặc để chuột yên 1 phút
- Chọc (bấm) mèo liên tục 4 lần trong vài giây thì nó giận: xù lên vồ, 💢, bỏ chạy ra xa chuột và dỗi 30 giây (không cho vuốt, không ăn; chọc nữa là giận tiếp, Vui −5)
- Mèo thỉnh thoảng nói một câu trong bong bóng (đói, buồn, vui, được ăn, được vuốt…); tắt ở Cài đặt › Mèo › Mèo nói chuyện
- ⌥J: ẩn/hiện ô (đồng hồ tạm dừng khi ẩn)
- Menu 🐾: ẩn/hiện, chế độ, bộ từ, **Cài đặt…** (⌘,) cho mọi thứ còn lại: mèo, tương tác, độ đậm nền,
  thời gian đổi từ, thứ tự, ẩn từ đã thuộc, tự phát âm, reset tiến độ, khởi động cùng máy

Tiến độ lưu ở `~/Library/Application Support/KotobaPet/progress.json`.

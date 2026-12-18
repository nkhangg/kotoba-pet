# KotobaPet 🐾

**Học từ vựng tiếng Nhật cùng đàn mèo pixel đi dạo trên màn hình macOS.**

Mỗi con mèo cầm một tấm bảng ghi một từ. Chúng đi qua đi lại dọc mép dưới màn hình, đổi từ sau mỗi
khoảng thời gian, thỉnh thoảng hỏi lại nghĩa. Trả lời đúng thì kiếm được đồ ăn để nuôi mèo; các từ
được ôn lại theo lịch lặp lại ngắt quãng, nên học mà không cần mở app nào.

![Đàn mèo cầm bảng từ vựng đi dọc mép dưới màn hình, bên cạnh trụ cào, nệm, bát ăn, tháp nước và máy cho ăn](docs/images/hero.png)

## Tính năng

- **Từ vựng luôn trong tầm mắt**: bảng chỉ hiện chữ Nhật trước để bạn đoán, vài giây sau mới hiện cách
  đọc và nghĩa. Rê chuột vào mèo để xem đủ, nghe phát âm, đổi từ, đánh dấu đã thuộc.
- **Đố từ và ôn tập**: mèo hỏi lại nghĩa bằng câu trắc nghiệm; mỗi từ nằm trong một hộp Leitner (5 hộp,
  từ 10 phút tới 1 tuần) và quay lại đúng lúc sắp quên.
- **Nuôi mèo**: trả lời đúng rớt đồ ăn; mỗi con có điểm No và Vui, đói hay buồn thì đi chậm, nằm nhiều.
- **Vật phẩm**: bát ăn, máy cho ăn tự động, tháp nước, nệm, hộp, cuộn len, trụ cào. Mèo tự tìm tới ăn,
  uống, ngủ, chơi, leo trèo.
- **Đàn mèo có tính cách**: 12 con, mỗi con cầm một từ riêng; chúng chào nhau, đổi từ, đuổi nhau, ngủ
  chung, nói chuyện trong bong bóng.
- **Không vướng việc**: click xuyên qua mèo khi đang làm việc; chạy được trên nhiều màn hình; ⌥J để ẩn.

| Đố từ | Trụ cào và cuộn len |
| --- | --- |
| ![Mèo hỏi nghĩa của một từ bằng thẻ trắc nghiệm bốn đáp án](docs/images/quiz.png) | ![Mèo cam trèo dọc thân trụ cào, hai cuộn len treo bên dưới](docs/images/cat-tree.png) |

| Chọn mèo | Vật phẩm |
| --- | --- |
| ![Cài đặt, tab Mèo: lưới 12 con mèo, tích chọn con nào cùng đi](docs/images/settings-cats.png) | ![Cài đặt, tab Vật phẩm: danh sách đồ đặt ra màn hình](docs/images/settings-items.png) |

## Cài đặt

Cần macOS 14 trở lên và Swift 6 (Xcode 16 hoặc Command Line Tools tương ứng).

```bash
scripts/test.sh          # chạy unit test
scripts/build-app.sh     # tạo build/KotobaPet.app
open build/KotobaPet.app
```

App nằm trên thanh menu (biểu tượng 🐾), không có icon ở Dock. Muốn dùng lâu dài: kéo
`build/KotobaPet.app` vào `/Applications`, rồi bật **Khởi động cùng máy** trong 🐾 › Cài đặt… › Hệ thống.

## Nạp từ vựng

Thả file `.json` vào `~/Documents/KotobaPet/`; app tự nạp lại sau khoảng 2 giây. Chọn bộ từ ở menu 🐾.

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

| Trường | Bắt buộc | Ý nghĩa |
| --- | --- | --- |
| `word` | có | Từ (kanji hoặc kana) |
| `meaning` | có | Nghĩa |
| `reading` | không | Cách đọc; dùng để phát âm |
| `example`, `exampleMeaning` | không | Câu ví dụ và nghĩa |

Từ trùng nhau (cùng `word` và `reading`) trong một file chỉ tính một lần.

## Học

### Bảng từ

Bảng lúc đầu chỉ hiện chữ Nhật kèm "nghĩa là gì nhỉ?". Sau vài giây (mặc định 5) cách đọc và nghĩa
mới hiện. Rê chuột vào mèo để mở thẻ đầy đủ: ◀ ▶ đổi từ, 🔊 phát âm, ✓ đánh dấu đã thuộc (từ đã thuộc
được ẩn đi nếu bật trong Cài đặt).

### Đố từ

Mỗi lần đổi từ, có xác suất (mặc định 15%) một con mèo hỏi lại nghĩa của từ vừa cầm. Rê chuột vào mèo
để chọn một trong bốn đáp án, trong 30 giây. Đúng thì rớt đồ ăn vào túi chung: 🌰 Hạt, 🐟 Cá khô, hiếm
khi có 🍲 Súp thưởng. Chỉnh xác suất, thời gian và âm báo ở Cài đặt › Đố từ.

### Ôn tập (lặp lại ngắt quãng)

Mỗi từ đã gặp nằm trong một hộp từ 1 đến 5:

| Trả lời | Kết quả |
| --- | --- |
| Đúng | Lên một hộp; gặp lại sau 10 phút → 1 giờ → 1 ngày → 3 ngày → 1 tuần |
| Sai | Về hộp 1, vài phút sau hỏi lại |
| Hết giờ (không ai trả lời) | Giữ nguyên hộp, 10 phút sau hỏi lại |

Mèo cầm **từ đến hạn ôn** trước; không có từ nào đến hạn thì cầm từ bất kỳ trong bộ. Từ đến hạn rời
bảng thì 80% bị đố. Mỗi ngày chỉ 20 từ mới (chỉnh được) được đưa vào lịch ôn; hết suất thì từ mới vẫn
hiện để xem nhưng không bị nhắc lại. Cài đặt › Từ vựng hiện số từ chưa gặp / đang học / đã nhớ / cần ôn
của từng bộ.

## Nuôi mèo

### No và Vui

Mỗi con có điểm **No** riêng, giảm 5 mỗi giờ (cả khi tắt app). Bấm vào thẻ mèo để cho ăn từ túi, hoặc
để đồ ăn trong bát cho nó tự ăn.

Thanh **Vui** bắt đầu ở 100:

| Tăng | Giảm |
| --- | --- |
| Được ăn, uống nước, chơi cuộn len, nằm nệm, vào hộp, leo trụ cào, được vuốt ve, vồ cần câu | Trả lời sai −10, hết giờ −5, bị chọc giận −5, đói (No dưới 30) −4 mỗi giờ |

Vui dưới 30 thì mèo ù lì: nằm nhiều, đi chậm, không chơi bóng, không leo trèo, không chơi với mèo khác.

### Vật phẩm

Đặt ra ở 🐾 › Cài đặt… › Vật phẩm (chỉ ở chế độ đi lại). Mỗi loại đặt được tối đa 10 cái. Rê chuột vào
đồ để kéo đi chỗ khác; bấm vào đồ để mở menu; chuột phải để cất.

| Vật phẩm | Dùng thế nào |
| --- | --- |
| **Bát ăn** | Bấm để đổ đồ ăn từ túi (tối đa 5 phần, một loại) hoặc đổ nước (miễn phí, đầy bát). Mèo No dưới 50 tự lại ăn, con đói nhất trước, mỗi bát một con; đang ngủ gật cũng dậy đi ăn. |
| **Máy cho ăn** | Chọn một món trong túi; máy đổ đầy 5 phần, mèo ăn hết thì tự lấy thêm trong túi cho tới khi túi hết món đó. |
| **Tháp nước** | Nước sạch luôn đầy, không cần đổ; mèo rảnh thỉnh thoảng lại uống. |
| **Nệm** | Mèo ngủ trưa thì tìm tới: nằm xuống, nằm ổ bánh mì hoặc liếm lông, rồi ngủ (nằm nghiêng, cuộn tròn, rúc mình, duỗi dài, có khi trở mình), kêu "Gừ gừ~", cuối cùng ngáp dậy. |
| **Hộp** | Thỉnh thoảng mèo chui vào ngồi. |
| **Cuộn len** | Bấm để ném, mèo gần đó chạy theo đá. |
| **Trụ cào** | Mèo cào trụ, hoặc trèo lên tầng giữa rồi nhảy lên đỉnh, ngồi ngắm hay ngủ một giấc rồi nhảy xuống. |
| **Cần câu** | Cầm lên (không đặt): túm lông đung đưa dưới chuột, mèo chạy theo vồ. Bấm lại để cất, hoặc để chuột yên 1 phút. |

Bát, máy cho ăn và tháp nước có bong bóng chat: báo đổ đầy, còn mấy phần, hết sạch, túi hết món, và
nhắc mỗi 3 phút khi trống. Mèo chỉ dùng đồ ở cùng màn hình với nó.

### Treo cuộn len lên trụ cào

Kéo một cuộn len thả lên trụ cào (hoặc bấm trụ › **Gắn cuộn len**) để treo nó lên. Mỗi trụ có 3 móc:

- dưới tầng giữa;
- dưới tầng đỉnh, bên phải: dây dài, mèo đứng dưới đất vả;
- dưới tầng đỉnh, bên trái: dây ngắn, mèo trèo lên tầng giữa mới vả tới.

Mèo rảnh thỉnh thoảng lại vả cho cuộn len đung đưa. Sau khoảng 8 cú, mỗi cú có thể làm đứt dây: cuộn
len văng ra lăn trên sàn, mèo gần đó đuổi theo. Gắn lại như cũ, hoặc bấm trụ › **Gỡ cuộn len …** để lấy
từng cuộn xuống.

## Đàn mèo

Có sẵn 12 con: cam, đen, trắng, xanh xám, bò sữa, kem, socola, xám bạc, tam thể, Xiêm, mướp, Anh lông
ngắn. Ở chế độ đi lại, tích bao nhiêu con trong Cài đặt › Mèo thì bấy nhiêu con cùng đi. Mỗi con cầm
một từ riêng, đổi từ so le với nhau, không bao giờ hai con cùng một từ.

Bấm vào một con trong Cài đặt để mở hồ sơ (No, Vui, thành tích) và chọn **Tự do** (đi lại, chơi, đố
như thường) hoặc **Ngủ** (nằm ngủ tại chỗ, không đi, không đố, không nói).

Các con tự tương tác với nhau, bật/tắt từng kiểu ở Cài đặt › Mèo:

- **Chào nhau**: gặp nhau thì ngồi nhìn nhau, kêu meo
- **Đổi từ**: chào xong thì đổi bảng từ cho nhau
- **Đùa nghịch**: vờn nhau rồi đuổi nhau chạy
- **Ngủ chung**: thấy bạn ngủ thì lại nằm cạnh
- **Đi theo**: lẽo đẽo theo sau con khác

Lúc rảnh mèo tự liếm chân, gãi, ngáp, meo, vồ, ngủ trưa, xù lông, nhảy, đứng hai chân…, và thỉnh
thoảng nói một câu trong bong bóng (tắt ở Cài đặt › Mèo › Mèo nói chuyện). Bảng từ của các con đứng
gần nhau tự xếp chồng cho khỏi đè nhau.

## Chế độ và điều khiển

Chọn ở menu 🐾 › Chế độ:

- **Đi dọc mép dưới** (mặc định): mèo đi qua lại phía trên Dock.
- **Đi khắp màn hình**: mèo đi lang thang tới các điểm ngẫu nhiên, đi lên/xuống bằng dáng nhìn trước/sau.
- **Ngồi ở góc**: một ô từ vựng cố định với một con mèo, kéo đi đâu cũng được.

| Thao tác | Kết quả |
| --- | --- |
| Rê chuột vào mèo | Mèo đứng lại, mở thẻ đầy đủ (và trả lời câu đố) |
| Bấm vào mèo | Chọc nó; chọc 4 lần liền thì nó giận, bỏ chạy và dỗi 30 giây |
| Rê chuột qua lại trên người mèo | Vuốt ve: nó nằm lăn ra, thả tim |
| ⌥J | Ẩn/hiện mèo (đồng hồ đổi từ tạm dừng khi ẩn) |
| Menu 🐾 | Ẩn/hiện, chế độ, bộ từ, **Cài đặt…** (⌘,) |

Khi mèo đang đi, chuột click xuyên qua chúng xuống cửa sổ bên dưới. **Quấn chủ** (Cài đặt › Hiển thị):
khoảng một nửa số lần, mèo đi về phía con trỏ chuột và dừng cách nó chừng 100 pt.

### Nhiều màn hình

Bật Cài đặt › Hiển thị › **Đi qua các màn hình** thì mèo đi qua cạnh chung giữa các màn hình đặt sát
nhau. Lúc mở app, các con được chia đều cho các màn; cắm/rút màn hình thì đàn mèo được dựng lại. Mèo
chỉ tương tác với nhau và với đồ ở cùng một màn.

## Dữ liệu

| File | Nội dung |
| --- | --- |
| `~/Documents/KotobaPet/*.json` | Bộ từ vựng của bạn |
| `~/Library/Application Support/KotobaPet/progress.json` | Tiến độ ôn tập, từ đã thuộc, theo từng bộ |
| `~/Library/Application Support/KotobaPet/pet-life.json` | No/Vui, túi đồ ăn, vật phẩm, thành tích của mèo |

Nên thoát app trước khi sửa tay các file này.

## Phát triển

```
Sources/KotobaCore/   Logic thuần, không phụ thuộc AppKit: chia từ, ôn tập, nhu cầu mèo,
                      đi lại, tương tác, vật phẩm. Có unit test.
Sources/KotobaPet/    App: thanh menu, overlay, vẽ sprite, Cài đặt (SwiftUI + AppKit).
Tests/KotobaCoreTests/ Swift Testing.
Resources/Pets/       Sprite sheet mèo: cat-<tên>.png
Resources/Icons/      Icon pixel, sinh bởi scripts/make-pixel-icons.py
```

- Thêm mèo: thêm `Resources/Pets/cat-<tên>.png` (bố cục giống các sheet có sẵn: khung 64×64, cùng thứ
  tự dòng) rồi build lại. Các con từ kem trở đi được tô lại từ mèo trắng bằng
  `python3 scripts/make-cat-variants.py`.
- Vẽ lại icon vật phẩm và đồ ăn: `python3 scripts/make-pixel-icons.py` (thêm `--preview` để xem tất cả
  trên một tấm).

# Mèo đi qua nhiều màn hình — Design

Ngày: 2026-12-14 · Trạng thái: đã duyệt (cách A: các màn nối thành một sân chơi)

## Vấn đề

Ở chế độ đi lại, cả đàn mèo chỉ ở trên một màn (màn có ô góc). Người dùng có 2 màn đặt cạnh nhau
(Mi 27 bên trái, có Dock; HP E243i bên phải, lệch cao 73 pt) và muốn mèo đi qua lại cả hai.

macOS để mặc định "Displays have separate Spaces": một cửa sổ không trải qua 2 màn được. Vì thế mỗi
màn có một overlay riêng, và mèo được **chuyển** từ overlay này sang overlay kia khi đi qua cạnh chung.

## Hành vi

- Hai màn **kề nhau** khi frame của chúng chung một cạnh (sai số 1 pt) và đoạn chung dài ít nhất 40 pt.
  Xét cả trái/phải và trên/dưới. Màn đặt cách nhau thì không kề.
- Cạnh có màn kề là một **cửa**; cạnh còn lại vẫn là tường như trước.
- **Mép dưới:** một chặng đi vượt qua cạnh trái/phải có cửa thì không bị chặn ở mép: mèo đi tới mép,
  trượt ra cho tới khi nửa con mèo qua cạnh, rồi hiện ở cạnh đối diện của màn kia (nửa con đã vào),
  trên đáy màn đó, và đi tiếp vào trong 120–400 pt. Hai đáy lệch nhau thì mèo đổi sang độ cao mới.
  Cửa trên/dưới không dùng ở chế độ này.
- **Đi khắp màn hình:** mỗi lần chọn chặng mới, với xác suất 0,25 (khi màn có cửa) mèo chọn một điểm
  ngẫu nhiên trên đoạn cửa (phần chung của hai visibleFrame), đi tới đó rồi sang màn kia ở cùng độ cao
  (hoặc cùng x nếu là cửa trên/dưới), rồi đi tiếp vào trong.
- Mèo đang chơi trò với bạn (có script), đang được hover hoặc đang chuyển màn thì không bắt đầu chặng
  ra cửa, và SocialDirector không chọn nó.
- **Lúc mở app:** mèo được chia lần lượt cho các màn, bắt đầu từ màn có ô góc. 1 con thì ở màn đó.
- **Theo từng màn:** giữ khoảng cách 70 pt, tản ra, chào/đùa/ngủ chung/đi theo/đổi từ, xếp bảng từ
  chỉ xét các con trên cùng màn. Hover mở thẻ được ở mọi màn, mỗi lúc một con.
- **Cắm/rút màn hình:** dựng lại toàn bộ đàn (vị trí mới, chia lại các màn).
- **Tuỳ chọn** "Đi qua các màn hình" (Cài đặt › Hiển thị), mặc định bật. Tắt hoặc chỉ có 1 màn:
  một overlay trên màn có ô góc, không cửa — y như hiện tại.
- Chế độ ngồi ở góc không đổi.

## Kiến trúc

**KotobaCore (logic, có test)**

- `ScreenLayout(frames:)` → `doors(from:) -> [Door]`; `Door { edge: Edge, to: Int, span: ClosedRange<CGFloat> }`
  (span theo toạ độ toàn cục: y cho cạnh trái/phải, x cho trên/dưới). `Edge { left, right, top, bottom; opposite }`.
- `WalkPlanner`:
  - `exits: [Exit]`, `Exit { edge, span }` theo toạ độ origin cục bộ; `exitChance` (mặc định 0,25).
  - Mép dưới: chặng vượt cạnh trái/phải có exit → đích là mép đó, chặng được đánh dấu là chặng ra cửa.
  - Đi khắp: với `exitChance`, đích là một điểm ngẫu nhiên trên span của một exit.
  - `WalkSnapshot.exited: Exit?` khác nil đúng tick mèo tới cửa. `exiting` (chặng hiện tại có ra cửa
    không) để controller/social biết. `goTo`, `relocate` và chặng mới xoá trạng thái ra cửa.

**KotobaPet**

- `FlockController`: một `OverlayPanel` cho mỗi màn dùng được; mỗi `CatActor` có `screen` và
  `doors` (song song với `planner.exits`). Khi snapshot báo `exited`: trượt tới điểm nửa-con-qua-cạnh,
  xong thì chuyển `host` sang overlay đích, tạo `WalkPlanner` mới cho màn đó (bounds, exits,
  neighbours), đặt host ở điểm vào (nửa con ngoài cạnh) và `goTo` vào trong cùng dáng đi.
- Hover, social, sign stacking, neighbours chạy theo nhóm màn. `onScreensChanged` → AppDelegate dựng lại.
- `AppSettings.crossScreens` (mặc định true), `AppModel.crossScreens` + `setCrossScreens`, toggle trong
  Cài đặt › Hiển thị; thay đổi → `onLayoutChange`.

## Kiểm thử

- `ScreenLayoutTests`: cạnh nhau (layout thật của người dùng), xếp trên/dưới, lệch nhau, đặt cách nhau,
  đoạn chung < 40 pt.
- `WalkPlannerTests`: mép dưới vượt cạnh có exit → `exited`; không exit → bị chặn như cũ; đi khắp
  với `exitChance = 1` → đích nằm trên span; `goTo` xoá trạng thái ra cửa.
- Chạy thật trên 2 màn: chụp mèo sang màn HP ở cả hai chế độ; đo CPU với 1 và 3 con.

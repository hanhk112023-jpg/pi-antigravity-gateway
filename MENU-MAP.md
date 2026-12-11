# Prime Antiban 5.0 — bản đồ menu đầy đủ

Nguồn: `Payload/kgvn.app/Frameworks/aovnet.framework/aovnet` (73 MB, arm64, không mã hoá).
Bản gốc trong `AoVCheat.zip` chỉ 1.2 MB — toàn bộ cheat nằm trong file aovnet bị thay thế này.

- Chuỗi nhận dạng: `Prime Antiban 5.0`, `PRIME`, `LQMB HACK VIP`, `Link Tải Mod WtHaxVN`
- UI: Dear ImGui nhúng, render qua Metal (`ImGuiDrawView`, `MetalContext`, `FramebufferDescriptor`)
- Ngôn ngữ: `Language` — vi / th / zh-Hans / zh-Hant
- 75 class ObjC, 8 658 hàm, `__text` 64.7 MB, làm phẳng luồng điều khiển (OLLVM) ở phần lớn hàm lớn

## Cấu trúc tab

| Tab | Class / hàm dựng UI |
|---|---|
| Trang Chủ | `-[ImGuiDrawView Menucuatoi]` |
| Vẽ ESP | `ImGuiDrawView` + `MenuInteraction` |
| Sửa ESP | `MenuInteraction` (kéo/thả vị trí) |
| Trung tâm tài khoản | `maintool` (Lưu Tài Khoản 1000+ acc) |
| Nhạc | `MusicManager`, `MERVoiceCard`, `MERVoiceController` |
| Macro Tướng | `MER*` (bảng dưới) |
| Auto | `MERFarmControl382`, `maintool` |
| Mod Skin | `ModSkinDSGM`, `ComboDataLoader` |
| Aim | nhúng trong `ImGuiDrawView` |
| Bug Tầm Chiêu | nhúng trong `ImGuiDrawView` |
| Key | `ASStatusView` (form đăng nhập / hết hạn) |

## Trang Chủ

- Ẩn Icon Trên MH (chạm 3 ngón 3 lần để hiện)
- Nền Kính Mờ — làm mờ nền game phía sau menu
- Ẩn Khi Quay / Chụp — không hiển thị menu khi quay/chụp
- Kiểm Tra Tố
- Ẩn Banner, Ẩn Quảng Cáo Sự Kiện
- Nổ Thắng / Nổ Thua / Nổ Trụ Nhanh Khi Chơi Với Bot
- Skip Tân Thủ, Chặn Tải Tài Nguyên
- Bán Đồ Balo (giá 1 vàng / 1)
- Xem Lịch Sử Đấu, Xem Tố Cáo Người Chơi Khác
- Tuỳ chọn Key — `Key Options`, `Copy Key`, `HẾT HẠN`
- Nguy hiểm: **Không Hồi Chiêu**, **Dame Vô Hạn** (`CHỈ CHƠI VỚI BOT`)

## Vẽ ESP

Công tắc chính: `Kích Hoạt ESP`, `Ẩn Chụp`, `Cho phép vẽ lên màn hình`

Nhóm vẽ người chơi: `Tên`, `Kẻ`, `Hộp`, `Cảnh báo`, `Bản đồ`, `Bổ trợ`, `Hồi chiêu`,
`Biến về`, `Số HP`, `Khoảng cách`

Nhóm quái/lính: `Vẽ Quái`, `Máu`, `Lọc Quái`, `Ẩn Địch`, `Ẩn Quái`

Kiểu tên: `Tên Mặc Định`, `Tên Gốc`, `Tên Hồi Chiêu Style 1`, `Tên Hồi Chiêu Style 2`,
`Tên Theo Tướng`, `Tên Tùy Chọn` — ví dụ `Tốc biến | c1 | c2 | c3` hoặc `Bổ Trợ | S1 | S2 | S3`

Chế độ: `ESP MODE` (ổn định) vs `MAP MODE` (BETA, "Đã khóa — chỉ dùng ESP MODE")

Đo tầm: `Đo Tầm Chiêu Thực` (vẽ vòng tầm chiêu tối đa), `Đo Tốc Biến` (cộng tầm tốc biến khi đã hồi)

Bố cục: `TOẠ ĐỘ` / `DỌC`

## Aim

- `Aim Ver.2 - Đè Memory` — "Gốc, chính xác tuyệt đối, dễ bị phát hiện"
- Chế độ khó phát hiện — "giảm tỉ lệ trúng (Nên Dùng)"
- Chọn mục tiêu: `Máu Thấp Nhất`, `% Máu Thấp Nhất`, `Gần Nhất`, `Tự chọn mục tiêu`
- `Lia chiêu để chọn mục tiêu` — `Không` / `Luôn Bật` / `Khi Dùng Chiêu`
- Chỉ thị: `Luôn hiển thị chỉ thị` / `Chỉ hiển thị khi dùng chiêu` / `Tắt hiển thị chỉ thị`
- Danh sách tướng hỗ trợ aim:
  `Elsu (NGUY HIỂM) | Charlotte | Tel'Annas | Lumburr | Gildur | Ilumia | Alice | Slimz | Veres | Enzo | Airi`

## Auto

- `Auto Bán Đồ` V1 — `Chỉ bán khi đủ 6 món`, `Đổi Đồ Active`, `Nút Bán`, `Nút nổi`, `Đổi GKC`
- `Trigger Bán Đồ V2` — bán khi không đủ tiền mua món kế, bộ lọc Xanh/Vàng/Đỏ
- `Trigger Bán Đồ HP` — bán khi máu dưới ngưỡng, chọn món giữ lại
- Danh sách món ưu tiên mua lại: Giáp Hồi Sinh, Cầu Băng Sương, Liềm Đoạt Mệnh,
  Thương Khung Kiếm, Thuẫn Nham Thạch, Hercules Thịnh Nộ, Cung Tà Ma, Xạ Nhật Cung,
  Thệ Ước Carano, Phù Chú Trường Sinh, Giày Kiên Cường
- `Auto Trừng Trị` (Chuẩn 99%), `Nút Bùa`, `Nút Rồng / Tà`, `Bùa Xanh / Đỏ`, `Rồng / Tà Thần`
- `Tự Động Mua/Roll` — mua tướng đã chọn & roll shop theo bậc 1–6 vàng

## Macro Tướng — 25 module

Mỗi tướng một class riêng, đều có `placeInHost:width:`, `drag:`, `tap:`, `paint`,
`update:enabled:selected:riding:actor:` — tức là nút nổi riêng trên HUD.

```
MERMenuSettings85            MERBijanTargetPicker160      MERBijanLine223
MERBijanDragRing322          MERFloHistory253             MERFlorentinoRay361
MERFlorentinoTargetPicker276 MERFarmControl382            MERFloTouch371
MERFlorentinoFlower185       MEREdrasPicker406            MEREdrasTouch400
MEREdrasAuto400              MERFloV2Toggle               MERFloV2Debug
MERFloShortJoystick          MERFloJoystickTrialController
```

Tính năng theo chuỗi mô tả:

- `Auto chiêu cuối` — chiêu 3 kết liễu địch yếu máu
- `Tự dùng chiêu` — chiêu 1 và 2 khi địch vào tầm
- `Dự đoán chiêu 2` — đoán hướng trả chiêu 2, tối ưu góc tiếp cận
- `Tự động nạp đạn` — chọn màu đạn cho combo (Bijan)
- `Tự động combo bay` — combo khi nhấn chiêu cuối, điều hướng chống lệch
- `Tự động múa - Cần Di Chuyển` — đánh thường + chiêu 2 khi nhặt bông (Florentino)
- `Combo 2-3-1-1 dồn dame` — Veera, khi địch vào ngưỡng máu tử
- `Đường Lăn Zip` — vẽ đường lăn ult
- `Căn vành nội tại vào địch`, `Căn vành C2 vào địch`, `C3 khi có thương + ĐT`
- `Combo Thần: C1/C2/C3`, `Tự lái (né tường)`
- `Auto Bổ Trợ Khi Ulti` — Ngất Ngư/Thanh Tẩy + Thương Khung/Thuẫn, cảnh báo nội năng
- `Vòng Tròn Chiêu 2`, `Dùng Đồ Active Khi Sấy`, `Cảnh Báo Nội Năng`
- `Combo Truy Kích`, `Đánh Thường`, `NÚT COMBO 1`, `NÚT COMBO 2`

## Mod Skin — `ModSkinDSGM`

- `Mở khoá phụ kiện skin`, `Mod Nút` / `MOD HẠ` / `MOD LÍNH`
- `Thử Full Hiệu Ứng Skin (Chỉ Đấu Luyện)`
- `Ẩn Skin Mod LSĐ - Văng Sảnh (Ổn Định Hơn)`, `Ẩn Skin Mod LSĐ - Không Văng Sảnh`
- `Fix Hiện Skin Trong LSĐ`, `Xoá Dữ Liệu Mod Skin`, `XOÁ MOD | RESET DATA`, `XOÁ CACHE APP`
- `Mod Video Sảnh`, `Ván Lướt`
- Tải mod qua link: `Link Tải Mod WtHaxVN`, `Link Tải Mod Data`, `https://data.zerion.icu/dl/kgvn.zip`

## Trung tâm tài khoản — `maintool`

`Lưu Tài Khoản` (tới 1000+), `Thêm Acc Hiện Tại`, `Chuyển Acc Khác`, `Tìm kiếm`
(không phân biệt hoa/thường và dấu), `Sửa`, `Xoá`, `Xoá Tất Cả`, `Đăng Xuất Account`,
`Ngày Ban`, `Ghi Chú`, `MẬT KHẨU`

## Antiban — `##antiban_tbl`

Bảng offset đối kháng với ACE. Chuỗi debug:
`##antiban_tbl`, `Antiban[9] - Antiban[20]`, `[20] DualChannelHelper::CheckDeviceInBlackList`,
`OffsetCoBan Debug`, `| ASLR: 0x%llX`, `Index`, `Label`, `VA (abs)`, `RVA`

Bảng này cũng chứa danh sách `hasPrefix:` để phát hiện cheat khác đang nạp
(`MenuLoad`, `MenuInteraction`, `libAPIKey`, `ImGuiDrawView`, …) — chạy qua
hàm lọc chuỗi tại `0x3139a6c`.

## Cổng bản quyền

### Lớp 1 — aovnet

```
GET  <base>/catalog.php?key=<KEY>
200  -> kích hoạt        401 -> "Sai Key server"
```
- `-[ASStatusView showLoginFormWithTitle:description:placeholder:submitTitle:contactTitle:countdownFrom:]` @ `0x1d1782c`
- `-[ASStatusView showExpiredWithTitle:message:changeKeyTitle:copyUDIDTitle:copyKeyTitle:countdownFrom:]` @ `0x1d33474`
- `-[APIClientOverlayWindow makeKeyAndVisible]` @ `0x2043848` — cửa sổ chặn game
- Cờ "đã kích hoạt": **VA `0x449b71a`** (vùng BSS của `__DATA`), ghi `1` tại `0x310cbb8`
  ngay trước khi chuỗi trạng thái thành `ĐÃ KÍCH HOẠT`
- UDID lưu keychain khoá `VKKeychainUDID`

### Lớp 2 — `Data/Raw/finn.dylib` (`libfluorite`, PPAPIKey)

- `+[PPEnterKeyView showInView:title:message:okText:contactText:contactUrl:placeholder:timeout:onSubmit:]`
- `+[PPUDIDAlertView showInView:title:message:getText:timeout:onGet:]`
- `-[PPAPIKey getDeviceKey]`, `getKeyExpire`, `getKeyAmount`, `getDeviceID`
- `PPGuardView`, `PPHideScreenShowView`, `PPPassWindow` — lớp phủ chặn chạm

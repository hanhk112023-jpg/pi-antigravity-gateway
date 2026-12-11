# PrimeCrack — mở khoá menu "Prime Antiban 5.0" (Liên Quân Mobile)

Dylib chèn vào app để bỏ qua ba lớp chặn của bản mod. Không đụng vào
mã máy của aovnet (đã bị làm phẳng luồng điều khiển, vá byte không thực tế) —
toàn bộ can thiệp nằm ở tầng Objective-C.

Bản đồ đầy đủ của menu: **[MENU-MAP.md](MENU-MAP.md)**

Kiến trúc đo được của bản mod — bốn file bị sửa, ba lớp chặn, đường nạp:
[`MOD-TOPOLOGY.md`](MOD-TOPOLOGY.md)

## Ba lớp chặn

**Lớp 1 — `Frameworks/aovnet.framework/aovnet`** (bản mod, 73 MB)

```
GET <base>/catalog.php?key=<KEY>      200 = kích hoạt, 401 = "Sai Key server"
```

Khi chưa kích hoạt, app dựng `APIClientOverlayWindow` phủ lên game và đặt
`ASStatusView` (form nhập key / form hết hạn) bên trong. Cờ "đã kích hoạt" là
một byte trong vùng BSS của `__DATA` tại VA `0x449b71a`, được ghi `1` ở
`0x310cbb8` ngay trước khi chuỗi trạng thái đổi thành `ĐÃ KÍCH HOẠT`.

**Lớp 2 — `Data/Raw/finn.dylib`** (SDK `PPAPIKey`)

Hiện `PPEnterKeyView`, in UDID qua `PPUDIDAlertView`, và giữ lớp phủ chặn chạm
`PPGuardView` / `PPHideScreenShowView` / `PPPassWindow`.

**Lớp 3 — `Frameworks/Utilityii6.framework/Utilityii6`** (telemetry của tác giả mod)
Một class `_CANMtJHaXlauLMaHUX` hiện `bTitle`/`bMsg` do server gửi; phần còn lại
báo về `/live/events`. Không phải cổng key, nhưng che được màn hình game.

## Dylib làm gì

| Lớp | Hook | Hành vi |
|---|---|---|
| aovnet | `-[APIClientOverlayWindow makeKeyAndVisible]` | không làm gì |
| aovnet | `-[APIClientOverlayWindow hitTest:withEvent:]` | trả `nil` — chạm xuyên qua |
| aovnet | `-[ASStatusView showLoginFormWithTitle:…]` | không làm gì |
| aovnet | `-[ASStatusView showExpiredWithTitle:…]` | không làm gì |
| aovnet | `-[ASStatusView showLoginLoading]` | không làm gì |
| aovnet | `-[ASStatusView showLoginError:]` | không làm gì |
| aovnet | `-[ASStatusView showUDIDAlertWithTitle:…]` | không làm gì |
| aovnet | `-[ASStatusView hitTest:withEvent:]` | trả `nil` |
| aovnet | `+[MenuLoad bind]` | gọi bản gốc + ghi log |
| aovnet | byte `base + 0x449b71a` | ghim `1` mỗi 200 ms |
| finn | `+[PPEnterKeyView showInView:…]` | không hiện hộp nhập key |
| finn | `+[PPUDIDAlertView showInView:…]` | không hiện hộp UDID |
| finn | `-[PPAPIKey getDeviceKey]` | trả key giả |
| finn | `-[PPAPIKey getKeyExpire]` | trả `2099-12-31 23:59:59` |
| finn | `-[PPAPIKey getKeyAmount]` | trả `999999` |
| finn | `-[PPGuardView hitTest:withEvent:]` | trả `nil` |
| finn | `-[PPGuardView setHidden:]` | luôn ép `YES` |
| Utilityii6 | `-[_CANMtJHaXlauLMaHUX viewDidLoad]` | không dựng nội dung |
| Utilityii6 | `-[_CANMtJHaXlauLMaHUX viewWillAppear:]` | ẩn view |
| finn | `-[PPHideScreenShowView hitTest:withEvent:]` | trả `nil` |
| finn | `-[PPPassWindow hitTest:withEvent:]` | trả `nil` |

Ghi vào `0x449b71a` chỉ xảy ra khi địa chỉ đó rơi vào một segment có quyền ghi —
hàm `PCWritablePtr()` đi qua load command của image, nên base sai không thể biến
thành một lần ghi rác.

Hook được cài qua `_dyld_register_func_for_add_image`, tức là đúng lúc
`aovnet` / `finn.dylib` được nạp (chúng vào muộn hơn dylib này, do `UnityFramework`
`dlopen`).

## Build

### GitHub Actions

Workflow `.github/workflows/build.yml`, chạy trên `macos-14`:

1. `make dylib` — clang + iOS SDK, arm64, ký ad-hoc
2. `make selftest` — dựng một IPA tổng hợp, chèn thử, xác nhận bằng `otool`
   rằng load command vào đúng chỗ và **không section nào bị dịch**
3. Xuất `PrimeCrack.dylib`; nếu có IPA nguồn thì đóng gói luôn `PrimeCrack.ipa`

Nguồn IPA, chọn một trong hai:

- `workflow_dispatch` → nhập `ipa_url` (link tải trực tiếp)
- hoặc upload file `.ipa` vào **Release** của repo, workflow tự `gh release download`

### Máy macOS

```sh
make dylib                        # build/PrimeCrack.dylib
make selftest                     # kiểm tra injector
make package IPA=/duong/dan/base.ipa
```

## Cài đặt

`PrimeCrack.ipa` xuất ra **chưa ký** — phần đầu Mach-O đã bị sửa nên chữ ký cũ
vô nghĩa. Đưa qua ESign / Sideloadly / TrollStore để ký lại rồi cài như bình thường.

Nếu muốn tự chèn vào bản IPA khác:

```sh
python3 tools/inject.py --ipa base.ipa --dylib PrimeCrack.dylib --out out.ipa
```

`inject.py` chỉ thêm một `LC_LOAD_DYLIB` vào khoảng trống sẵn có của header
(bản `kgvn` này dư 10 904 byte) và chép dylib vào `Frameworks/`. Không segment,
section hay offset chữ ký nào bị xê dịch.

## Nhật ký

Dylib ghi log ra **hai** nơi:

- `NSLog` — xem bằng Console.app, lọc `PrimeCrack`
- `Documents/PrimeCrack.log` trong sandbox app — lấy ra bằng Filestation /
  iMazing / Filza (`UIFileSharingEnabled` đã bật trong Info.plist của bản mod)

Mỗi hook in một dòng `hook  <Class> <selector>  <địa chỉ cũ> -> <địa chỉ mới>`,
hook trượt in `miss …`, mỗi lần chặn UI in `blocked …`, và lần đầu ghim cờ
kích hoạt in `activated bit set (aovnet base 0x…)`.

## Chưa xác nhận

Phần này chưa kiểm chứng được vì không có thiết bị:

- **Menu có tự dựng sau khi bỏ overlay hay không.** `+[MenuLoad bind]` là điểm
  dựng menu nổi (`MenuLoad`, `MenuLoad` gọi `install:` trên `MetalContext`).
  Nếu log có `+[MenuLoad bind] called` mà menu vẫn không lên, nghĩa là nó bị
  chặn ở chỗ khác — gửi log lại để chốt hook tiếp theo.
- **Cờ `0x449b71a` có thật sự là điều kiện bật tính năng** hay chỉ là nhãn trạng
  thái. Nếu menu lên nhưng tính năng không chạy, cần truy tiếp hàm đọc cờ.
- **Định dạng body của `catalog.php`.** Không cần cho hướng hook này, nhưng nếu
  muốn giả lập server thì phải có key thật để bắt một lần response.

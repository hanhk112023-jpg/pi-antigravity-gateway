# Kiến trúc bản mod — số đo thật, không phải suy đoán

Tất cả số dưới đây đo trực tiếp trên bản giải nén tại `/root/lqm/Payload/kgvn.app`,
so với bản sạch nằm trong `Payload/kgvn.app/AoVCheat.zip` (616 mục, `kgvn.app/` đầy đủ).

## 1. Bốn thứ bị sửa, không phải một

| # | Đường dẫn | Bản sạch | Bản mod | Việc đã làm |
|---|---|---|---|---|
| 1 | `kgvn` | 88 272 B, 61 load cmd | 88 272 B, **62** load cmd | thêm `LC_LOAD_DYLIB @executable_path/Frameworks/Utilityii6.framework/Utilityii6` |
| 2 | `Frameworks/UnityFramework.framework/UnityFramework` | 128 load cmd | **133** load cmd | **+** `@executable_path/Data/Raw/finn.dylib`, **+** `@executable_path/Frameworks/Utilityii6.framework/Utilityii6`, **−** `@rpath/AWSCognito.framework/AWSCognito` |
| 3 | `Frameworks/aovnet.framework/aovnet` | **1 258 624 B** | **73 462 304 B** | thay nguyên file — 58× dung lượng |
| 4 | `Frameworks/Utilityii6.framework/` | không có | 1 336 176 B | thêm mới |

`finn.dylib` (23 457 664 B) cũng là file thêm mới, nằm ngoài `Frameworks/`.

## 2. Đường nạp

```
kgvn  (62 load cmd)
 ├─ ... Foundation/CoreFoundation/libobjc ...
 └─ Utilityii6.framework/Utilityii6        ← thêm bởi mod, cuối danh sách
        │
        └─ (dlopen runtime) UnityFramework.framework/UnityFramework   (133 load cmd)
              ├─ @rpath/aovnet.framework/aovnet      ← payload cheat, ImGui + llama.cpp
              ├─ @executable_path/Data/Raw/finn.dylib ← cổng key PPAPIKey
              ├─ Utilityii6.framework/Utilityii6      ← nạp lần hai
              └─ @rpath/anort.framework/anort, anogs, BqCCS, DataDomeSDK, ...
```

`PrimeCrack.dylib` chèn vào **kgvn**, nên nó nằm trong tiến trình trước cả
`UnityFramework`. `_dyld_register_func_for_add_image` bắt từng image lúc nó vào,
hook được cài đúng lúc lớp đó vừa map xong — trước khi constructor của nó chạy xong
và trước mọi `dlopen` của game.

## 3. Ba lớp chặn, không phải hai

### A — `aovnet` (payload cheat, 73 MB)

Cổng key: `GET <base>/catalog.php?key=<KEY>`, 200 = hợp lệ, 401 = `Sai Key server`.
Base URL giải mã từ 30 byte tại `0x335cb00` → `https://hn.yong38.com/mymusic`.

Trong lúc chờ: `APIClientOverlayWindow` gọi `makeKeyAndVisible` (`0x2043848`),
`ASStatusView` dựng form đăng nhập / hết hạn (`0x1d1782c`, `0x1d33474`).
Bit "đã kích hoạt": VA `0x449b71a` (`__DATA`, zero-fill), ghi `1` tại `0x310cbb8`
ngay trước chuỗi `ĐÃ KÍCH HOẠT`.

Đây cũng là chỗ chứa **menu**: `ImGuiDrawView`, `MenuLoad`, `maintool`, 17 module
`MER*`, và 3 243 tham chiếu nhãn trong `__cstring` — xem `MENU-MAP.md` và
`dump/menu-code.txt`.

### B — `finn.dylib` (SDK `PPAPIKey`, 23 MB)

`PPEnterKeyView` (hộp nhập key), `PPUDIDAlertView`, `PPGuardView`,
`PPHideScreenShowView`, `PPPassWindow`. Trạng thái đọc qua
`+[PPAPIKey getDeviceKey]` / `getKeyExpire` / `getKeyAmount`.

Bản dylib này còn nhúng nguyên một bản SCLAlertView (≈230 tên class/selector
`SCL*`), nên trong `__objc_methtype` có chuỗi `@"UIMenu"` và `@"PPTFInner"`.
Đó là **type encoding của UITextField trong thư viện alert**, không phải menu
trong game.

### C — `Utilityii6` (1.3 MB) — telemetry của tác giả mod

Một class duy nhất: `_CANMtJHaXlauLMaHUX` (UIViewController, hai thuộc tính
`bTitle`, `bMsg`). Phần còn lại là kênh báo về:

| Chuỗi | Ý nghĩa |
|---|---|
| `/live/events` | endpoint WebSocket, có sẵn khung `GET … Upgrade: websocket` |
| `analytics.YVxAm`, `analytics.jOdzAJXK`, `analytics.BKOSeDCiZJr` | tên event bị làm rối |
| `com.apple.security.PnHucRHC`, `com.apple.av.JMjUzLAC`, `com.apple.UIKit.pbyEdtASoxUcfDjbkaAyn` | item keychain giả danh Apple |
| `ProductVersion`, `%d.%d.%d` | dấu vân tay phiên bản iOS |
| `/usr/bin/ssh` | dò jailbreak |
| `http://ocsp.apple.com/…`, `http://crl.apple.com/root.crl` | kiểm tra chứng chỉ |

Nó **không** phải cổng key. Nhưng `_CANMtJHaXlauLMaHUX` hiện `bTitle`/`bMsg` do
server gửi xuống — đủ để che màn hình game. PrimeCrack chặn `viewDidLoad` và
`viewWillAppear:` của class này.

## 4. Những điểm tài liệu cây file ghi sai

| Tài liệu ghi | Đo được |
|---|---|
| "aovnet — 70.1 MB, framework mạng của game" | 73 462 304 B; bản gốc 1 258 624 B → **đã bị thay**, đây chính là payload cheat |
| "menu mod vẽ bằng UIKit (`UIMenu`, `PPTFInner`)" | hai chuỗi đó là type encoding trong SCLAlertView nhúng; menu là **ImGui** trong aovnet |
| "nhãn menu không có trong `global-metadata.dat`, do `finn.dylib` quyết định" | đúng là không có trong metadata, nhưng nhãn nằm cứng trong `__cstring` của aovnet — 3 243 tham chiếu |
| "UnityFramework `dlopen("finn.dylib")`" | là `LC_LOAD_DYLIB` thêm vào load command của UnityFramework, không phải `dlopen` |
| "kgvn → UnityFramework → finn.dylib" | kgvn nạp **Utilityii6** trước; UnityFramework nạp finn, aovnet, Utilityii6, anort |
| `AoVCheat.zip` = "bản backup/gốc" | đúng, và nó là **bản sạch duy nhất** để đối chiếu: `kgvn` 88 272 B CRC `f0bdc28c`, `aovnet` 1.2 MB |

`game_resources.png` = 7z thật (`37 7A BC AF 27 1C 00 04`, 94 398 133 B) — tài liệu
ghi đúng chỗ này.

## 5. Hệ quả cho bản crack

Không cần vá `kgvn`, không cần sửa `Info.plist`, không cần đụng `global-metadata.dat`.
Chỉ cần một dylib nạp sớm, hook ba lớp ở mức ObjC. Đó là `src/PrimeCrack.m`.

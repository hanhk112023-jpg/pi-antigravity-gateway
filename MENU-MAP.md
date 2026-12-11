# Prime Antiban 5.0 — bản đồ đầy đủ

Nguồn: `Payload/kgvn.app/Frameworks/aovnet.framework/aovnet` (73 MB, arm64, không mã hoá).
Bản gốc trong `AoVCheat.zip` chỉ 1.2 MB — toàn bộ cheat nằm trong file aovnet bị thay thế.

## 73 MB đó là gì

| Phần | Kích thước | Nội dung |
|---|---|---|
| `__TEXT,__text` | 51.66 MB | mã máy: ImGui, llama.cpp/ggml, OmniVoice TTS, logic cheat |
| `__TEXT,__cstring` | 10.46 MB | **10.23 MB là 135 ảnh/âm thanh nhúng base64** (129 PNG icon, 4 WAV, 2 JPEG) |
| `__TEXT,__const` | 2.03 MB | bảng hằng, ma trận |
| `__DATA,__data` | 5.04 MB | trạng thái, cache |
| `__DATA,__ggml_metallib` | 1.80 MB | Metal shader của llama.cpp |

**Nội dung đọc được — tức "source" thật của menu — chỉ ~300 KB:**

| Loại | Số lượng | Dung lượng |
|---|---|---|
| Chuỗi tiếng Việt (nhãn menu) | 430 | ~12 KB |
| Chuỗi tiếng Anh (nhãn + định danh) | 5 189 | ~60 KB |
| Chuỗi tiếng Thái | 393 | ~14 KB |
| Chuỗi tiếng Trung | 419 | ~14 KB |
| Script Lua nhúng | 3 | 64.9 KB |
| Còn lại | | tên hàm, format string, thông báo lỗi |

Dump lại toàn bộ:

```sh
python3 tools/dump_strings.py Payload/kgvn.app/Frameworks/aovnet.framework/aovnet
```

Kết quả vào `dump/strings_vi.txt`, `dump/strings_en.txt`, `dump/lua/*.lua`.


## Cái gì thật sự bị mã hoá

File **không** bị mã hoá: `LC_ENCRYPTION_INFO_64` có `cryptid = 0`, không FairPlay.
Toàn bộ 73 MB là Mach-O đọc được. Cái bị che chỉ có ba thứ:

**1. Asset base64 trong `__cstring`** — 10.23 MB, gồm 129 PNG icon menu,
4 WAV, 2 JPEG. Không mã hoá, chỉ là base64. Giải ra:

```sh
python3 tools/dump_assets.py Payload/kgvn.app/Frameworks/aovnet.framework/aovnet
# 135 assets, 7.67 MB -> dump/assets/
```

**2. Một lớp XOR chuỗi** — mỗi chuỗi bị XOR tại chỗ bằng một hàm giải mã nhỏ:

```asm
ldr   q0, [x0]                      ; ciphertext trong buffer
ldr   q1, [x8, #key_off]            ; key nằm trong __TEXT,__const
eor   v0.16b, v0.16b, v1.16b
str   q0, [x0]
... rồi từng byte một: eor w8, w8, #imm ...
strb  wzr, [x0, #len]
```

Đã giải được hai chuỗi từ `0x335cb00`:

| Địa chỉ | Bản rõ |
|---|---|
| `0x335cb00` | `https://hn.yong38.com/mymusic` |
| `0x335cb10` | `bbf3ab0647ce29d2` |

Bố cục bản ghi: `[ct 16][ct 16][key 16][key 16][ct 8][key 8]` = 0x50 byte.
Còn lại hàng trăm chuỗi cùng dạng — đếm được **3 285** lệnh `strb wzr, [xN, #imm]`
kết thúc một hàm giải mã tại chỗ. Mỗi hàm phải được mô phỏng cùng với caller
dựng buffer, nên không có "một cái khoá" để quét cả file.

**3. Code bị làm phẳng luồng điều khiển (OLLVM)** — không phải mã hoá, không có
khoá. `__text` có 231 286 lệnh `eor wN, wM, #imm` — phần lớn là vị từ giả của
máy trạng thái, không phải giải mã. Muốn đọc logic phải devirtualize (khôi phục
đồ thị luồng), không phải decrypt. Đây là lý do bản crack đi đường hook ObjC
chứ không vá byte.

## Cấu trúc tab

| Tab (VI) | Tab (EN) | Dựng UI bởi |
|---|---|---|
| Trang Chủ | Main Tab | `-[ImGuiDrawView Menucuatoi]` |
| Vẽ ESP | ESP Draw | `ImGuiDrawView`, `MenuInteraction` |
| Sửa ESP | Setting ESP | `MenuInteraction` |
| Trung tâm tài khoản | Account Center | `maintool` |
| Nhạc | My Music | `MusicManager`, `MERVoiceCard`, `MERVoiceController` |
| Macro Tướng | Hero Macros | 17 class `MER*` |
| Auto | Auto Buy Sell | `MERFarmControl382` |
| Mod Skin | — | `ModSkinDSGM`, `ComboDataLoader` |
| Aim | — | nhúng trong `ImGuiDrawView` |
| Kiểm Tra Tố | Complaint Log | Lua `complaint_monitor` |
| Soi Team | — | Lua `match_scout` |

Thanh trên cùng: `LQMB HACK VIP` / `WELCOME BACK` / `balaboloCheats !`
Nút nổi: `MenuLoad` (kéo được, `handleLongPress:`, `hidemenuBtn`), icon đổi ảnh sau khi giữ.

## Trang Chủ

| Nhãn | Ghi chú |
|---|---|
| Ẩn Icon Trên MH | chạm 3 ngón 3 lần để hiện lại |
| Nền Kính Mờ / Glass Blur | làm mờ nền game phía sau menu |
| Ẩn Khi Quay / Chụp — Streamer Mode | ẩn menu khi quay/chụp màn hình |
| Camera Slider / Camera Xa | kéo dài khoảng cách camera |
| Ẩn Banner | ẩn quảng cáo sự kiện |
| Nổ Thắng / Insta-Win | phá trụ địch tức thì — **BOT MODE ONLY** |
| Nổ Thua / Insta-Lose | phá trụ mình — **BOT MODE ONLY** |
| Skip Tutorial / Reg Acc 0 Game | tạo acc 0 trận |
| Chặn Tải Tài Nguyên / Block Down | |
| Bán Đồ Balo | bán đồ 1 vàng/món |
| Kiểm Tra Tố / Complaint Log | mở bảng Lua |
| Tuỳ chọn Key / Key Options | `Copy Key`, `HẾT HẠN` |
| Nguy hiểm | **Không Hồi Chiêu** (No Cooldown), **Dame Vô Hạn** (Infinite Damage) — `CHỈ CHƠI VỚI BOT` |

## Vẽ ESP

Công tắc chính: `Kích Hoạt ESP` (Enable ESP), `Ẩn Chụp` (Hide Rec), `Cho phép vẽ lên màn hình`

Lớp vẽ người chơi: `Tên` (Name), `Kẻ` (Enemy), `Hộp` (Box), `Cảnh báo` (Alert),
`Bản đồ` (Map), `Bổ trợ` (Cooldown V1), `Hồi chiêu` (Show CD), `Biến về` (Recall),
`Số HP` (HP), `Khoảng cách` (Distance)

Quái / lính: `Vẽ Quái` (Draw Mons), `Máu` (HP), `Lọc Quái` (Sort Mons),
`Ẩn Địch` (Ignore Enem), `Ẩn Quái` (Ignore Mons), `Khi có tầm nhìn`

Kiểu tên: `Tên Mặc Định` / `Tên Gốc` / `Tên Hồi Chiêu Style 1` / `Style 2` /
`Tên Theo Tướng` / `Tên Tùy Chọn` — cú pháp `Tốc biến | c1 | c2 | c3`,
`Bổ Trợ | S1 | S2 | S3`; tuỳ chọn `Chỉ Đổi Tên Bản Thân`, `Hiển thị tên gốc bản thân`

Ba chế độ (khoá `##GameMode`):

| Chế độ | Nhãn | Ghi chú |
|---|---|---|
| `ESP MODE` | Đang dùng ESP MODE | ổn định, không cần dev mode |
| `MAP MODE - BETA` | Đã khóa — chỉ dùng ESP MODE | dùng tầm nhìn minimap |
| `MAP MODE ANTI REPORT` | Chống tố bằng tầm nhìn minimap | vision-based anti-report |

Đo tầm: `Đo Tầm Chiêu Thực` (Skill Range Measure), `Đo Tốc Biến` (Flicker Measure)
— cộng tầm tốc biến khi đã hồi. Bảng `##bug-skill-guide-popup-overlay` liệt kê
từng tướng và bộ chiêu vẽ được (`Chiêu 1, Chiêu 2, Nội tại` …), kèm hằng số bù
`+2.0m`, `+1.3m`, `+0.88m`, `+0.618m`, `+0.4m` …

Bố cục: `TOẠ ĐỘ` / `DỌC` (`##CustomX`, `##CustomY`, `##ScaleBT`)

## Aim

- `Aim Ver.1 Hook` — chính xác tuyệt đối, rủi ro phát hiện cao
- `Aim Ver.2 - Đè Memory` — khó phát hiện hơn, tỉ lệ trúng thấp hơn (khuyến nghị)
- Chọn mục tiêu (`##TargetAim`): `Máu Thấp Nhất`, `% Máu Thấp Nhất`, `Gần Nhất`, `Tự chọn mục tiêu`
- `Lia chiêu để chọn mục tiêu`: `Không` / `Luôn Bật` / `Khi Dùng Chiêu`
- Chỉ thị: `Luôn hiển thị chỉ thị` / `Chỉ hiển thị khi dùng chiêu` / `Tắt hiển thị chỉ thị`
- Danh sách tướng hỗ trợ (`##EnemyAim`):
  `Elsu (NGUY HIỂM) | Charlotte | Tel'Annas | Lumburr | Gildur | Ilumia | Alice | Slimz | Veres | Enzo | Airi`

## Macro Tướng — 17 module

Mỗi module là một class riêng, đều có `placeInHost:width:`, `drag:`, `tap:`,
`paint`, `update:enabled:selected:riding:actor:` — tức nút nổi riêng trên HUD.

| Tướng | Class | Tính năng |
|---|---|---|
| Florentino | `MERFlorentino*` (Ray361, TargetPicker276, Flower185, History253) | `Tự động múa` — nhặt hoa + combo + C2 + farm; `Đường Lăn Zip`; `Căn vành nội tại/C2 vào địch`; `Tự lái (né tường)` |
| Bijan | `MERBijan*` (TargetPicker160, Line223, DragRing322) | `Tự động nạp đạn` — chọn màu đạn cho combo |
| Edras | `MEREdras*` (Picker406, Touch400, Auto400) | `Combo Thần: C1/C2/C3`, `C3 khi có thương + ĐT vào địch` |
| Zata | — | `Tự động combo bay`, `Zata Combo 3/5` |
| Thorne | — | `Thorne Bullet Combo` |
| Kriknak | — | `Kriknak Combo` (`Krik C1`, `Krik C2`) |
| Hayate | — | `Hayate Auto Macro`, `Use Item While Ulting`, `EP Warning` |
| Tulen / Yue / Eland'orr | — | `Auto Ult`, `Tự dùng chiêu`, `Dự đoán chiêu 2` |
| Veera | — | `Combo 2-3-1-1 dồn dame` |
| Veres | — | `Căn vành C2 vào địch` |
| Sephera | — | `Căn vành nội tại vào địch` |
| Tamyn | — | `C3 khi có thương` |
| Chung | `MERFarmControl382` | `Auto Bổ Trợ Khi Ulti` — Ngất Ngư/Thanh Tẩy + Thương Khung/Thuẫn, `Cảnh Báo Nội Năng` |
| Khung | `MERMenuSettings85`, `MERFloV2Toggle`, `MERFloV2Debug`, `MERFloShortJoystick`, `MERFloJoystickTrialController` | công tắc + joystick ảo + debug overlay |
| Nhóm 8 tướng | `MER.EightHeroes438.Settings` | trang cài đặt gộp |

Debug xuất ra file: `autoedras_debug.json`, `autoflo_v2_debug.json`
Trạng thái nội bộ: `MER.Florentino.ComboMode246`, `.AimC1264`, `.Teamfight266`,
`.Continuation271`, `.FarmFocus380`, `.Recommended438` …

## Auto Bán Đồ

**V1** — `Auto Sell`, `Chỉ bán khi đủ 6 món` (Check 6 Slot), `Đổi Đồ Active`
(Swap Active Item), `Nút Bán`, `Nút nổi`, `Đổi GKC` (Gilded Greaves)

**Trigger V2** — bán khi không đủ tiền mua món kế; bộ lọc màu:
`Xanh: Không Bán` / `Vàng: Chưa Active Bộ Lọc` / `Đỏ: Bán`

**Trigger HP** — bán khi máu dưới ngưỡng (`##AutoBanDoHP_HP`), chọn món giữ lại

Danh sách mua lại theo thứ tự ưu tiên: Giáp Hồi Sinh, Cầu Băng Sương,
Liềm Đoạt Mệnh, Thương Khung Kiếm, Thuẫn Nham Thạch, Hercules Thịnh Nộ,
Cung Tà Ma, Xạ Nhật Cung, Thệ Ước Carano, Phù Chú Trường Sinh, Giày Kiên Cường

**Bổ trợ / rừng**: `Auto Trừng Trị` (Chuẩn 99%), `Nút Bùa` (Buff Button),
`Nút Rồng / Tà` (Dragon/Slayer), `Bùa Xanh / Đỏ`

**Mua tướng**: `Tự Động Mua/Roll` — mua tướng đã chọn & roll shop theo bậc
`[ Tướng 1 Vàng ]` … `[ Tướng 6 Vàng ]`

## Mod Skin — `ModSkinDSGM`

- `Mở khoá phụ kiện skin` (Unlock Skin Accessories)
- `MOD NÚT` (`##NUT`), `MOD HẠ` (`##HA` / KILL NOTI), `MOD LÍNH` (`##MINIONS`)
- `MOD QUA FILE | LINK` — `Mod Skin.zip`, tải qua Google Drive (`file/d/`, `uc?export=download&id=`),
  giải nén bằng `SSZipArchive` vào `/Resources` và `/Extra` (backup: `/Resources.backup`, `/Extra.backup`)
- `Thử Full Hiệu Ứng Skin (Chỉ Đấu Luyện)`
- `Ẩn Skin Mod LSĐ - Văng Sảnh (Ổn Định Hơn)` / `Ẩn Skin Mod LSĐ - Không Văng Sảnh`
- `Fix Hiện Skin Trong LSĐ` — `Không lộ skin mod trong lịch sử đấu`
- `XOÁ MOD | RESET DATA`, `XOÁ CACHE APP`, `FORCE UPDATE`
- `MOD LOBBY VIDEO` — `Mod Sảnh LQM`, `Extra/2022.V2/ISPDiff/LobbyMovie`
- `ComboDataLoader` — tải ảnh combo, cache `ComboImageCacheV2`, `com.balabolocheats.combodata.sync`

## Trung tâm tài khoản — `maintool`

`ACCOUNT CENTER` — "Quản Lý và Lưu Hơn 1000+ Tài Khoản"
`Save Account`, `Save List`, `Add Current Acc`, `Enter Acc Name`, `Ghi chú`,
`Switch Account`, `Confirm Delete All Accounts`, `Clear All`,
tìm kiếm `Case-insensitive` theo username, cột `STT / Ban Date / Ghi Chú / Sửa / Chuyển / Del`,
`LOG OUT CURRENT ACCOUNT`, `Copied Account`

## Nhạc — `MusicManager`

`My Music`, `##mplay`, `##mnext`, `##mprev`, `##mvol`, `##mseek`, `##mrep`,
`##mlistarea`, `##dragscroll_vel`, `##mreload`

## Hệ Lua nhúng — 3 script, 64.9 KB

Cheat nhúng thẳng mã Lua vào `__cstring` rồi nạp vào Lua VM của game qua cầu
`Assets.LuaAdapter` / `AovUISys.dll` (bộ ba `__YONG38_TEXT`, `__YONG38_DATA`,
`return '__ST_INJECT_OK__'`). Trạng thái cầu: `LỖI BRIDGE`, `CHỜ LUA VM`,
`HasEnv=false`, `CreateMonoString=null`, `DoString=null`.

Đã dump ra `dump/lua/`:

| File | Vai trò |
|---|---|
| `match_scout.lua` (42 KB) | **Soi Team** — đọc thành viên phòng, hỏi chi tiết + lịch sử đấu từng người, tính tỷ lệ thắng / chuỗi thua / MMR / rank; hủy ghép trận và thoát chọn tướng |
| `complaint_monitor.lua` (14 KB) | **Kiểm Tra Tố** — đọc lịch sử tố cáo, ai tố ai, lý do, kết quả xử lý |
| `complaint_monitor_1.lua` (9 KB) | driver vòng lặp của complaint monitor |

### Soi Team — chi tiết

Giao thức gọi thẳng vào game (số hiệu packet trong `CSProtocol`):

| Việc | Req / Rsp |
|---|---|
| Chi tiết tài khoản | `CSID_GET_ACNT_DETAIL_INFO_REQ` 2606 / `RSP` 2607 |
| Lịch sử đấu | `CSID_CMD_FIGHTHISTORYLIST_REQ` 1441 / `RSP` 1442 |
| Thoát chọn tướng | `CSID 1023` (`stQuitMultGameReq.bManualQuit=1`), `1086` |
| Rời đội | `CSID_LEAVE_TEAM` 2027 |

Dữ liệu khai thác: `m_uuid`, `m_uuidStr`, `GetRankGrade`, `GetRankScore`,
`mFightStatData.stCurSeasonFightStatData.astModeFightRecordList` (thắng/thua mùa
hiện tại, `iModeType == 1 || 4` = Đấu Hạng), `RankTotalGameCnt`, `RankWinGameCnt`,
`Pvp5V5TotalGameCnt`, `RankInfo.MMR`, `ContinuousLose`, `PlayerFightData`

Giao diện trả về dòng `P|uid|worldId|camp|name|mmr|grade|rankClass|wr|loseStreak|…`
và `STATE|confirm|heroSel|confirmCount|selfUid|myCamp|sent|recv|err`
→ hiển thị thành hai cột `ĐỊCH` / `ĐỒNG ĐỘI` với `Elo`, `% Thắng`, `Thua liền`,
`Elo TB`, nút `× Hủy ghép trận` và `× Thoát chọn tướng`.

### Kiểm Tra Tố — chi tiết

`ComplaintMonitorRuntime` bọc `complaintSystem.SendComplantRecord`, đọc
`ComplaintHistory` rồi chuyển thành dòng `R|…` / `B|…`; ánh xạ mã lý do sang tên,
gộp theo người tố cáo, có baseline và cooldown 40 tick giữa các lần hỏi.

## Hệ Voice — OmniVoice (TTS/voice changer on-device)

Nhúng nguyên một pipeline TTS chạy trên máy: llama.cpp + Qwen3 LLM + HuBERT +
DAC + RVQ codec, tăng tốc bằng Metal (`__ggml_metallib`).

- UI: `MER.Voice.Monitor766`, `MER.Voice.ShowButton766`, `MER.Voice.Fast766`,
  `MER.Voice.Position767`, icon `mic.fill`
- Profile giọng: `cam`, `thao`, `solmee` (`profiles/<tên>/reference.rvq`, `reference.txt`),
  `cam-reference.rvq`, `voices.json`, model trong `Voice-Models`
- Tham số giọng: tuổi (`young adult`, `middle-aged`), cao độ (`very low pitch` … `very high pitch`),
  giọng vùng (`american`, `british`, `australian`, `chinese`, `canadian`, `indian`,
  `korean`, `portuguese`, `russian`, `japanese` accent), tiếng Việt `giao tranh`
- Hậu tố biểu cảm: `[laughter]`, `[sigh]`, `[question-en]`, `[surprise-ah]`, `[dissatisfaction-hnn]` …
- Bundle id: `com.mer.voice.inference`

## Bảng offset — Antiban & ModSkin

Cheat vá thẳng hàm IL2CPP theo bảng offset, có trang debug riêng
(`OffsetCoBan Debug`, in `| ASLR: 0x%llX`, cột `Index / Label / VA (abs) / RVA`).

`##antiban_tbl` — `Antiban[9] - Antiban[20]`, ví dụ
`[20] DualChannelHelper::CheckDeviceInBlackList`

`##modskin_tbl` — `ModSkin[30]`, các mục có tên:

| # | Hàm |
|---|---|
| 1 | `IsCanUseSkin` |
| 2 | `GetHeroWearSkinId` |
| 4 | `OnClickSelectHeroSkin` |
| 15 | `GetSkin` |
| 16 | `GetHeroSkin` |
| 28 | `ConvertServerHeroInfo` |
| 29 | `GetActorSkinID` |

Ngoài ra có `ModSkin[14]`, `VipMonState`, `MapHack2State`, `ESPModev2State`,
`FixShowSkinV2State`, `FakeIOS26StateKey`, `hidemenuBtnState`

## Phát hiện môi trường

Danh sách `hasPrefix:` tại `0x3139a6c` (hàm lọc chuỗi) kiểm tra tên image/tiến trình,
gồm cả tên cheat khác: `MenuLoad`, `MenuInteraction`, `libAPIKey`, `ImGuiDrawView`.
Kèm bộ dò jailbreak: `blackra1n`, `blacksn0w`, `redsn0w`, `limera1n`, `greenpois0n`, `Icy.app`.
Đọc thêm: `embedded.mobileprovision`, `hw.machine`, `kern.uuid`,
`kern.bootsessionuuid`, `security.mac`, `application-identifier`, `StoreKit/receipt`,
`vm_region_64`, `get-task-allow`, `com.apple.private.skip-library-validation`

## Cổng bản quyền

### Lớp 1 — aovnet

```
GET  <base>/catalog.php?key=<KEY>
200  -> kích hoạt        401 -> "Sai Key server"
```
Base URL được dựng trong hàm `0x31094dc` từ 30 byte mã hoá tại `0x335cb00`
(nên không có host dạng plaintext cho endpoint này; chỉ `data.zerion.icu` là lộ ra
qua link tải mod).

- `-[ASStatusView showLoginFormWithTitle:description:placeholder:submitTitle:contactTitle:countdownFrom:]` @ `0x1d1782c`
- `-[ASStatusView showExpiredWithTitle:message:changeKeyTitle:copyUDIDTitle:copyKeyTitle:countdownFrom:]` @ `0x1d33474`
- `-[ASStatusView showLoginLoading]` @ `0x1d3180c`, `showLoginError:` @ `0x1d2ca94`
- `-[APIClientOverlayWindow makeKeyAndVisible]` @ `0x2043848`
- Cờ "đã kích hoạt": **VA `0x449b71a`** (BSS của `__DATA`), ghi `1` tại `0x310cbb8`
  ngay trước khi chuỗi trạng thái đổi thành `ĐÃ KÍCH HOẠT`
- Trạng thái khác: `CHỜ KÍCH HOẠT`, `Đang chờ game đăng nhập xong...`, `URL catalog sai`
- UDID lưu keychain khoá `VKKeychainUDID`
- WebSocket realtime: `ASRealtimeSocket`, `ASDebugSessionManager` (pair code + clipboard), `ASSecureChannel` + `RSA`

### Lớp 2 — `Data/Raw/finn.dylib` (`libfluorite`, PPAPIKey)

- `+[PPEnterKeyView showInView:title:message:okText:contactText:contactUrl:placeholder:timeout:onSubmit:]`
- `+[PPUDIDAlertView showInView:title:message:getText:timeout:onGet:]`
- `-[PPAPIKey getDeviceKey]`, `getKeyExpire`, `getKeyAmount`, `getDeviceID`, `exitKey`, `copyKey`
- Lớp phủ chặn chạm: `PPGuardView`, `PPHideScreenShowView`, `PPPassWindow`

## Bản đồ code

| Địa chỉ | Nội dung |
|---|---|
| `0x3063abc` | dựng menu nổi, gọi `+[MenuLoad bind]` |
| `0x3064ca8` | dựng khung menu (scroll view, màu, nút) |
| `0x304158c`, `0x3041da0` | tham chiếu class `MenuLoad` |
| `0x3083474`, `0x308528c` | tham chiếu class `ImGuiDrawView` |
| `0x2f68ff8` | `-[ImGuiDrawView drawInMTKView:]` |
| `0x2f6e990` | `-[ImGuiDrawView Menucuatoi]` |
| `0x3139a6c` | bộ lọc `hasPrefix:` phát hiện môi trường |
| `0x31094dc` | dựng base URL license (giải mã 30 byte) |
| `0x310794c` | block xử lý response `catalog.php` (200 / 401) |
| `0x310cbb8` | ghi cờ kích hoạt + đổi nhãn `ĐÃ KÍCH HOẠT` |
| `0x449b71a` | cờ kích hoạt (BSS) |

Hàm lớn bị làm phẳng luồng điều khiển (OLLVM): `0x1281da8`, `0x1261550`,
`0x1303ad4`, `0x133cecc` — nhánh quyết định không đọc được tĩnh, phải hook ở tầng ObjC.

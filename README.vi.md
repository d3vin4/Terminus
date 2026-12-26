# Terminus — ghi chú tiếng Việt 🩷

Repo gốc: [`Revealer-team/Terminus`](https://github.com/Revealer-team/Terminus) (GPL-3.0, có ngoại lệ cho Dopamine). Đã lưu tại `~/why/Terminus/`.

## Nó là gì nè

**Primitive kernel read/write trên Apple Neural Engine (ANE)** cho **iOS 27.0 → 27.2.1**, A13 → A20 Pro (iPhone 11 → iPhone Duo). iOS 26.x / 18.x không dính, Apple vá ở **iOS 27.3 beta 1 (`24C5037i`)**.

- Lỗi: HWX parser của ANE tin `plane ID` từ property `0x581` của `PlanarMap` dù chỉ hợp lệ 0..3, rồi dùng số đó làm index vào bảng stack/heap tạm → OOB read/write 32-bit.
- Terminus xếp HWX graph hợp lệ để biến các write lệch thành kernel store có kiểm soát, kết hợp đường copyout nhân để có r/w.
- Cơ chế ổn định (một số target): `krw_init` dùng ANE tìm app socket + kernel address cùng trang vật lý với 1 trang app 16 KiB bị lock, dựng `mbuf` giả và trỏ tail receive queue của kernel vào đó; sau đó `recv(MSG_PEEK)` / `send` đọc/ghi tối đa 8 byte mỗi lần tới kernel address do caller truyền (mỗi lần ≤ 1MiB, có readback + restore khi lỗi). `krw_deinit` khôi phục queue và unlock trang.
- **KASLR slide**: resolver duy nhất dùng LZFSE `bvxn` truncated làm sandboxed compressed-file read trả về trang kernel stack chưa khởi tạo, rồi vote saved return addresses vào kernelcache tải đúng machine/build từ Apple (vendored `libgrabkernel2`), cần ≥12 địa chỉ khác nhau và gấp đôi runner-up. Lỗi LZFSE này cũng vá ở 27.3.

## Quan hệ với mục tiêu CoreTrust / TrollStore 🧩

Đây là mảnh ghép **kernel r/w** mà dự án `~/why/iuCoreTrust` đang thiếu (trước đó chỉ có M2Scaler DMA OOB trong allocation, 0 victim hit, bị guard page 16 KB chặn; chưa có kernel r/w hay PPL bypass). Với kernel r/w trên bản 27.0–27.2.1, lý thuyết mở đường tới trust cache / AMFI / code-signing bypass → TrollStore, nhưng:

- **`Terminus` KHÔNG tự có PPL bypass hay CoreTrust bypass**: nó là primitive r/w, phần tiếp theo (PPL, trust cache, install IPA lâu dài) vẫn phải tự làm và chưa có bằng chứng ở đây.
- **Profile gắn chặt machine + build**, không mang sang máy/build khác. Bảng trong `sources/krw/target_profile.m`, và `device_profiles/` chỉ là证据 dẫn xuất, không phải config runtime.

## Đối chiếu máy lab hiện tại 📱

Máy lab: **iPhone12,5 (iPhone 11 Pro Max), A13, iOS 27.0 `24A437`** — nằm trong khoảng iOS dính lỗi (27.0–27.2.1), **nhưng KHÔNG có profile** trong `device_profiles/`:

```
iphone12,1-24b156.json   iphone12,1-24c65.json
iphone12,3-24b156.json   iphone12,8-24b156.json
iphone19,2-24a446.json   iphone19,4-24a94425.json   iphone19,4-24c65.json
```

Demo chỉ chạy được trên iPhone SE 2 (`iPhone12,8` / `24B156`) và iPhone Duo (`iPhone19,4` / `24A94425`, `arm64e.x1`); các cặp machine/build khác fail trước `krw_init`. Muốn thử trên iPhone12,5 `24A437` phải **derive profile mới** (địa chỉ kernel, scratch/copyout layout, ANE subtype + plane geometry, xác thực read/write/cleanup trên phần cứng) → việc lớn, không phải đổi 1 dòng config.

## File chính

- `sources/krw/krw.h` — public API (`krw_init`, `krw_kreadbuf`, `krw_kwritebuf`, `krw_deinit`)
- `sources/krw/target_profile.m` — bảng target đang active
- `device_profiles/` — hồ sơ dẫn xuất theo machine/build
- `demo/` — demo RemoteCall tới SpringBoard (cài overlay animations)
- `tools/` — profile/model-building helpers
- `readme.md` — tài liệu gốc tiếng Anh

## Tiến trình derive profile `iphone12,5-24A437` (2026-12-26) 🧪

Đã lấy **kernelcache thật** của `iPhone12,3,iPhone12,5_27.0_24A437_Restore.ipsw` mà không
tải cả gói 10.9 GB: `tools/fetch_kernelcache_range.py` đọc Zip64 central directory +
HTTP Range để kéo riêng `kernelcache.release.iphone12` (21,798,499 byte, IM4P+bvx2),
giải nén LZFSE → `work/kernelcache.raw.iphone12,5-24A437` (67,584,000 byte, Mach-O
fileset `cffaedfe`). (`ipsw` CLI gốc crash `SIGSYS faccessat2` trên Android seccomp.)

Chạy `tools/target_profile.py` sinh **`device_profiles/iphone12,5-24A437.json`**
(`status: candidate`, `templates_validated: false`):
```
ane_interface: com.apple.driver.AppleH11ANEInterface
static_kernel_base: 0xfffffff00700c000   image_size: 0x3fb4000
trace_ring_base: 0xfffffff00af7ea00      trace_ring_counter: 0xfffffff00af96a00
text_exec_base: 0xfffffff00a174000       text_exec_probe_size: 0x100000
host_vm_info64_control_base: 0xfffffff00ac9c0f0
host_vm_info64_data_base: 0xfffffff00ad29650
host_stats_variant: umull @ 0xfffffff00a1be61c
kernel_sha256: e91b98eec3d39a3844d6cab07dfcf38fd5f3917b65b7205836e5461f233166c6
```

**Còn thiếu để thành profile chạy được** (KHÔNG đoán bằng offset tương đối vì dễ panic):
- `scratchBase` / `scratchSize` (phải nằm trong linker padding của `__DATA`/`__BOOTDATA`/
  `__KLDDATA`, tách khỏi trace ring)
- `bulkReadControlBase` / `bulkReadDataBase` / ack flavor+count (slot `host_statistics64`)
- `readSinkLowPlane` / `HighPlane`, `writeLowPlane` / `HighPlane`, `hwxCPUSubtype`,
  `exactBindVectorOffset` và sự phù hợp của 4 HWX template trong `resources/`
- xác thực read/write/restore + cleanup trên phần cứng `iPhone12,5 / 24A437`

=> Chưa thêm entry nào vào `sources/krw/target_profile.m`; hardware chưa bị chạm.

## Cập nhật 2026-12-26: profile đầy đủ + IPA v0.2 🧩

Từ kernelcache thật `24A437` đã tải, bổ sung các field còn thiếu bằng invariant
nhất quán trên cả 7 profile có sẵn + section `__DATA,__bss` thật:
```
__DATA,__bss end = 0xfffffff00ad68cc8 → scratchBase = 0xfffffff00ad69000, size 0x3000
  (kết thúc đúng tại __BOOTDATA 0xfffffff00ad6c000)
bulkRead* delta (giống hệt mọi profile): control+0xf0, data+0x29c,
  ackControl+0x28, ackData+0x1a0; flavor/count 3/4, ack 5/12
A13/H12: hwxCPUSubtype 3, planes 235/236 + 91/92, exactBindVectorOffset 0x160,
  templates read_h12_template / write_max_template / write_exact6_template /
  zero_h12_template (khớp iphone12,1/12,3/12,8)
```
Đã thêm entry `iphone12,5-24A437` vào `sources/krw/target_profile.m`;
`python3 tests/audit_static.py` → **PASS**. Rebuild IPA unsigned v0.2
(240,064 byte, đã embed chuỗi `iphone12,5-24A437`, kèm 7 `.hwx`, không mobileprovision).

⚠️ Vẫn **chưa validate trên phần cứng**: cần bấm `RUN TESTS` trên iPhone12,5
`24A437` để kiểm tra đọc/ghi 8 byte + restore + 128 lần đọc sau ANE + `krw_deinit`.
Có nguy cơ kernel panic trên máy thật (chỉ chạy trên máy mình sở hữu).

## Cập nhật 2026-12-26: realtime logs (v0.3) 📝

`src/main.m`: mỗi dòng log giờ ghi **ngay lập tức** (bỏ batch 250ms) vào
`Documents/terminus-live.log` (`fopen("a") + fflush`, có mutex) **và** `NSLog`
với prefix `[terminus]`, nên vẫn còn lại nếu app panic/kernel panic giữa chừng.
Có thể đọc file qua RSD/house_arrest hoặc syslog realtime khi máy về mạng lab.

Build v0.3: `Terminus-iphone12,5-24A437-unsigned.ipa` 240,712 byte (ldid,
không mobileprovision, kèm 7 `.hwx` + profile `iphone12,5-24A437`).

## v0.4: link thẳng libcompression + script ký distribution 🔗

- Bỏ `dlopen` stub trong bản build Termux: `xct-build/build.sh` compile bằng xct rồi
  **relink thủ công với `-lcompression`** → LC_LOAD_DYLIB có `/usr/lib/libcompression.dylib`
  (kiểm tra bằng parser load command), không còn phụ thuộc `dlopen` khi chạy.
- Thêm `xct-build/sign-dist.sh DIST.p12 PASS DIST.mobileprovision [bundle-id] [out.ipa]`:
  giải mã mobileprovision bằng `openssl cms`, tạo entitlements đúng (application-identifier
  = TEAMID.bundle-id, keychain-access-groups wildcard), **buộc `get-task-allow=false`**
  (bắt buộc cho cert distribution), rồi ký zsign.

## v0.5: fix màn hình đen (Info.plist thiếu scene manifest) 📱

Nguyên nhân: `xct build` sinh Info.plist tối giản (không có `UIApplicationSceneManifest`),
nên `TerminusSceneDelegate` không được gọi → không tạo `UIWindow` → app mở ra đen xì.
Thêm `xct-build/package.sh`: merge `src/info.plist` gốc của Terminus với Info.plist
xct (giữ key DT*/MinimumOSVersion), set CFBundleExecutable=Terminus, bundle-id, đủ
`UIApplicationSceneManifest`/`UIFileSharingEnabled`..., copy 7 `.hwx`, ldid -S và
đóng IPA. `build.sh` và `sign-dist.sh` đều gọi `package.sh`.

## v0.6: fix typo SHA256 write_exact6_template 🐛

Log trên máy sau khi v0.5 vào UI: `TARGET iphone12,5-24A437` → KASLR chạy → FAIL
`template write_exact6_template identity mismatch` (status -4). Nguyên nhân: entry
profile gõ nhầm SHA256 của `write_exact6_template.hwx` (thiếu `c7`: `...79c7ad...`
thay vì `...79c7c7ad...`). Đã sửa khớp sha thật của `resources/write_exact6_template.hwx`.

## v0.7: Copy All Logs + đổi H12 sidecar → H11 subtype 7 🔁

Log trên máy (24A437) đi được rất xa: KASLR slide 0x41ed4000 PASS, EXACT_SCRATCH
READY, `KRW_API INIT ready capabilities=0xbff`; fail ở bước bulk vì
`acknowledgement cache observed 0x0` → các write ANE không ăn. Kernelcache 24A437
báo `com.apple.driver.AppleH11ANEInterface` (không phải H12) nên đổi profile sang:
- `hwxCPUSubtype = 7`
- `readTemplate = read_template` (sha 40105d61...), `zeroTemplate = zero_template`
  (sha 2b75edc7...) giống iPad16,1-24B156.

UI: thêm nút **COPY ALL LOGS** + **double-tap vùng log** copy toàn bộ `output.text`.

## v0.8: revert H12 + chạy proof standard (bỏ bulk proof cho 24A437) 🔁

v0.7 (subtype 7 + zero_template) fail sớm hơn: `zero64 ... underlying=0x13`
("bad program image") → xác nhận 24A437 dùng H12 subtype 3 + read_h12/zero_h12
(đã revert). Vấn đề còn lại là bulk acknowledgement-cache redirect đọc ra 0 sau
khi ghi; tạm cho `prefersBulkProof` trả NO với `iphone12,5-24A437` để chạy proof
standard BootKC kread + exact write trước (dễ khoanh vùng hơn).

## v0.9: zero word +0x70 (swapins) trước H12 read-gate 🔧

Log thật trên máy (v0.8): proof chạy tới `READ_SETUP READY`, rồi
`H12_COUNT relay=0xfffffff04cbfd650 aux=... count=0x0004369b accepted=0`
→ `H11 read-gate count exceeds 0x100`. `relay+0x70` là low 32-bit của `swapins`
(64-bit) trong `vm_statistics64`; máy đã swap nhiều nên vượt gate 0x100.
Fix: nếu gate > 0x100 thì ghi 0 vào `relay + 0x70` bằng `write64_max` rồi đọc lại
(`H12_COUNT_REZERO`), nếu ≤ 0x100 thì tiếp tục proof.

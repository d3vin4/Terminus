# Build Terminus IPA trên Termux/Android (xct)

Bản build này nhắm nghiên cứu **iPhone12,5 / iOS 27.0 24A437**.

Chỉnh sửa so với source gốc (chỉ trong `xct-build/src/`, không sửa upstream):
- `appledb.m`: chuyển `NSArray *hostsNeedingAuth = @[...]` ở file-scope thành hàm
  `static NSArray *HostsNeedingAuth(void)` (clang Termux từ chối initializer ObjC literal
  ở file scope dưới `-fobjc-arc -fmodules`).
- `krw.m`: bỏ 2 `_Static_assert` kích thước `vm_statistics64` vì SDK `iPhoneOS26.5.sdk`
  trên Termux khai báo 248 byte / 62 int, trong khi kernel iOS 27.0 dùng 0x1a0 / 0x68.
- `compression_stub.c`: resolve `compression_decode_buffer` / `compression_encode_buffer`
  bằng `dlopen("/usr/lib/libcompression.dylib")` vì `xct` không tự link `-lcompression`.

Đóng gói:
- `Terminus-iphone12,5-24A437-unsigned.ipa`: ldid pseudo-signed, **không chứa
  embedded.mobileprovision**, kèm đủ 7 file `resources/*.hwx`.
- Để cài trên máy lab phải tự ký lại bằng chứng chỉdevelopment của bạn.

⚠️ **Profile `iphone12,5-24A437` hiện chỉ là candidate** (mới 9 địa chỉ từ
`tools/target_profile.py`), chưa đủ `scratchBase`, `bulkRead*`, plane IDs, HWX
subtype/template validation → app sẽ **fail-closed trước `krw_init`**. IPA này
là artifact nghiên cứu, chưa khai thác được.

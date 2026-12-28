# BetterTelex

Tweak làm cho bộ gõ **Telex** của bàn phím tiếng Việt mặc định trên iOS dễ chịu hơn. Bạn vẫn dùng bàn phím của Apple như trước, BetterTelex chỉ sửa những chỗ nó gõ sai ý.

## Tính năng

| Tính năng | Ví dụ | Mặc định | iOS |
|---|---|---|---|
| [Sửa lại từ đã gõ không bị biến dạng](#sửa-lại-từ-đã-gõ) | `what` không còn thành `ưhat` | Luôn bật | 14+ |
| [Khôi phục từ tiếng Anh](#khôi-phục-từ-tiếng-anh) | `doé` → `does` | Bật | 15+ |
| [Telex đơn giản](#telex-đơn-giản) | gõ `w` ra `w`, không ra `ư` | Tắt | 16+ |
| [Xoá không đổi dấu](#xoá-không-đổi-dấu) | `does` xoá một lần còn `doe` | Tắt | 16+ |

Kèm theo là [từ điển cá nhân](#khôi-phục-từ-tiếng-anh), xuất/nhập cài đặt, ô gõ thử ngay trong Cài đặt và log chẩn đoán để báo lỗi.

Mọi tuỳ chỉnh nằm ở **Cài đặt → BetterTelex** và có hiệu lực ngay, không cần respring. Công tắc **Bật tweak** tắt toàn bộ, đưa bàn phím về như iOS gốc.

## Sửa lại từ đã gõ

Trên iOS gốc, từ đã gõ đúng có thể bị biến đổi khi bạn quay lại sửa nó.

Gõ `wwhat` ra `what`, bấm dấu cách, xoá dấu cách, rồi gõ thêm `s`:

| | Kết quả |
|---|---|
| iOS gốc | `ưhats` |
| BetterTelex | `whats` |

Điều này áp dụng cho mọi ký tự Telex đã được "thoát" (`ww`, `aaa`, `ddd`, `ss`…), ví dụ `isp` không còn bị đổi thành `íp`. Từ tiếng Việt vẫn sửa dấu bình thường: `viet` → dấu cách → xoá dấu cách → `j` → `việt`.

https://github.com/user-attachments/assets/c6722d9c-9932-422c-8436-a910e1de78c6

## Khôi phục từ tiếng Anh

Gõ tiếng Anh bằng bàn phím Telex hay bị thêm dấu ngoài ý muốn. Khi bạn bấm dấu cách, `,` hoặc `.`, nếu từ vừa gõ có dấu mà không phải âm tiết tiếng Việt thì BetterTelex trả về đúng các phím đã gõ.

| Gõ | iOS gốc | BetterTelex |
|---|---|---|
| `does` | `doé` | `does` |
| `answer` | `ắnẻ` | `answer` |
| `vieets` | `viết` | `viết` |

- Danh sách âm tiết lấy từ [hunspell-vi](https://github.com/1ec5/hunspell-vi), có cả dấu kiểu mới (`hoà`) lẫn kiểu cũ (`hóa`), cộng thêm những từ còn thiếu như `quí`, `ừm`, `nguệch`.
- Không khôi phục: từ một ký tự (`đ`), viết tắt không có nguyên âm (`đk`, `HĐ`, `ĐHQG`), từ có số hoặc ký hiệu, và từ đang sửa giữa chừng.
- **Từ điển cá nhân**: thêm những từ không bao giờ bị khôi phục (tên riêng, tiếng lóng…). Nhập nhiều từ cách nhau bằng dấu cách hoặc dấu phẩy, vuốt trái để xoá.

## Telex đơn giản

`w` đứng một mình giữ nguyên là `w`. Chỉ áp dụng cho bàn phím Telex.

| Gõ | Telex | Telex đơn giản |
|---|---|---|
| `what` | `ưhat` | `what` |
| `tw` | `tư` | `tw` |
| `ww` | `w` | `ww` |
| `uw`, `tuw`, `nguwowif`, `tranw` | `ư`, `tư`, `người`, `trăn` | như Telex |

`w` chỉ còn tác dụng khi từ đang gõ đã có `a`, `o` hoặc `u` (ă, ơ, ư). Muốn `ư` đứng riêng thì gõ `uw`.

## Xoá không đổi dấu

Bấm xoá một lần là mất hẳn một chữ, các chữ còn lại giữ nguyên.

| Đang hiện | Bấm xoá một lần (iOS gốc) | BetterTelex |
|---|---|---|
| `does` (gõ `doess`) | `doé` | `doe` |
| `w` (gõ `ww`) | `ư` | xoá hết |

## Cài đặt khác

- **Gõ thử**: ô nhập ở đầu trang cài đặt để thử ngay các tuỳ chỉnh.
- **Nhập / Xuất cài đặt**: sao lưu toàn bộ cài đặt, cả từ điển cá nhân, ra một file `.plist` để chuyển sang máy khác. File cài đặt gốc nằm ở `/var/mobile/Library/Preferences/com.qn.bettertelex.plist`.

## Báo lỗi

1. Bật **Cài đặt → BetterTelex → Troubleshooting → Debug log** (mặc định tắt).
2. Gõ lại trường hợp bị lỗi.
3. Bấm **Chia sẻ log** và gửi file log kèm mô tả lỗi.

Log **có chứa chữ bạn gõ**, nên hãy tắt khi không cần. Tắt Debug log là log tự bị xoá, vì vậy chia sẻ trước khi tắt. File log tối đa 512KB, nằm ở `/var/mobile/Library/Preferences/com.qn.bettertelex.log`; cũng xem được trong Console.app trên Mac (lọc `BetterTelex`).

## Build

<details>
<summary>Hướng dẫn build</summary>

Dùng bản Theos của roothide.

```sh
make package FINALPACKAGE=1 SCHEME=rootless   # rootless
make package FINALPACKAGE=1 SCHEME=roothide   # roothide
make package FINALPACKAGE=1                   # rootful
```

iOS 12–13 trên máy A12 trở lên không được hỗ trợ: arm64e build bằng Xcode 12+ chỉ chạy từ iOS 14 ([Theos – arm64e deployment](https://theos.dev/docs/arm64e-deployment)).

</details>

## Xem thêm

- [PerAppKeyboard](https://github.com/qnblackcat/PerAppKeyboard): chọn bàn phím mặc định cho từng app, ví dụ mở Zalo là bàn phím Tiếng Việt, mở Safari là Tiếng Anh.

## Ghi công

- [XKey](https://github.com/xmannv/xkey): tham khảo cơ chế khôi phục từ tiếng Anh khi gõ Telex.
- [hunspell-vi](https://github.com/1ec5/hunspell-vi) (danh sách gốc của Hồ Ngọc Đức): từ điển âm tiết, giấy phép GNU GPLv2.

## Giấy phép

© 2026 Qn (Đạt Nguyễn). Mã nguồn phát hành theo [GNU GPLv3](LICENSE).

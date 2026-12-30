# Noi

[English](README.md) · **Tiếng Việt**

Gõ chữ bằng giọng nói trên macOS. Giữ phím, nói, thả ra: chữ hiện ngay tại con trỏ, trong mọi app. Giọng nói được nhận dạng ngay trên máy, không gửi lên đám mây.

![Bốn hiệu ứng nghe: Cột sóng, Sóng Siri, Viền phát sáng và Quả cầu](docs/effects.png)

## Tính năng

- **Dùng được ở mọi nơi gõ được chữ.** Giữ <kbd>⌥</kbd> <kbd>Space</kbd> để nói, thả ra để chèn, bấm <kbd>Esc</kbd> để huỷ. Phím tắt đổi được.
- **Chữ hiện trực tiếp.** Lời nói hiện dần trong viên nang nổi khi bạn đang nói.
- **Nhận dạng ngay trên máy.** Có sẵn tiếng Việt. Hàng chục ngôn ngữ khác tải thêm khi cần, mỗi model 30–38 MB.
- **Dịch nếu muốn.** Nói một thứ tiếng, chèn ra thứ tiếng khác, bằng tính năng dịch trên máy của macOS.
- **Giao diện theo ý bạn.** Bốn hiệu ứng nghe, màu có sẵn hoặc tự chọn. Tôn trọng cài đặt Giảm chuyển động.
- **Ngôn ngữ giao diện:** Việt, Anh, Trung giản thể.

## Yêu cầu

- Máy Mac dùng Apple silicon
- macOS 26 trở lên
- Xcode 26 trở lên để build

## Cài đặt

Hiện chưa có bản dựng sẵn. Build từ thư mục dự án:

```sh
xcodebuild -project Noi.xcodeproj -scheme Noi -configuration Release \
  -derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
ditto build/Build/Products/Release/Noi.app /Applications/Noi.app
open /Applications/Noi.app
```

Cách này chỉ ký app cho máy của bạn. macOS có thể hỏi lại quyền sau mỗi lần build; muốn tránh, hãy ký bằng chứng chỉ và team của bạn.

## Quyền

| Quyền | Để làm gì |
| --- | --- |
| Micro | Nghe bạn nói khi đang giữ phím tắt |
| Trợ năng | Dán chữ vào app bạn đang dùng |

Nếu chưa có quyền Trợ năng, Noi sao chép chữ để bạn tự dán.

## Cách dùng

Noi nằm trên thanh menu. Mở **Cài đặt…** từ menu của Noi, hoặc mở lại app nếu biểu tượng bị ẩn.

- **Chung**: micro, ngôn ngữ nói, dịch, phím tắt, quyền, ngôn ngữ giao diện và mở cùng máy.
- **Khi đang nghe**: hiệu ứng và màu, có xem thử.

### Nên biết

- Noi chèn chữ bằng cách dán, rồi trả lại nội dung clipboard cũ.
- Noi không chèn vào ô mật khẩu.
- Bạn tự chọn ngôn ngữ nói; Noi không tự nhận ra.
- Lệnh dán dùng phím ở vị trí <kbd>V</kbd> của bàn phím US, nên có thể không chạy với bố cục như Dvorak.

## Quyền riêng tư

Âm thanh được xử lý trong bộ nhớ, ngay trên máy. Noi không lưu, không tải âm thanh lên, không thu thập số liệu và không cần tài khoản. Noi chỉ dùng mạng khi bạn chọn tải:

- model ngôn ngữ, từ [kho tinyasr](https://github.com/dkaraush/tinyasr) trên GitHub;
- gói dịch, do macOS tải từ Apple.

## Phát triển

Mở `Noi.xcodeproj` bằng Xcode. Không cần cài thêm gói nào: bộ nhận dạng là thư viện tĩnh trong `Vendor/`.

| File | Vai trò |
| --- | --- |
| `Noi/AppModel.swift` | Trạng thái app và luồng đọc chính tả |
| `Noi/Mic.swift` | Thu micro, 16 kHz mono |
| `Noi/Recognizer.swift` | Nhận dạng liên tục qua tinyasr |
| `Noi/Languages.swift` | Ngôn ngữ và tải model |
| `Noi/Translator.swift` | Dịch bằng macOS |
| `Noi/Inserter.swift` | Dán vào app đang dùng |
| `Noi/HUD.swift` | Viên nang nổi |
| `Noi/ListeningEffect.swift` | Hiệu ứng, màu và phần cài đặt của chúng |
| `Noi/Localizable.xcstrings` | Chữ giao diện; tiếng Việt là ngôn ngữ gốc |

Bản Debug có thể phát file 16 kHz mono thay cho micro. Thoát Noi đang chạy trước, rồi giữ phím tắt như bình thường:

```sh
xcodebuild -project Noi.xcodeproj -scheme Noi -configuration Debug \
  -derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
NOI_FEED=/path/to/speech.wav build/Build/Products/Debug/Noi.app/Contents/MacOS/Noi
```

## Đóng góp

Rất hoan nghênh issue và pull request. Khi báo lỗi, hãy ghi phiên bản macOS, đời máy, ngôn ngữ nói và app bạn đang nhập chữ. Khi gửi thay đổi, hãy giữ phạm vi gọn, mô tả cách đã thử, và thêm bản dịch tiếng Anh và tiếng Trung giản thể cho chữ mới.

## Ghi công

- [tinyasr](https://github.com/dkaraush/tinyasr): thư viện và model nhận dạng giọng nói (Apache-2.0)
- [Silero VAD](https://github.com/snakers4/silero-vad): phát hiện giọng nói (MIT)
- [siriwave](https://github.com/kopiro/siriwave): nền tảng của hiệu ứng Sóng Siri (MIT)
- [IntelligenceGlow](https://github.com/Livsy90/IntelligenceGlow): nền tảng của hiệu ứng Viền phát sáng (MIT)

Giấy phép đầy đủ nằm trong [ThirdPartyNotices.txt](Noi/ThirdPartyNotices.txt). Siri và Apple Intelligence là nhãn hiệu của Apple Inc.; Noi không liên kết với Apple.

## Giấy phép

[MIT](LICENSE). Các thành phần bên thứ ba giữ giấy phép riêng.

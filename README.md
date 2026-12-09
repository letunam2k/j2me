# AnPi J2ME

Ứng dụng iPhone nhập và chơi game Java ME. SwiftUI quản lý thư viện, UIKit nhận đa chạm và lõi C++ phoneME thông dịch bytecode của JAR. Thư viện trống lúc cài mới.

## Build trên Codemagic

Kết nối repository có codemagic.yaml ở gốc. Chọn workflow **AnPi iPhone Debug** trên tài khoản Individual. Workflow chạy trên Mac mini M2 và đưa AnPi-Debug-unsigned.ipa vào mục Artifacts sau khi build thành công. Kiểm tra hạn mức macOS M2 còn lại trong tài khoản trước khi chạy.

## Tạo bản cài từ Linux hoặc IDX

Giải nén và đặt nội dung thư mục AnPi ở **gốc** repository GitHub của bạn, gồm thư mục ẩn .github. Vào **Actions → AnPi iOS → Run workflow → Debug**. Khi job thành công, tải artifact AnPi-Debug-unsigned và giải nén lấy IPA. Workflow chạy trên macOS và không cần bí mật ký. Workflow có trong mã nguồn, chưa được chạy trong lần bàn giao này.

## Tạo bản cài bằng Xcode

Mở AnPi.xcodeproj với Xcode 16.4 trở lên. Chọn scheme AnPi. Target là iPhone, iOS 16.0 trở lên. Toàn bộ mã nguồn runtime nằm trong Vendor. Có thể chọn Team trong Signing & Capabilities để chạy trực tiếp lên iPhone. Để tạo IPA chưa ký, chạy trong thư mục dự án trên Mac có Xcode và iOS SDK.

    bash Tools/ipa.sh Debug

Tệp kết quả ở build/Debug/AnPi-Debug-unsigned.ipa. Dùng ESign ký bằng chứng chỉ và provisioning profile hợp lệ cho thiết bị và Bundle ID **com.anpi.j2me.dev**, rồi cài đặt. Debug có thể cài song song với V4. Lệnh tương ứng cho Release là bash Tools/ipa.sh Release. Release dùng **com.anpi.j2me**, trùng ID V4. App dùng thư mục Application Support/AnPiLibrary-v1. Chưa kiểm tra việc nâng cấp từ V4.

## Nhập JAR và chơi

1. Lưu JAR hoặc ZIP chứa JAR trong ứng dụng Tệp. Mở AnPi, chạm **Thêm game**, chọn tệp. Nếu ZIP chứa nhiều JAR, chọn game cần nhập.
2. Nhấn **▶** cạnh game. Nếu có nhiều MIDlet, chọn **… → Cài đặt game → MIDlet khởi chạy**. Có hai độ phân giải 240 × 320 và 240 × 400.
3. Bàn mặc định gửi hướng, phím chéo, FIRE, hai softkey, * và #. Với game nhận số, bật **Cài đặt game → Dùng phím số 1–9**. Lưới giữa gửi mã số theo thứ tự trên xuống, trái sang phải.
4. Chọn **Thư viện** để đóng phiên. Nhấn giữ hoặc chọn **…** để đổi tên, yêu thích, cài đặt hoặc gỡ game. Chế độ giữ dữ liệu cho phép nhập lại cùng JAR và tiếp tục với RMS cũ.

**Thử nhanh trên iPhone.** Nhập Diagnostic/KeyProbe.jar, nhấn ▶, giữ và nhả OK. Kiểm tra màn hình hiện Key -5, chuyển PRESS → RELEASE và RMS tăng một. Mở lại game để kiểm tra RMS, thử đổi skin và chuyển sang nền khi giữ phím. KeyProbe nằm ngoài target iOS.

## Tái lập kiểm thử Linux

Cần Python 3, G++ 14 hỗ trợ C++23, Swift 6.2.1, zlib và OpenSSL cùng header phát triển. Để build lại JAR chẩn đoán có thể dùng JDK hỗ trợ target Java 8. Có sẵn JAR trong Diagnostic.

    python3 Diagnostic/build.py
    bash Tools/check.sh
    bash Tools/check-tetris.sh

Lệnh check.sh build lõi, liên kết với phần Swift dùng trong app và tạo ảnh framebuffer ở .host-build/run-*. Lệnh sau tải JAR Tetris đã khóa commit và kiểm SHA-256. Mã nguồn Tetris và game không nằm trong target iOS. Có thể tái sinh dự án Xcode bằng python3 Tools/project.py.

Xem **PHAN-TICH.md** và thư mục **Evidence** để đọc phân tích IPA, nguồn và giấy phép runtime, danh sách hạng mục đã kiểm tra và kết quả chờ thiết bị.

# Phân tích V4 và kết quả bản mới

## Hoạt động của IPA gốc

Đã kiểm tra tĩnh 95 mục trong AnPi_J2ME_Pixel_v4_ESign.ipa. Info.plist ghi AnPi J2ME 1.1.0 (build 9), com.anpi.j2me, arm64, iOS tối thiểu 18.0, hỗ trợ JAR/ZIP. SHA-256 của IPA là 40784271066f95e20076c236657954fd7a55ffee19fe5d7d33bbfe80d406dac3.

Home trong AnPi.html gọi window.webkit.messageHandlers.anpi. Nút thêm gửi 0, nút Chơi gửi số hàng. Phía native cung cấp ID, tên và phiên bản cho window.sync. JavaScript lưu yêu thích và lịch sử trong localStorage. Cài đặt có nút mở trình quản lý gốc. Trong gói có J2me.Host.dll, J2me.Vm.dll, J2me.Midp.dll, J2me.iOS.dll và dữ liệu AOT arm64. Tên thành phần cho thấy cách chia host, VM và MIDP. Chưa chạy V4 trên iPhone.

## Thiết kế mới

Home SwiftUI là màn gốc. Khi bấm Chơi, app mở JAR trong kho cục bộ, chọn lớp từ khai báo MIDlet, cấu hình runtime và mã phím, cài suite, khởi động hệ thống và gọi start_midlet. Core xử lý key event và vẽ framebuffer RGBA. App đọc frame, giữ tỉ lệ và hiển thị bằng SwiftUI. Phần native LCDUI cơ bản nhận văn bản, danh sách chọn, trường nhập và lệnh từ runtime. Các lỗi cài JAR, khởi động runtime và khởi động MIDlet được báo theo giai đoạn.

Đường nhập giới hạn kích thước, số mục và đường dẫn. Phần mềm đọc từng mục ZIP vào tệp do app đặt tên, dùng thư mục staging và đổi tên nguyên tử khi công bố game. Game được nhận diện theo SHA-256. Các phiên bản khác nội dung có kho lưu riêng. Bàn phím có 13 vùng dùng chung hình học cho năm skin. Bộ điều khiển theo dõi mã còn được ít nhất một ngón giữ, nhả phím và flush RMS khi chuyển nền. Bản bàn giao mở một phiên mỗi lần.

## Tài nguyên và giấy phép

Đã lấy đúng hero.png, board0.png đến board4.png, AnPi-2s.mp4 và AnPiIcon60@3x.png từ IPA do người dùng cung cấp. Hero 1179 × 771, năm bàn phím 945 × 502 đã cắt sẵn, intro 664 × 1440 dài 2 giây với 120 khung ở 60 fps. Biểu tượng AnPi được phóng theo pixel để làm app icon 1024. Không đóng gói HTML, game, thư viện thực thi hoặc cơ chế kích hoạt từ IPA V4.

Chọn lõi C++ của phd051199/phoneME-iOS, commit 90c9e12bcfeaff64ea91b7231ffafca2eb5b5fa7, C ABI 1.3.0, GPL-3.0 theo upstream. Core có đường thông dịch và tích hợp arm64 Apple từ mã nguồn. App gọi phoneme_configure_jit(handle, 0) trước khi khởi động MIDlet. Target không dùng entitlement JIT hay thành phần TrollStore. Vendor kèm nguồn Core, phần bridge media/HTTPS/Metal cho Apple và LCDUIState đã chỉnh kiểu sự kiện. Hai chỉnh sửa nhỏ cho Linux gồm include cstring trong Graphics.cpp và clamp kiểu i64 trong IONatives.cpp. Phần mềm tích hợp được bàn giao cùng mã nguồn theo GPL-3.0. Quyền đối với hình ảnh AnPi thuộc chủ sở hữu tài nguyên. [Runtime và giấy phép](https://github.com/phd051199/phoneME-iOS/tree/90c9e12bcfeaff64ea91b7231ffafca2eb5b5fa7)

## Kiểm thử đã thực hiện trên Linux x86_64

| Hạng mục | Quan sát |
|---|---|
| Tetris 1.0 của Mark Lagodych | CLDC 1.0, MIDP 1.0, lớp Main, icon 4163 byte. Frame 240 × 320 có khối đỏ. Vùng trên phải gửi phím 3 ở chế độ bàn số, khối dịch từ x = 10 sang x = 20. Trọng lực chỉ thay đổi y. |
| Key Probe | MIDlet CLDC 1.1, MIDP 2.0 tự vẽ READY. OK hiện PRESS và Key -5; nhả hiện RELEASE. Màu nền tại điểm đo lần lượt (16,73,66), (33,77,165), (148,60,49). |
| RMS | Ban đầu 0, nhấn FIRE thành 1. Gỡ giữ save, tạo lại đối tượng thư viện, nhập lại vẫn đọc được 1. Gỡ cả dữ liệu và nhập lại đọc 0. |
| Import | Từ chối JAR trùng, JAR thiếu manifest, ZIP không có game, đường dẫn không an toàn. Chọn được một trong hai JAR tại đường dẫn Unicode. Đọc manifest có dòng nối qua ký tự UTF-8. Mỗi phiên bản có ID riêng. Đọc hai MIDlet từ cùng JAR. |
| Thư viện | Đổi tên, yêu thích, gần đây, độ phân giải được đọc lại đúng. Danh sách cập nhật sau khi xóa, mở lại và hủy nhập. |
| Phím | Test tâm, sát mép trong, ngoài mép từng phím, vùng trang trí và hai ngón cùng giữ một hướng trên mô hình dùng chung. Đã gọi suspend/resume trong phép thử host. |
| Build | Đã build runtime C++, bridge và phần Swift dùng chung với app. Đã kiểm cú pháp Swift của giao diện. |

SHA-256 của JAR Tetris là dd7eddda89a9038c08836013a83915f88ca2b38285c8407321871fc6ee9c7cfe. Script check-tetris.sh tải riêng để kiểm thử. [JAR Tetris từ tác giả](https://github.com/MarkLagodych/j2me-tetris/tree/d3eeaf5ce755d955a397b4f898d007054712eafd)

![Tetris ban đầu](Evidence/tetris-start.png) ![Tetris đã di chuyển](Evidence/tetris-right.png)

![Key Probe ban đầu](Evidence/ready-0.png) ![Nhấn](Evidence/press.png) ![Nhả](Evidence/release.png)

## Chờ kiểm thử trên thiết bị

Môi trường Linux không có Xcode, iPhoneOS SDK hoặc iPhone kết nối. Chưa build, ký, cài hay chạy bản iOS. Chờ kiểm tra intro, safe area, lưu skin qua lần đóng app, đa chạm UIKit, giữ để lặp, chuyển nền và âm thanh trên iPhone. Chưa kiểm tra game online, GoPet, đa phiên hoặc toàn bộ API MIDP. Hai JAR đã thử xác nhận đường chạy thực tế của hai JAR đó.

# Rung Rẽ

App iPhone báo chỗ rẽ sang đồng hồ Huawei qua thông báo. Cần iOS 17 trở lên.

## Cài bằng Windows (không cần máy Mac)

1. Tạo repository mới trên GitHub, rồi tải toàn bộ nội dung thư mục này lên, kể cả thư mục `.github`.
2. Mở tab **Actions**, chờ **Build IPA** chạy xong, tải **RungRe-ipa** và giải nén để lấy `RungRe.ipa`.
3. Cài Sideloadly trên máy tính, cắm iPhone, kéo `RungRe.ipa` vào và đăng nhập Apple ID.
4. Trên iPhone: Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị > tin cậy Apple ID của bạn.
5. Bật Chế độ nhà phát triển: Cài đặt > Quyền riêng tư & Bảo mật > Chế độ nhà phát triển.

Với Apple ID miễn phí, app hết hạn sau 7 ngày. Cài lại bằng Sideloadly là dùng tiếp.

## Cài bằng máy Mac

1. Cài Xcode, rồi chạy `brew install xcodegen` và `xcodegen generate` trong thư mục này.
2. Mở `RungRe.xcodeproj`, chọn Team là Apple ID của bạn ở mục Signing. Nếu báo trùng, đổi Bundle Identifier.
3. Cắm iPhone và bấm Run.

## Bật thông báo sang đồng hồ

1. iPhone: Cài đặt > Thông báo > Rung Rẽ: bật Cho phép, Màn hình khoá và Trung tâm thông báo.
2. Huawei Health > thiết bị của bạn > Thông báo: bật mục dành cho app này. Nếu không thấy tên app, tìm mục "Khác".
3. Cài đặt > Bluetooth > (i) cạnh tên đồng hồ: bật Chia sẻ thông báo hệ thống.
4. Tắt chế độ Tập trung và Không làm phiền trên cả hai thiết bị.

## Thử theo thứ tự

1. Mở app, bấm **Thử rung đồng hồ** và khoá màn hình. Sau 8 giây đồng hồ phải rung.
2. Chọn nơi đến, bấm **Chạy thử** và khoá màn hình. App giả lập chuyến đi khi bạn ngồi ở nhà.
3. Đi thật một đoạn ngắn, quen đường.

## Lưu ý

- Tuyến xe máy dùng dữ liệu OpenStreetMap, có thể sai hoặc thiếu biển cấm. Luôn theo biển báo thực tế.
- Khi tìm đường, điểm đi và điểm đến được gửi tới máy chủ công cộng của FOSSGIS. Từ khoá tìm kiếm gửi tới Apple.
- Cần mạng để tìm đường và tìm lại khi đi lệch. Có tuyến rồi thì mất mạng vẫn báo rẽ.
- Vuốt tắt hẳn app sẽ ngừng báo rẽ. Chỉ cần khoá màn hình.

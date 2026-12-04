# Veyra trên macOS

Bản arm64 dùng cùng `Main.qml`, trang chủ, thanh điều hướng, thanh phát, trang Export và bản dịch với Windows. Phiên bản Mac hiện ưu tiên capture HDMI và PS Remote Play H.264/H.265 SDR trên LAN. Mở media để phát độc lập, playlist và mở URL tạm ẩn trên Mac. Trang Export vẫn dùng được để mở và chuyển tệp, kể cả theo lô. Tình trạng kiểm thử được ghi trong [ma trận Windows–Mac](MACOS_SOURCE_MATRIX.vi.md).

Trang Settings dùng chung bố cục với Windows. Bản đóng gói có các nhóm giao diện, cửa sổ, phát lại, âm thanh, PS5, phím tắt, giấy phép, thông tin ứng dụng và tài trợ. Các hàng trong từng nhóm phụ thuộc vào khả năng của backend. Playlist, tùy chọn và cấu hình từng capture card được lưu giữa các lần mở.

Trong **Settings → PS5**, chọn độ phân giải và FPS, bitrate yêu cầu và H.264 hoặc H.265 SDR. Hộp **PS5 Streaming** đọc cùng các giá trị và dùng chúng khi kết nối hoặc kết nối lại. Ghép đôi vẫn thực hiện trong hộp đó.

| Đầu ra | Hành vi |
|---|---|
| PNG, JPEG | Áp dụng hướng EXIF. PNG giữ alpha, JPEG ghép alpha lên nền trắng. |
| MP4 | H.264 hoặc HEVC SDR qua VideoToolbox, audio AAC. Có thể chọn bitrate, chế độ điều khiển bitrate, kích thước đầu ra và audio track. Phụ đề chữ được chuyển khi muxer yêu cầu. |
| MKV | Xuất nguyên tệp giữ codec gốc, audio, phụ đề tương thích và tệp đính kèm. Khi cắt đoạn SDR, hình dùng H.264, tiếng dùng FLAC và phụ đề chữ được cắt đúng mốc. |
| WAV, FLAC, M4A | Nhận file audio hoặc tách track từ video. Có thể đặt thời gian bắt đầu và kết thúc. |

Export ghi trong một thư mục tạm cạnh đích. Chỉ công bố file sau khi helper kết thúc thành công. File đã tồn tại được bảo toàn, lô tự chọn tên khả dụng và hủy lô dọn file đang ghi.

## Build trên Apple Silicon

Điều kiện build là Xcode Command Line Tools và Homebrew đã có `uv`, `python@3.14`, `dav1d`, `opus` và `openssl@3`. Dùng bộ nguồn `FFmpeg-9.0.1-slices256-dav1d-zlib-source.zip` đúng SHA-256 mà script kiểm tra. Script tạo môi trường build trong `work/`, tải Qt 6.8.3 và dựng Chiaki cùng SDL 3.4.14 từ các commit đã khóa. Bản build thủ công thiếu SDL có thể dùng đường tay cầm cơ bản của GameController.

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
PATH="/opt/homebrew/bin:$PATH" bash scripts/macos/build.sh "$PWD/work/port/source.zip"
bash scripts/macos/setup-development-signing.sh
PATH="/opt/homebrew/bin:$PATH" work/port/tools/bin/python scripts/macos/package.py \
    work/build/apps/veyra-macos/Veyra.app work/artifacts/Veyra-macOS-arm64-local.zip \
    --macdeployqt "$PWD/work/port/qt/6.8.3/macos/bin/macdeployqt"
```

Trong checkout đã khởi tạo chữ ký phát triển, script đóng gói dùng chứng thư của máy và bundle ID `org.veyra.media.dev`. Giữ thư mục riêng `work/local-signing` khi dọn build. Trên cùng tài khoản macOS, các gói ký bằng danh tính này dùng lại quyền Camera và Microphone đã cấp. Mở bundle bằng Finder hoặc lệnh `open`. Khi chưa khởi tạo chữ ký, mặc định là ad hoc và macOS có thể hỏi lại sau khi build. Script kiểm tra liên kết của bundle và đặt phiên bản macOS tối thiểu theo binary đã đóng gói.

Gói tạo ra ở bước trên là ZIP. Giải nén vào một thư mục mới, kiểm chữ ký rồi mở ứng dụng.

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
app_dir=$(mktemp -d "$PWD/work/artifacts/veyra-open.XXXXXX")
ditto -x -k "$PWD/work/artifacts/Veyra-macOS-arm64-local.zip" "$app_dir"
codesign --verify --deep --strict "$app_dir/Veyra.app" &&
    open "$app_dir/Veyra.app"
```

Mở **Thu màn hình** từ menu nguồn hoặc dùng `open "$app_dir/Veyra.app" --args --screen` sau khi thoát phiên Veyra đang chạy. macOS cấp quyền qua **Screen & System Audio Recording**. Chọn màn hình hoặc cửa sổ, giới hạn FPS theo nguồn/30/60, bật hoặc tắt con trỏ và chọn Fit/Fill. Nhập lề cắt theo pixel hoặc chọn **Xem trước và kéo**. Veyra lưu lựa chọn và dùng ScreenCaptureKit để lấy hình. Khi mở lại, cửa sổ đã mất cần được chọn lại.

Sau khi ghép đôi PS5 thành công, bản Mac lưu một hồ sơ cho mỗi địa chỉ console trong Keychain của tài khoản hiện tại. Chọn console đã lưu để kết nối lại, gửi lệnh đánh thức hoặc xóa hồ sơ. PIN ghép đôi dùng để đăng ký và sẽ cần nhập lại nếu địa chỉ hay thông tin ghép đôi đã thay đổi.

Hộp **PS5 Remote Play** có lựa chọn **Fit**, **Fill/Crop** và **Stretch** cho cửa sổ game. Tỉ lệ PS5 và HDMI được lưu riêng.

Trong hộp **Capture card**, bật **PS5 controller** và chọn console đã ghép đôi để lấy hình, tiếng từ HDMI và chuyển tay cầm qua Remote Play. Chế độ này khởi động sau khi capture nhận được tín hiệu và dùng một phiên Remote Play. PS5 vẫn gửi luồng duy trì kết nối 720p30 khoảng 5 Mbps, Veyra bỏ luồng đó khi nhận.

## Kiểm media và phát lại

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
work/port/tools/bin/python tests/macos/media_smoke.py work/build/apps/veyra-macos/Veyra.app \
    --ffprobe "$PWD/work/port/ffmpeg/bin/ffprobe" --work "$PWD/work/checks"
```

CTest chạy kiểm timeline export, Remote Play core và mô phỏng đồng hồ audio trong 2 giờ. Khi build có Remote Play, CTest dùng FFmpeg của build để tạo mẫu H.264/H.265 ở 720p60. Mỗi codec được giải mã qua VideoToolbox ở hai ca, phát liên tục và đợi khung khóa kế tiếp sau khi mất tham chiếu. Có thể chạy riêng nhóm này bằng `ctest --test-dir work/build -R '^mac-remote-' --output-on-failure`. Probe `veyra-playback-probe` quan sát PTS và thời điểm callback từ Qt. Nghiệm thu khi chơi trên thiết bị thật cần đo nhịp hiện hình, độ lệch tiếng và độ trễ vật lý.

Bản kiểm thử Mac với `BUILD_TESTING=ON` chạy cùng bộ Qt Quick với Windows. Từ thư mục gốc, dựng bộ test và chạy với QML đã stage trong thư mục build.

```sh
cmake --build work/build --target veyra_qml_quick_stage -j2
work/build/apps/veyra-macos/veyra_qml_quick_tests -platform offscreen
```

Đối chiếu kết quả theo tên từng ca với Windows. Dùng bài kiểm riêng cho quyền macOS, card HDMI, đầu ra tiếng, VideoToolbox và cửa sổ native. Các ca giao diện dùng chung chạy tự động trên hai nền tảng.

Với `BUILD_TESTING=ON`, chế độ `--ui-smoke` mở chính giao diện dùng chung, chuyển Home → trình phát → Export rồi chạy nút Export cho PNG, MP4 và WAV. Truyền một file PNG, một video SDR có audio và một thư mục đầu ra đã tạo, chưa chứa file trùng tên.

## Dùng capture card trong Veyra

Từ trang chủ chọn **Capture card**, chọn tên card cho **Video input device** và chọn cùng card ở **Audio input** nếu cần nghe tiếng HDMI. Bấm **Connect and start**. macOS dùng quyền **Camera** cho video UVC và **Microphone** cho audio đầu vào. Nếu danh sách hình trống, bấm nút làm mới để cho phép Veyra dùng Camera rồi chọn lại card. Quyền áp dụng cho ứng dụng đã yêu cầu. Để chuyển tệp cục bộ, dùng hộp chọn tệp trong trang Export.

Khi chơi qua capture card, dùng nút **Phóng to** trên thanh phía trên để mở rộng khung chiếu tới vùng làm việc của màn hình. Bấm lại để khôi phục cửa sổ. F11 dùng toàn màn hình hệ thống của macOS. Nếu vào F11 khi đang Phóng to, lúc thoát Veyra trở lại kích thước Phóng to trước đó.

Mở **Pro Mode** bằng biểu tượng thanh trượt trên thanh điều hướng. Trang dùng chung vùng xem, menu nguồn, nút chụp khung hình và thanh điều khiển với Windows. Mục **Sound** cho chỉnh âm lượng, tắt tiếng, chọn đầu ra và bật/tắt nghe trực tiếp theo capture card. **Ctrl+M** theo cách ghi phím của Qt chuyển giữa giao diện tối giản và Pro Mode. Những mục cần bộ xử lý Windows như tăng cường hình, nội suy và sơ đồ node được ẩn trên Mac.

Khi xem HDMI, mục **Display** dùng chung bộ chọn tỉ lệ với Windows. Mac có **Fit** để giữ trọn khung, **Fill/Crop** để lấp đầy vùng xem bằng cách cắt mép và **Stretch** để kéo giãn. Cài đặt này được nhớ giữa các lần mở ứng dụng.

## Theo dõi upstream

Mốc sản phẩm là [Likely7/Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo). Giữ QML, cấu hình và lõi Remote Play ở mã nguồn chung. `apps/veyra-macos` triển khai các phần nối với Qt Multimedia, AVFoundation, VideoToolbox và quyền trên macOS.

Chạy các lệnh PowerShell dưới đây từ thư mục gốc của checkout Veyra. Các lệnh tải đối tượng Git để đối chiếu và mô phỏng hợp nhất. Nhánh, index và tệp trong workspace giữ nguyên.

```powershell
$upstreamUrl = 'https://github.com/Likely7/Veyra-NRVideo.git'
$upstreamRef = git ls-remote $upstreamUrl refs/heads/main
if ($LASTEXITCODE -ne 0 -or !$upstreamRef) { throw 'Không xác định được upstream' }
$upstreamTip = ($upstreamRef -split '\s+')[0]
git fetch --no-tags --no-write-fetch-head $upstreamUrl refs/heads/main
if ($LASTEXITCODE -ne 0) { throw 'Không tải được upstream' }
$base = git merge-base HEAD $upstreamTip
if ($LASTEXITCODE -ne 0) { throw 'Chưa xác định được commit chung' }
$upstreamFiles = @(git diff --name-only "$base..$upstreamTip")
$pendingFiles = @(git diff --name-only HEAD; git ls-files --others --exclude-standard)
$pendingFiles | Where-Object { $_ -in $upstreamFiles }
git merge-tree --write-tree --name-only HEAD $upstreamTip
```

`merge-tree` chỉ kiểm phần đã commit. Đối chiếu riêng những tệp còn sửa trùng với upstream. Sau khi tích hợp, kiểm lại các luồng bị tác động trên Mac và Windows. Khi thay đổi đi qua đường capture, chạy lại với capture card thật.

## Đo HDMI capture

Với gói phát triển có `BUILD_TESTING=ON`, có thể kiểm cả phiên preview của Veyra bằng card thật. Ví dụ sau dùng UGREEN 25854 ở 1080p60, profile riêng, quyền đã cấp và backend Qt FFmpeg có timestamp cho khung video. Phép đo chỉ đọc thời điểm của buffer, không ghi nội dung HDMI. Log so sánh tốc độ đồng hồ của hai luồng ở đầu vào. Backend Darwin có thể thiếu timestamp của khung video trong Qt, khi đó phép kiểm vẫn đo được nhịp callback nhưng không tính được độ trôi giữa hình và tiếng.

Để đo đồng bộ tại đầu ra, dùng nguồn HDMI có vạch sáng và tiếng bíp được tạo cùng thời điểm. Ghi lại màn hình Veyra và loa bằng cùng một thiết bị đo ở đầu và cuối phiên. Với mỗi lần, lấy thời điểm nghe tiếng bíp trừ thời điểm thấy vạch sáng. Chênh lệch giữa hai lần cho biết tiếng đã trôi bao nhiêu. Muốn đo riêng độ trễ HDMI đến màn hình, cần có mốc phát HDMI và thời điểm màn hình đổi sáng trên cùng một đồng hồ. FPS và thời gian gọi Present trong log chỉ mô tả các bước bên trong ứng dụng.

Để đọc hai đoạn quay có tiếng bíp 1 kHz, dùng `tests/macos/measure_display_av.py`. Giữ vị trí máy quay và chế độ ghi như nhau ở hai đầu phiên. Dùng `--roi` để chọn vùng nằm trong ô sáng trên bản quay. Ví dụ dưới đây dùng tọa độ 380, 220 và vùng 520×280 pixel. Thay theo vị trí màn hình trong video thực tế.

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
python3 tests/macos/measure_display_av.py \
    --ffmpeg "$PWD/work/port/ffmpeg/bin/ffmpeg" --roi 380 220 520 280 \
    "$PWD/work/checks/session-start.mp4" "$PWD/work/checks/session-end.mp4"
```

`median_ms` dương nghĩa là tiếng đến sau hình trong đoạn quay. `change_ms` là mức thay đổi từ đầu đến cuối phiên. `sampling_resolution_ms` cộng khoảng lấy mẫu video tại mốc và cửa sổ nhận diện tiếng 10 ms. Con số này chưa tính sai lệch do thiết bị quay.

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
export PATH="$PWD/work/port/tools/bin:/opt/homebrew/bin:$PATH"
check_dir=$(mktemp -d "$PWD/work/artifacts/veyra-capture-check.XXXXXX")
cmake --build work/build --target Veyra -j2 &&
    python3 scripts/macos/package.py \
        work/build/apps/veyra-macos/Veyra.app "$check_dir/Veyra.zip" \
        --macdeployqt "$PWD/work/port/qt/6.8.3/macos/bin/macdeployqt" &&
    ditto -x -k "$check_dir/Veyra.zip" "$check_dir" &&
    codesign --verify --deep --strict "$check_dir/Veyra.app"
```

Sau khi gói kiểm thử được xác thực, thoát Veyra nếu đang mở cùng capture card rồi chạy phép đo trong cùng phiên Terminal.

```bash
mkdir -p "$PWD/work/checks"
probe_dir=$(mktemp -d "$PWD/work/checks/preview-timing.XXXXXX")
open -n -W -a "$check_dir/Veyra.app" --stderr "$probe_dir/card.log" \
    --env QT_MEDIA_BACKEND=ffmpeg --env VEYRA_TEST_EXISTING_CAPTURE_GRANTS=1 \
    --env VEYRA_TEST_CAPTURE_RATE=60 --env VEYRA_TEST_CAPTURE_SECONDS=240 \
    --args --check-capture "UGREEN 25854" "1920 × 1080" "$probe_dir"
grep -E 'capture-callback-gaps|Verified capture dialog' "$probe_dir/card.log" &&
    python3 tests/macos/capture_timing.py "$probe_dir/card.log"
```

Chạy từ Terminal trong phiên desktop đang hoạt động. Đóng ứng dụng nào đang mở cùng capture card, giữ nguồn HDMI đang phát và cho phép Terminal dùng Camera và Microphone khi macOS hỏi.

```bash
cd "$HOME/MyGitProject/Veyra-NRVideo-macos"
mkdir -p work/port/tmp work/port/cache/clangs
TMPDIR="$PWD/work/port/tmp" xcrun swiftc -module-cache-path "$PWD/work/port/cache/clangs" \
    tests/macos/capture_probe.swift -o work/port/capture_probe
work/port/capture_probe "UGREEN 25854" 120 --request-access
```

Bài đo mở cùng tên thiết bị ở đầu video và audio, rồi in FPS, khoảng cách callback p95, số frame bị bỏ và biến thiên A/V theo cửa sổ 10 giây. Probe chỉ đọc timestamp và số lượng buffer.

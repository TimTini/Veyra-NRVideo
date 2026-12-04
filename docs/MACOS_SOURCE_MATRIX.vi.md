# Ma trận nguồn phát trên Windows và macOS

Đối chiếu ngày 27-11-2026. Phạm vi là tám điểm vào trên Home trong ảnh. Mỗi hàng nhóm các điều khiển có cùng cách xử lý. “Có” nghĩa là có đường thực thi trong ứng dụng. Việc đã kiểm trên máy thật ghi riêng ở cuối. “Cần port” nghĩa là mục có thể xây trên Mac nhưng bản hiện tại thiếu phần thực thi.

Phạm vi thực hiện cập nhật ngày 28-11-2026 tập trung vào HDMI và PS5 Remote Play SDR. PC Streaming qua Sunshine/Moonlight, Xbox Streaming, khử nhiễu và khử răng cưa, SR/DLSS, VFG, chỉnh màu/HDR nâng cao, theo dõi GPU, node/preset, ghi hình, replay và virtual camera đã được loại khỏi phần việc bản Mac. Các hàng liên quan dưới đây giữ để đối chiếu với Windows.

## Tệp, playlist và URL

Bản Mac ưu tiên stream game hiện tạm tắt các lối mở trình phát media độc lập, gồm tệp, playlist và URL. Các hàng dưới đây ghi khả năng của mã và kết quả kiểm thử trước khi ẩn. Export vẫn hỗ trợ mở tệp từ hàng đợi để xem trước và chuyển đổi.

| Nguồn | Các mục con trên PC | macOS sau thay đổi |
|---|---|---|
| Open video | Chọn video hoặc ảnh, bộ lọc media / tất cả tệp, mở, hủy | Có. Hộp chọn tệp của macOS có thêm bộ lọc. Có thể chọn nhiều tệp vào playlist và mở tệp đầu. |
| Playlist | Nhập thư mục, thêm tệp, thả tệp, số mục, xóa danh sách, đóng cửa sổ | Có, chung PlaylistWindow và PlaylistModel. |
| Playlist | Chọn, nhấp đôi để phát, trước/sau, định vị bài đang phát, kéo đổi thứ tự, bỏ từng mục | Có, chung giao diện. |
| Playlist | Thứ tự thủ công, tên A–Z/Z–A, ngày sửa mới/cũ, kích thước lớn/nhỏ, tự phát bài kế, xóa lịch sử có xác nhận | Có. Mac lưu tám tệp gần nhất qua các lần mở Veyra. Đã kiểm khôi phục và xóa bằng hai lần chạy ứng dụng. |
| Tốc độ phát tệp | Các mức 1×, 1,5×, 2×, 3× và tùy chỉnh 0,25–4× | Mac dùng chung menu và hộp nhập, hiện đúng dải 0,25–3×. Bản đóng gói từ chối 4× và đồng hồ media tiến khoảng 2,5 lần tốc độ thực trên cả Darwin và FFmpeg. Chưa đo cao độ âm thanh. |
| Phụ đề khi phát tệp | B bật/tắt, T chuyển phụ đề chính, Y chuyển phụ đề phụ | Mac dùng chung B và T. Đã thử với track Anh và Pháp trong MP4. Qt MediaPlayer trên bản Mac hiện chỉ nối một track phụ đề, nên phím Y chỉ hoạt động trên Windows. |
| Open media URL | Nhập HTTP, HTTPS, RTSP, RTP hoặc UDP, mở, hủy | Có hộp chung. Đã thử HTTP MP4 với Darwin và FFmpeg. Hết video HTTP giữ nguyên nguồn, hết video trong playlist cục bộ chuyển sang mục tiếp theo. Sau HTTP 404, Space mở lại cùng URL khi video đã xuất hiện. Đã thử cả Darwin và FFmpeg. Chưa kiểm đủ HTTPS, RTSP, RTP, UDP. |
| Tự kết nối lại URL | Công tắc Playback áp dụng khi mở nguồn | Mac dùng chung công tắc. Nếu vị trí phát URL đứng yên 5 giây trong khi trình phát vẫn báo đang chạy, Mac lên lịch thử lại. Darwin và FFmpeg đã qua phép thử ngắt HTTP giữa lúc truyền MP4. Khi kết nối phục hồi, Veyra mở lại cùng URL và phát tiếp từ vị trí đã lưu. Khi máy chủ tiếp tục trả lỗi sau ba lần thử, Veyra dừng và báo lỗi. Nút Phát mở lại URL từ vị trí đã lưu. Đổi nguồn hủy lần thử đang chờ. |
| Open media URL | Timeshift tắt / 1 / 2 / 5 phút | Cần port bộ đệm và seek cho nguồn live. Hiện ẩn. |

## Capture card

| Nhóm | Các mục con trên PC | macOS sau thay đổi |
|---|---|---|
| Xem trước | Ảnh đại diện của phiên, trạng thái và FPS trong hộp thiết lập | Chung khung xem trước. Mac lấy ảnh từ phiên đang phát, hiển thị FPS cấu hình rồi đến FPS đo tại đầu vào preview mỗi giây trong khi hộp mở. Trạng thái chờ xuất hiện khi chưa nhận khung trong cửa sổ đo. Đã kiểm ảnh và số đo trên UGREEN 25854 ở 1080p30 và 1080p50. Trạng thái và số FPS có nhãn trợ năng trên cả hai nền tảng. Trên gói Mac Release, đọc 15 giá trị từ bộ đếm khi dùng UGREEN ở 1080p60, trung bình 59,95 FPS. |
| Thiết bị | Chọn video input, làm mới, trạng thái khi thiếu card | Có, chung hàng chọn thiết bị. |
| Định dạng | Chọn độ phân giải, FPS, pixel format theo tổ hợp | Có. Bổ sung FPS rời rạc mà AVFoundation báo cho định dạng tương ứng với Qt. Trên UGREEN 25854 ở Mac thử, AVFoundation công bố tối đa 1920×1080. NV12 có 60/50/30/20/10 FPS và YUYV có 10/5 FPS ở độ phân giải này. Đã chọn NV12 60 và YUYV 10 qua Veyra. Nhập 2560×1440 bị từ chối, giữ mode trước đó. Mac áp lại thời lượng khung cả khi chọn FPS tối đa. Trên UGREEN 25854 ở 1080p, sau 50 → 60, đo 60,00 FPS qua callback Darwin và 60,01 FPS qua timestamp FFmpeg trong 10 giây. |
| Định dạng | Mở danh sách định dạng cũ, tìm theo nhiều từ, đếm kết quả, chọn chính xác, đóng | Đã bổ sung bằng CaptureLegacyPicker dùng chung. Chỉ liệt kê các tổ hợp mà backend Mac có thể yêu cầu. |
| Định dạng | Nhập độ phân giải tùy chỉnh, kiểm và chọn | Cả hai dùng chung ô nhập và nút kiểm. Mac đối chiếu kích thước với các chế độ mà thiết bị công bố, báo lỗi và giữ lựa chọn trước khi nhập sai. Windows còn truy vấn driver về kích thước trong dải và bước nhảy hỗ trợ. |
| Định dạng | Hiện mọi FPS thay cho danh sách thông dụng | Chung công tắc, bộ lọc và thứ tự với Windows. UGREEN 25854 ở 1080p trên Mac hiện 3 mức thường dùng, mở rộng được 6 mức và thu gọn lại giữ lựa chọn. |
| Định dạng | Gõ FPS thiết bị thủ công, 0 theo định dạng | Chung ô nhập với Windows, Mac kiểm dải AVFoundation và lưu theo card. UGREEN 25854 ở 1080p, menu 30 FPS: nhập 50 đo 50,31 FPS, nhập 0 đo 30,00 FPS. Chưa thử trên card có dải FPS liên tục. |
| Driver | Device properties, input selection/crossbar | Thuộc DirectShow trên Windows. Trên Mac dùng bộ chọn và cấu hình mà AVFoundation công bố. |
| SDK | Blackmagic native capture | DeckLink SDK có bản macOS. Veyra Windows dùng ABI sinh từ Win IDL, còn bản Mac cần adapter gọi Desktop Video runtime trên Mac. Máy thử không nhận DeckLink/UltraStudio và không thấy runtime DeckLink, nên chưa có bản port hoặc kiểm phần cứng. [DeckLink SDK](https://sdk-doc.blackmagicdesign.com/decklink-sdk/) |
| SDK | Magewell Low Latency | MWCapture có SDK Mac. Chế độ partial-frame là tính năng của **Pro Capture PCIe**. Adapter Veyra hiện gọi SDK qua Windows và hai thiết bị đang kết nối đều là UGREEN. Giữ hàng tùy chọn ẩn trên Mac. [Magewell SDK](https://www.magewell.com/sdk) · [Phạm vi Low Latency](https://www.magewell.com/developer/26/detail) |
| Audio | Chọn đầu vào / không thu âm, bật tắt nghe trực tiếp | Có. Profile theo từng card, giữ mã thiết bị âm thanh. Khi đầu vào đã lưu tạm vắng, Mac báo chọn lại và giữ phiên đang phát. Đã thử trường hợp thiếu ID, chọn lại UGREEN rồi kết nối lại 50 → 60 FPS trong cùng phiên. Nghe trực tiếp dùng AVFoundation. Mục Âm thanh trong Settings cho chọn đầu ra macOS hoặc theo hệ thống, dùng cho phát tệp và nghe capture. Đã kiểm chọn thiết bị và trở về mặc định. Khi đầu ra đã lưu vắng mặt, bộ chọn đánh dấu thiết bị chưa kết nối, hiển thị đường phát mặc định đang dùng và giữ ID đã lưu; việc nghe thực tế khi đổi loa cần kiểm riêng. |
| Audio | Loa ảo Veyra, cài, hướng dẫn, gỡ, ngắt capture trước khi gỡ, mở Windows Recording Settings, trang VB-Audio | Trình cài và luồng **Listen to this device** của Veyra dành cho Windows. VB-Audio có driver Mac riêng. Veyra Mac chọn đầu ra qua Core Audio/AVFoundation. [VB-Audio](https://vb-audio.com/Cable/) |
| Audio | Dolby/DTS tự động, ép PCM, ưu tiên bitstream | Veyra Windows có đường IEC 61937 và đầu ra WASAPI. Veyra Mac dùng monitor AVFoundation, đã xác nhận nhận PCM từ UGREEN. Passthrough AC-3/DTS cần nguồn, card và đầu ra chấp nhận bitstream; chưa có bộ thiết bị đó để nghiệm thu. [AVCaptureAudioPreviewOutput](https://developer.apple.com/documentation/avfoundation/avcaptureaudiopreviewoutput) |
| Hình | Màu tự động, HDR PQ, HDR HLG, SDR 709. Range tự động, limited, full. Ép hiển thị SDR | Cần đường quản lý màu cho preview, ảnh chụp và đầu ra. Chưa có override trong backend Mac. |
| Hình | Bộ đệm thiết bị tự động, tối thiểu, mặc định driver | Thiết lập hàng đợi DirectShow không áp dụng cho camera Qt. Muốn điều chỉnh độ trễ trên Mac cần backend và đo riêng. |
| Hình | Lật dọc | Đã bổ sung cho preview lẫn ảnh chụp và lưu theo card. |
| PS5 controller | Chỉ chuyển tay cầm qua Remote Play khi dùng hình HDMI, chọn console đã pair, trạng thái, đi ghép đôi, reconnect, login PIN, chuyển input khi chạy nền, thông tin tay cầm/gyro | Mac dùng chung điều khiển và luồng Chiaki bỏ hình, tiếng của Remote Play. Chỉ khởi động sau khi capture đã nhận định dạng và có hồ sơ console đã ghép đôi. Mẫu loopback đã kiểm khởi động và dừng phiên mà không mở cửa sổ stream hoặc yêu cầu chuyển nguồn. Chưa thử đồng thời card và PS5 thật. |
| Trợ giúp | Hướng dẫn NV12/YUY2/RGB/P010, tốc độ capture, SR/VFG, số đo trên PC, liên kết bài gốc | Dùng chung hộp hướng dẫn và liên kết. Trên Mac có giải thích định dạng, tốc độ lấy khung hình và khác biệt giữa HDMI passthrough với chế độ thu. Phần SR/VFG và số đo GPU PC chỉ hiện trên Windows. |
| Phiên | Kết nối và bắt đầu, ngắt kết nối, hủy, tiếp tục lần trước, tạm dừng / phát tiếp | Mac thêm tạm dừng hình và tiếng qua nút Phát hoặc Space. Giữ khung gần nhất và giữ phiên card, rồi nhận khung mới khi phát tiếp. Đã thử UGREEN 25854 1080p60 qua Darwin và FFmpeg. Mac hiện đang mở nguồn tới khi xác nhận khung đầu. Khi backend báo lỗi camera, ứng dụng kết thúc phiên lỗi, giữ cấu hình đã lưu và mở lại hộp chọn để kết nối lại. |

Phép đo UGREEN 25854 ở 1080p60 qua Qt FFmpeg trong 240 giây ghi nhận 14.382 khung, 59,92 FPS theo timestamp nguồn và một khoảng giữa hai callback vượt 50 ms (95,56 ms). Trong 23 cửa sổ khớp nhau, chênh lệch đồng hồ A/V đầu vào thay đổi +6 ms trên 220,1 giây và độ dốc trung vị là −0,50 ms/phút. Để đo độ trễ hoặc lệch tiếng ở đầu ra cần quan sát hình tại màn hình và tiếng tại loa. Backend Darwin hiện thiếu timestamp video ở QVideoSink nên phép tính này dùng FFmpeg.

Một lượt riêng trên gói kiểm ký, dùng Darwin mặc định ở 1080p60, nhận 14.335 khung trong 240,005 giây. FPS theo callback là 59,72, có ba khoảng trên 50 ms, dài nhất 113,54 ms. Bộ đếm âm thanh đầu vào nhận 22.513 block. Trong lượt này ứng dụng ghi hai lần đổi trạng thái toàn màn hình, nên số liệu mô tả phiên thực tế và chưa cô lập riêng ảnh hưởng của toàn màn hình.

Phép thử có kiểm soát sau đó dùng cùng card, backend Darwin và 1080p60. Giữ cửa sổ 30 giây có khoảng callback lớn nhất 33,75 ms. Trong hai lượt đổi trạng thái, cả bốn lần vào toàn màn hình có một khoảng 55,33–126,90 ms ngay sau khi cửa sổ đổi trạng thái. Bốn lần thoát không có khoảng tương ứng vượt 50 ms. Một khoảng riêng lúc khởi động xuất hiện trước lần đổi đầu. Đây là quan sát tại callback hình, chưa xác định được bước gây chậm.

Phép đo cùng lúc với timer giao diện 10 ms đã xác nhận callback hình và timer cùng trễ khi vào toàn màn hình. Qua FFmpeg, hai lần vào có khoảng callback 118,31 ms và 60,04 ms, trong khi dấu thời gian hai khung liên tiếp vẫn cách khoảng 16,7 ms. Darwin có độ trễ giao diện tương tự. Một lần thoát trong phép đo mới cũng vượt 50 ms. Dữ liệu khoanh vùng các lần chậm này ở khâu giao khung tới luồng giao diện trong lúc đổi cửa sổ. Chưa xác định được chi phí riêng của AppKit và phần xử lý QML.

Đối chứng dùng một `QWindow` trống trong cùng tiến trình, giữ cửa sổ capture ở chế độ cửa sổ. Với UGREEN 25854 ở 1080p60 qua FFmpeg, lần vào toàn màn hình đầu tiên của cửa sổ trống tạo khoảng callback 92,11 ms và khoảng timer giao diện 92,23 ms. Cửa sổ Veyra trong lượt riêng có số tương ứng 93,26 ms và 93,36 ms. Cả hai giữ khoảng timestamp nguồn gần 16,7 ms ở điểm đo. Qt 6.8.3 gọi AppKit để đổi toàn màn hình trên Cocoa. Kết quả cho thấy có thể tái hiện phần trễ này khi cửa sổ chuyển trạng thái không có cảnh QML. Mỗi ca chạy một lượt, nên chưa định lượng phần chi phí riêng của Qt, AppKit hay QML.

Đối chứng tiếp theo dùng cùng gói kiểm và cùng card 1080p60 qua FFmpeg. Đổi kích thước cửa sổ Qt trống tới vùng làm việc của màn hình rồi khôi phục mất 1,03–1,48 ms mỗi lần. Trong 20 giây, khoảng callback lớn nhất là 30,83 ms. Dùng toàn màn hình hệ thống trên cửa sổ trống tạo hai khoảng 101,38 và 56,34 ms khi vào, với timestamp nguồn cách 16,67 ms. Phép đo này chỉ kiểm thao tác trên cửa sổ trống. Cần kiểm riêng cửa sổ chiếu game, thanh menu và Dock trước khi áp dụng.

Đọc log phiên Windows đang chạy, UGREEN 25773 ở 1080p60. Trong 131,86 phút, bộ đếm nhận tăng 474.750 khung và bộ đếm rớt tăng 13. Chênh lệch đồng hồ nội bộ được ghi từ −46,77 ms ở đầu tới −45,04 ms ở cuối. Trong đoạn 4 phút gần cuối, bộ đếm rớt và audio underrun giữ nguyên, FPS đầu vào 59,98–60,01. Trung vị của các giá trị P95 từ callback đến khi Present trả về là 21,79 ms. Đây là số liệu của app Windows đang chạy với card 25773, nên được ghi riêng với phép đo Mac dùng card 25854.

Trong lượt Pro Mode qua FFmpeg có hai khoảng callback 568 ms và 536 ms. WindowServer ghi hai lần đổi chế độ hiển thị và hết thời gian chờ phản hồi từ đúng PID của Veyra. Hai khoảng callback cách nhau 6,092 giây, còn hai lần hết thời gian chờ cách nhau 6,102 giây. Timestamps nguồn giữa hai khung cạnh mỗi khoảng ngắt vẫn cách 16,67 ms. Kết quả khoanh vùng hai khoảng ngắt quanh việc đổi cấu hình màn hình. Vẫn thiếu phép thử độc lập để xác định thao tác khởi phát và phần thời gian ở từng khâu.

## PS5 streaming

| Nhóm | Các mục con trên PC | macOS sau thay đổi |
|---|---|---|
| Console | Console đã lưu, địa chỉ IP/hostname, tìm trên LAN, đánh thức | Nhập địa chỉ hoặc bấm Tìm và chọn PS5 trên LAN. Dùng chung bộ dò và lệnh đánh thức Chiaki. Mac chọn được máy mẫu ở trạng thái chờ và đã gửi gói đánh thức tới bộ nhận loopback. Chưa đánh thức PS5 thật. |
| Pair | PSN Account ID, mở hướng dẫn lấy ID, PIN ghép đôi 8 chữ số, pair và lưu, xóa bản ghép đôi | Sau khi Chiaki ghép đôi, Mac lưu thông tin ghép đôi trong Keychain theo địa chỉ console. Có thể chọn hồ sơ để kết nối lại mà không nhập PIN, hoặc xóa hồ sơ. Trên gói ký đã kiểm tạo hai hồ sơ mẫu, cập nhật, liệt kê, đọc lại và xóa bằng Keychain. Chưa ghép đôi PS5 thật. |
| Stream | 720p30, 720p60, 1080p30, 1080p60 | Đã bổ sung, dùng chung danh sách với PC và truyền vào VideoProfile. |
| Stream | 5, 10, 15, 20, 30, 50, 80, 100 Mbps | Dùng chung danh sách. Hộp Mac dùng cùng giá trị cho hiển thị và lệnh kết nối. Profile sai dùng giá trị mặc định hiện hành 1080p60 / 15 Mbps. Đã kiểm 720p30 / 100 Mbps và profile lỗi trong hộp; chưa đo bitrate phiên PS5 thật. |
| Hình | H.264, H.265, H.265 HDR. Decode auto, CPU, D3D12VA. Lấy mẫu tương thích / chi tiết | Mac có H.264 và H.265 SDR trong cùng danh sách codec với Windows. CoreMedia nhận bộ tham số VPS/SPS/PPS của HEVC và VideoToolbox giải mã được mẫu 60/60 khung. Với mẫu 720p60 qua hàng đợi Remote Play chung, cả H.264 và H.265 chờ đúng IDR khi mô phỏng mất tham chiếu, bỏ 10 khung rồi giải mã đủ 50 khung được phép vào. Chưa xác minh luồng PS5 thật. H.265 HDR nằm ngoài phạm vi. D3D12VA chỉ có trên Windows. |
| Tỉ lệ hiển thị | Bộ chọn tỉ lệ ở Pro Mode | Mac dùng cùng bộ chọn Fit, Fill/Crop, Stretch trong hộp PS5. Lưu riêng với HDMI và áp vào lớp hiển thị AVFoundation. Đã kiểm lớp hiển thị và liên kết cài đặt trên gói ký. |
| Âm thanh | Dùng âm lượng của trình phát | Mac nối âm lượng và tắt tiếng của trình phát chính tới bộ phát AVFoundation của PS5 Streaming. Đã kiểm binding QML và thuộc tính bộ phát với 25% và 0%. Bộ chọn đầu ra cũng áp dụng cho Remote Play. Đã kiểm chọn thiết bị, quay về đầu ra mặc định khi thiết bị lưu vắng mặt và gửi PCM thử qua bộ phát sau chuyển đổi. Nghe và đo đồng bộ trên PS5 thật chưa xác minh. |
| Input | Chỉ xem, chỉ chuyển thao tác nhấn touchpad, hiệu chỉnh gyro | Bản Mac có SDL3 dùng chung bộ xử lý Windows cho nút, hai điểm chạm, gyro và phản hồi tay cầm. Hai điều khiển touchpad và gyro dùng chung QML. Công tắc chỉ gửi nhấn touchpad được lưu, nút hiệu chỉnh chỉ bật khi phiên có tay cầm hỗ trợ. Fixture ảo trên cả hai OS đã xác nhận đường dữ liệu và thuật toán hiệu chỉnh. Bản Mac đóng gói đã qua kiểm liên kết cài đặt và trạng thái nút khi chưa kết nối. Cần xác nhận với tay cầm và PS5 thật. |
| HDMI | Dùng hình capture và mở thiết lập capture | Bản Mac có phiên chỉ chuyển tay cầm từ hộp Capture card. Đã kiểm điều khiển chung và phiên loopback như ở bảng capture. |
| Phiên | Kết nối, hủy, ngắt, áp dụng và reconnect, login PIN và gửi | Dùng chung các nút kết nối, ngắt và áp dụng cấu hình rồi kết nối lại. Mac giữ nguồn hiện tại trong lúc ghép đôi. Khi `SessionInbox` chấp nhận khung hình đầu tiên từ bộ hiển thị, Mac chuyển sang stream mới. Đã kiểm hủy và thất bại qua localhost, cùng thao tác chuyển nguồn khi mô phỏng tín hiệu khung đầu. Chưa thử với PS5 thật. |

## PC streaming, Xbox và Screen capture

| Nguồn | Các mục con trên PC | macOS sau thay đổi |
|---|---|---|
| PC streaming · host | Danh sách Sunshine, thêm IP/host thủ công, refresh, chọn, pair, PIN, xóa host, trạng thái online/paired | Cần port client Moonlight. Lớp giao thức hiện liên kết Winsock, Crypt32, DNSAPI và các thư viện Win32. Toàn thẻ hiện ẩn. |
| PC streaming · app | Danh sách game/app theo host đã pair, trạng thái đang chạy, chọn, tiếp tục, thoát app trên host | Cùng phụ thuộc Moonlight. |
| PC streaming · video | 720p/1080p/1440p/4K/native, 30/60/90/120/144 FPS, bitrate 5–500 Mbps, auto/H.264/HEVC/AV1, HDR | Controls có thể dùng lại khi có backend. Chưa có đường media Moonlight trên Mac. |
| PC streaming · input/audio | Stereo/5.1/7.1, gamepad, tự thu bàn phím/chuột, đổi độ phân giải host, host cùng phát tiếng | Cần backend input/audio và phiên Sunshine. |
| PC streaming · phiên | Bắt đầu, hủy thao tác, đóng, ngắt | Cần kết nối thật đến host đã pair. |
| Xbox · tài khoản | Đăng nhập/đăng xuất, mã thiết bị, mở trang đăng nhập, trạng thái | Cần port xác thực và lưu token. Target Xbox hiện liên kết WinHTTP, Crypt32, Shell32 và Winsock. Toàn thẻ hiện ẩn. |
| Xbox · console | Liệt kê, chọn console, trạng thái nguồn, làm mới | Cần tài khoản và dịch vụ Xbox. |
| Xbox · stream | Tay cầm, ép decode phần mềm, bắt đầu, hủy, đóng, ngắt | Cần port WebRTC, decoder và input. |
| Screen capture · trang đầu | Mở Magpie hoặc tiếp tục capture thông thường | Magpie là luồng Windows. |
| Screen capture · nguồn | Cửa sổ / màn hình, danh sách mục tiêu, làm mới, cảnh báo desktop/GPU khác | Mac dùng hộp chọn chung và ScreenCaptureKit. Mở từ menu nguồn hoặc `--screen`. Đã nhận khung thật từ màn hình và cửa sổ thử. |
| Screen capture · mở lại nguồn | Nhớ loại nguồn và kiểu vừa khung/lấp đầy. | Mac lưu loại nguồn, Fit/Fill, FPS, con trỏ và bốn lề crop. Khởi động lại với cửa sổ thử đã đóng giữ nguyên các lựa chọn và yêu cầu chọn lại mục tiêu. |
| Screen capture · thiết lập | WGC/DXGI, FPS theo nguồn / 30 / 60 / 120 / 144 / 240, hiện con trỏ | Mac có theo nguồn / 30 / 60 và hiện/ẩn con trỏ qua ScreenCaptureKit. WGC và DXGI chỉ có trên Windows. |
| Screen capture · hiển thị | Crop trái/trên/phải/dưới, crop trực quan bằng kéo, fit/fill, bắt đầu, hủy | Mac dùng editor kéo chung và nhập lề theo pixel. Đã kiểm kích thước sau crop và cắt bỏ dải màu bên trái của cửa sổ mẫu. |

## Bằng chứng và giới hạn

- Windows dùng profile riêng và cùng các hàm mở từ Home. Đã mở hộp tệp, capture, PS5, Sunshine, Xbox, trang thông báo screen, trang target screen, media URL, Playlist và thao tác nhập thư mục. Các điều khiển cần đăng nhập, ghép đôi, driver hãng hoặc phiên đang hoạt động được đối chiếu từ điều kiện hiển thị trong QML. Không gửi lệnh tới máy chơi game hoặc host.
- Smoke trên Mac kiểm hộp nguồn HDMI và PS5, bố cục cửa sổ, cài đặt và xuất PNG/MP4/WAV. Gói Release kiểm xuất 7 định dạng. Các lượt thử URL trước đó dùng bản kiểm thử có bật phát media độc lập. Ghép đôi và thử Remote Play với PS5 thật được hoãn theo yêu cầu.
- Điểm đối chiếu trong source: `qml/Veyra/HomePage.qml`, `DialogHost.qml`, các file `*SourceDialog.qml`, `PlaylistWindow.qml`, `apps/veyra-macos/MacBackend.qml`, `RemoteSession.cpp`, `GameSamples.cpp`, `cmake/VeyraMoonlight.cmake`, `cmake/VeyraXbox.cmake`.
- [Qt 6.8 Screen Capture](https://doc.qt.io/qt-6.8/qscreencapture.html) và [Window Capture](https://doc.qt.io/qt-6.8/qwindowcapture.html) mô tả giới hạn backend.
- Các bản Mac ký phát triển đã nhận hình và mở đường nghe trực tiếp từ UGREEN 25854 ở 1080p30, 1080p50 và 1080p60. Bài đo trong ứng dụng kiểm nhịp callback hình và timestamp đầu vào. Độ lệch ở màn hình và loa cần đo bằng cùng một thiết bị. Xem [cách đo HDMI](MACOS.md#đo-hdmi-capture).
- Hồi quy Windows sau khi thêm Pro Mode có 257 ca Qt Quick đạt, 1 ca bỏ qua. Ứng dụng Windows cũng đã mở trang Pro và Âm thanh bằng profile riêng. Phép thử này chưa dùng card Windows với bản mới nhất.

## Đối chiếu Pro Mode

| Điều khiển Windows | Hiện trạng trên Mac |
|---|---|
| Menu nguồn, xem trực tiếp, chụp khung, xoay, toàn màn hình | Dùng chung `ProPage.qml`. Menu chỉ hiện nguồn backend hỗ trợ. Khi mở lại cấu hình capture từ Pro Mode, ứng dụng giữ trang hiện tại. |
| Tỉ lệ khung hình | Dùng chung bộ chọn trong `ProDisplayPanel.qml`. Mac áp dụng Fit, Fill/Crop và Stretch cho vùng xem HDMI. Các kiểu tỉ lệ khác vẫn thuộc đường hiển thị Windows. |
| Âm lượng, tắt tiếng, đầu ra, nghe trực tiếp | Dùng chung `ProAudioPanel.qml` và `AudioOutputRow.qml`. Công tắc nghe trực tiếp cập nhật profile của card đang phát. |
| Chất lượng, nội suy, màu, HDR nâng cao, theo dõi GPU, node và preset | Chờ backend tương ứng. Ẩn trên Mac cùng ghi hình trực tiếp, replay buffer và virtual camera. |
| Truy cập và phím tắt | Nút Pro trên thanh điều hướng, phím chuyển chế độ và tùy chọn trang mặc định dùng chung với Windows. |

## Việc còn lại

- Đo độ trễ từ nguồn HDMI đến màn hình và độ lệch hình–tiếng ở đầu ra trong một phiên dài. Các lượt đo callback và timestamp chỉ quan sát những gì ứng dụng nhận.
- Xác nhận bằng phép thử độc lập hai lần ngắt callback quanh sự kiện WindowServer đổi chế độ hiển thị. Lượt FFmpeg và Darwin chạy tiếp ở chế độ ổn định không lặp lại khoảng ngắt trên 50 ms.
- Kiểm capture card thật với bản Windows chứa QML mới nhất. Các phép kiểm giao diện dùng profile riêng đã chạy.
- Ghép đôi và thử Remote Play với PS5 thật để sau theo yêu cầu.
- Lượt kiểm HDMI thật của gói Mac mới, gồm ba chế độ tỉ lệ, được gác theo yêu cầu bàn giao. Trong lượt gần nhất, quyền Camera và Microphone đã có nhưng danh sách camera vẫn trống.

## Đối chiếu trang Export

| Điều khiển Windows | Hiện trạng trên Mac | Bằng chứng / phần còn thiếu |
|---|---|---|
| Xuất khung hình, chọn thư mục | Dùng chung nút. Mac cho lưu khung SDR thành PNG hoặc JPEG. Phím tắt chụp nhanh lưu PNG. | Đã so PNG từng pixel với nguồn ảnh. Card UGREEN 25854 xuất JPEG 1920×1080; lần lưu trùng tên báo lỗi và giữ nguyên từng byte. HDR JPEG XR chưa có. |
| Chọn nhiều ảnh, thư mục đích, hủy lô | Dùng chung nút và cách tránh trùng tên. Worker Mac xuất PNG hoặc JPEG. | App đóng gói xuất hai PNG đúng pixel, hủy lô mới, xuất hai JPEG đọc được và bảo toàn tệp trùng tên. Hộp chọn tệp/thư mục chưa thử bằng chuột. |
| Bắt đầu xuất, đóng hoặc giữ nguồn đang xem | Dùng chung công tắc. | Đã thử cả hai giá trị trên Mac; bộ ExportPage trên Windows kiểm cùng công tắc. |
| MP4 / MKV | Mac mã hóa MP4 bằng H.264 hoặc HEVC qua VideoToolbox và AAC, MKV xuất nguyên tệp bằng cách đóng gói lại luồng. Khi cắt đoạn SDR, Mac mã hóa H.264 và FLAC để giữ đúng điểm cắt. Với mẫu GOP dài, đoạn 2–4 giây có đúng 60 khung trong 2 giây. Cắt HDR vẫn chưa hỗ trợ. | MP4 qua giao diện. Đã đọc lại MKV từ CLI bản đóng gói với một luồng H.264 và hai luồng AAC của mẫu. |
| Xuất âm thanh | Mac bổ sung WAV, FLAC và M4A. | WAV qua giao diện. Đã giải mã thông tin luồng FLAC và AAC trong M4A bằng ffprobe sau khi chuyển qua CLI. |
| H.264 / HEVC, độ phân giải, CBR / VBR / CQ, bitrate, preset tăng cường | MP4 dùng chung bộ chọn H.264/HEVC, CBR/VBR/CQ và bitrate 1–300 Mbps. Nguồn hoặc 2K–8K dùng chung kích thước đích. Mac phóng bằng Lanczos và chưa có preset tăng cường của Windows. | Đã xuất đủ sáu tổ hợp trên Mac. Với cùng mẫu và mục tiêu 2 Mbps, bitrate video trung bình đo được từ 2,057 đến 2,085 Mbps ở CBR/VBR. |
| Giữ độ phân giải nguồn khi chiều rộng hoặc chiều cao lẻ | Nếu VideoToolbox cần kích thước chẵn khi mã hóa ở độ phân giải nguồn, Mac thêm tối đa một cột bên phải và một hàng dưới. MKV nguyên tệp vẫn giữ kích thước gốc khi đóng gói lại. | Mẫu 321×181 ra 322×182 ở MP4 H.264, MP4 HEVC và MKV cắt đoạn. Đã bấm Export trong giao diện Mac với Darwin và FFmpeg, giải mã MP4 H.264 kèm AAC và kiểm hàng, cột cuối của hình nguồn. MKV nguyên tệp giữ 321×181. |
| Giữ tất cả / chọn / bỏ track âm thanh và phụ đề | MP4 và MKV dùng cùng điều khiển với PC. Chọn riêng cho từng tệp và từng loại track. Xuất tệp chỉ có tiếng vẫn chọn một đầu vào. | Mac dùng ExportTrackSelection và ExportStreams. Đã kiểm tám tổ hợp bằng ffprobe và xuất qua giao diện với một phụ đề, bỏ toàn bộ tiếng. Cùng bộ kiểm tương thích với Windows. Với PGS, Mac hiển thị cảnh báo trước khi xuất và ghi track bỏ qua trong kết quả. MKV nguyên tệp giữ PGS; MP4 bỏ qua khi giữ tất cả, báo lỗi khi chọn PGS thủ công. Cắt đoạn MP4 và MKV dùng chung logic giới hạn timestamp phụ đề chữ với Windows. MP4 xuất mov_text. MKV đã kiểm giữ nguyên dữ liệu kiểu chữ ASS và font đính kèm bằng SHA-256. Ca 2 giây xác minh phụ đề vắt qua hai đầu được cắt về 0–1 và 1,5–2 giây, giữ layout âm thanh 5.1. Cắt đoạn MKV cũng báo giới hạn phụ đề ảnh. |
| Chuông hoàn tất | Công tắc dùng chung, mặc định bật. Mac dùng âm báo hệ thống. | Đếm tín hiệu khi hoàn tất, tắt chuông và hủy lô trên Mac. |
| Thử lại một mục lỗi | Mac xóa thông báo lỗi, đặt lại tiến độ và giữ đường dẫn kết quả riêng cho từng mục. | Kiểm hai mục cùng nguồn ở bản đóng gói trên Mac. Sau khi đổi lựa chọn phụ đề và thử lại mục lỗi, ffprobe xác nhận MP4 đầu vẫn giữ phụ đề, MP4 thứ hai chỉ có hình và tiếng. |
| Thời lượng từng tệp trong hàng đợi | Mac đọc metadata lần lượt khi thêm tệp và cập nhật theo ID của mục. | Mẫu MKV chưa mở phát hiện 8,023 giây trên Mac, trùng ffprobe sau khi xóa một mục khác. |
| Tạm dừng / tiếp tục xuất | Dùng nút chung với Windows. Mac giữ tiến trình mã hóa và có thể hủy ngay trong lúc dừng. | Đã bấm trên Mac, xác nhận tiến trình dừng, hủy không để lại MP4, xuất lại và tiếp tục đến hết. FFmpeg giải mã được toàn bộ MP4. Bộ kiểm giao diện Export Windows đạt 11/11. |
| Số khung, tiến độ, thời gian còn lại khi xuất MP4 | Dùng dòng trạng thái Export chung. Mac đọc số khung và thời gian do FFmpeg trả về, tính theo độ dài đoạn xuất và thời gian mã hóa thực chạy. | Đã quan sát số khung, tiến độ giữa 0 và 1 và ETA dương khi tiếp tục xuất trên Mac. Windows ExportPage đạt 11/11. |
| Dải ảnh trên timeline | Mac dùng cùng bộ giải mã thumbnail và cùng dải QML với Windows cho tệp cục bộ. | Bản đóng gói đọc mẫu 8 giây, hiển thị ảnh đã giải mã tại 4 mốc. Đã kiểm với backend mặc định và Qt FFmpeg. |
| So sánh tăng cường | Chưa có hành vi tương ứng trong bản Mac. | Cần đối chiếu với đường xử lý hình hiện có. |

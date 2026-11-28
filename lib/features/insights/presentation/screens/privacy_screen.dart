import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../places/data/place_event_uploader.dart';
import '../../../journey/presentation/widgets/gps_reliability_guide.dart';
import '../../../journey/presentation/widgets/keep_screen_on_tile.dart';
import '../../../places/domain/place_event_logger.dart';

Future<void> openPrivacy(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
  );
}

/// Nói rõ dữ liệu nào ở lại trên máy, dữ liệu nào rời khỏi máy và đi đâu; và cho người dùng kiểm soát lịch sử.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const List<(String, List<String>)> sections = <(String, List<String>)>[
    (
      'Ở lại trên máy của bạn',
      <String>[
        'Điểm GPS thô của từng chuyến, nhãn phương tiện bạn chọn, các lần bạn sửa, tóm tắt AI đã lưu.',
        'Ảnh trong ghi chú.',
        'Danh sách địa điểm tải sẵn từ OpenStreetMap: app dùng trực tiếp, không gọi mạng trong vùng đã tải.',
        'Nhận dạng phương tiện, phát hiện điểm dừng và tổng kết đều chạy trên máy.',
        'Hồ sơ sở thích dùng để cá nhân hóa gợi ý và tìm kiếm được tính ngay trên máy từ ghi chú và lịch sử hoạt động '
            '(địa điểm bạn đã xem, lưu, chỉ đường, ghé), không gửi lên máy chủ hay AI. '
            'Xóa được bằng nút "Xóa lịch sử tìm kiếm và hoạt động" bên dưới.',
      ],
    ),
    (
      'Rời khỏi máy, và đến đâu',
      <String>[
        'Ghi chú (không gồm ảnh): gửi tới máy chủ Diago để đồng bộ, khi bạn đăng nhập.',
        'Gợi ý AI: tên, nhóm và khoảng cách của các địa điểm quanh bạn, giờ trong ngày và mức ưa thích '
            'theo nhóm. Không gửi tọa độ. Đi qua máy chủ Diago tới Google Gemini.',
        'Tóm tắt chuyến bằng AI: giờ, thời lượng, phương tiện, quãng đường và tên điểm dừng. '
            'Không gửi tọa độ. Chỉ gửi khi bạn bấm "Viết tóm tắt chuyến đi".',
        'Hoạt động quanh địa điểm (xem, mở, lưu, chỉ đường) và câu bạn tìm kiếm: gửi tới máy chủ Diago kèm '
            'tài khoản của bạn để gợi ý hợp sở thích hơn. Chỉ gửi mã địa điểm và thời điểm, không gửi vị trí của bạn. '
            'Có thể tắt phần câu tìm kiếm và xóa toàn bộ ở mục "Lịch sử sử dụng" bên dưới.',
        'Ảnh địa điểm: tải trực tiếp từ Wikimedia Commons, nên Wikimedia thấy địa chỉ IP của bạn.',
        'Tìm kiếm bằng AI: chỉ khi bạn bấm "Hỏi AI", câu tìm của bạn (không kèm vị trí) được gửi tới máy chủ Diago '
            'và Google Gemini để hiểu ý định. Việc chọn và xếp hạng địa điểm chạy trên máy bạn.',
        'Chỉ đường: tọa độ điểm đi và điểm đến, gửi tới máy chủ định tuyến công cộng của OpenStreetMap (OSRM).',
        'Bản đồ nền: các ô bản đồ tải từ MapTiler, nên nhà cung cấp thấy khu vực bạn xem.',
        'Ngoài vùng địa điểm đã tải sẵn: app hỏi Overpass (OpenStreetMap) quanh vị trí đã làm tròn khoảng 100 m.',
      ],
    ),
    (
      'Bạn kiểm soát',
      <String>[
        'Xóa một hành trình sẽ xóa luôn điểm GPS thô, nhãn, lần sửa và tóm tắt AI của hành trình đó.',
        'Nút chia sẻ dữ liệu chuyến đi chỉ gửi khi bạn xác nhận, và tệp chứa toàn bộ vị trí GPS.',
        'Token đăng nhập lưu trong kho mã hóa của Android. Dữ liệu hành trình trên máy chưa được mã hóa.',
      ],
    ),
    (
      'Nguồn dữ liệu',
      <String>[
        'Địa điểm và bản đồ: © OpenStreetMap contributors, giấy phép ODbL.',
        'Mô hình nhận dạng phương tiện huấn luyện trên bộ dữ liệu GeoLife (Microsoft Research Asia, '
            'dùng cho nghiên cứu phi thương mại).',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Quyền riêng tư và dữ liệu')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          for (final (String title, List<String> items) in sections) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 6),
              child: Text(title, style: text.titleMedium),
            ),
            for (final String item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Padding(
                      padding: EdgeInsets.only(top: 6, right: 8),
                      child: Icon(Icons.circle, size: 6),
                    ),
                    Expanded(child: Text(item)),
                  ],
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 6),
            child: Text('Ghi hành trình', style: text.titleMedium),
          ),
          const KeepScreenOnTile(),
          ListTile(
            key: const ValueKey<String>('privacy_gps_guide'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.gps_fixed),
            title: const Text('Để định vị không bị ngắt khi tắt màn hình'),
            subtitle: const Text('Hướng dẫn đặt pin và tự khởi động (nhất là máy Xiaomi).'),
            onTap: () => showGpsReliabilityGuide(context),
          ),
          const HistoryControls(),
        ],
      ),
    );
  }
}

/// Công tắc lưu nội dung câu tìm kiếm và nút xóa lịch sử. Chỉ hiện khi các dịch vụ đã được đăng ký
/// (không hiện trong test giao diện đơn lẻ).
class HistoryControls extends StatefulWidget {
  const HistoryControls({super.key});

  @override
  State<HistoryControls> createState() => _HistoryControlsState();
}

class _HistoryControlsState extends State<HistoryControls> {
  bool? _upload;

  bool get _available =>
      sl.isRegistered<PlaceEventSettings>() && sl.isRegistered<PlaceEventUploader>();

  Future<void> _setUpload(bool value) async {
    await sl<PlaceEventSettings>().setUploadSearchText(value);
    if (mounted) setState(() => _upload = value);
  }

  Future<void> _clear() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Xóa lịch sử?'),
        content: const Text(
          'Xóa các địa điểm bạn đã xem, lưu, chỉ đường, đã ghé và các câu đã tìm: trên máy chủ, dữ liệu đang chờ gửi '
          'và lịch sử dùng để cá nhân hóa trên máy. '
          'Ghi chú và hành trình của bạn không bị xóa.',
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(
            key: const ValueKey<String>('confirm_clear_history'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final result = await sl<PlaceEventUploader>().clearHistory();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(result.fold(
          (f) => 'Đã xóa dữ liệu trên máy. Chưa xóa được trên máy chủ (${f.message}); hãy thử lại khi có mạng.',
          (_) => 'Đã xóa lịch sử.',
        )),
      ));
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    final TextTheme text = Theme.of(context).textTheme;
    final bool upload = _upload ?? sl<PlaceEventSettings>().uploadSearchText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 6),
          child: Text('Lịch sử sử dụng', style: text.titleMedium),
        ),
        SwitchListTile(
          key: const ValueKey<String>('privacy_upload_search'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Lưu nội dung câu tìm kiếm trên máy chủ'),
          subtitle: const Text(
            'Dùng để gợi ý đúng sở thích của bạn. Tắt thì câu tìm không được lưu hay gửi đi.',
          ),
          value: upload,
          onChanged: _setUpload,
        ),
        ListTile(
          key: const ValueKey<String>('privacy_clear_history'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.delete_outline),
          title: const Text('Xóa lịch sử tìm kiếm và hoạt động'),
          subtitle: const Text(
            'Xóa dữ liệu đã gửi lên máy chủ, dữ liệu đang chờ gửi và lịch sử cá nhân hóa trên máy.',
          ),
          onTap: _clear,
        ),
      ],
    );
  }
}

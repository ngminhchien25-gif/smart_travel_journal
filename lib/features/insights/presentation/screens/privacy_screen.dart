import 'package:flutter/material.dart';

Future<void> openPrivacy(BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));
}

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
          for (final (String title, List<String> items)
              in sections) ...<Widget>[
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
        ],
      ),
    );
  }
}

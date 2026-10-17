import 'package:latlong2/latlong.dart';

import '../../notes/domain/entities/note.dart';
import '../../notes/domain/entities/note_category.dart';
import '../domain/entities/sync_models.dart';

const int maxSyncContentLength = 5000;

String _iso(DateTime t) => t.toUtc().toIso8601String();

String? _clampContent(String? s) {
  if (s == null) return null;
  final List<int> runes = s.runes.toList();
  return runes.length <= maxSyncContentLength
      ? s
      : String.fromCharCodes(runes.take(maxSyncContentLength));
}

Map<String, dynamic> noteToSyncJson(Note n) => <String, dynamic>{
      'id': n.id,
      'category_id': n.category.id,
      'journey_id': n.journeyId,
      'title': n.title,
      'content': n.isDeleted ? null : _clampContent(n.content),
      'rating': n.rating,
      'is_public': n.isPublic,
      'lat': n.position.latitude,
      'lng': n.position.longitude,
      'created_at': _iso(n.createdAt),
      'updated_at': _iso(n.updatedAt),
      'deleted_at': n.isDeleted ? _iso(n.updatedAt) : null,
    };

Note noteFromServerJson(Object? json) {
  if (json is! Map) {
    throw const FormatException('Ghi chú từ máy chủ không hợp lệ');
  }
  try {
    return Note(
      id: json['id'] as String,
      title: json['title'] as String,
      content: json['content'] as String?,
      category: NoteCategory.fromId(json['category_id'] as String),
      rating: json['rating'] as int?,
      isPublic: json['is_public'] as bool,
      position: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      ),
      journeyId: json['journey_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      isSynced: true,
      isDeleted: json['deleted_at'] != null,
    );
  } on TypeError {
    throw const FormatException('Ghi chú từ máy chủ thiếu trường bắt buộc');
  }
}

List<PushResultItem> parsePushResults(dynamic json) {
  final Object? results = json is Map ? json['results'] : null;
  if (results is! List) {
    throw const FormatException('Phản hồi đồng bộ thiếu "results"');
  }
  final List<PushResultItem> out = <PushResultItem>[];
  for (final Object? r in results) {
    if (r is! Map) continue;
    final Object? id = r['id'];
    final PushStatus? status = switch (r['status']) {
      'applied' => PushStatus.applied,
      'stale' => PushStatus.stale,
      'rejected' => PushStatus.rejected,
      _ => null, 
    };
    if (id is! String || status == null) continue;
    final Object? serverNote = r['server_note'];
    out.add(PushResultItem(
      noteId: id,
      status: status,
      serverNote: serverNote == null ? null : noteFromServerJson(serverNote),
    ));
  }
  return out;
}

PullPage parsePullPage(dynamic json) {
  if (json is! Map || json['items'] is! List || json['has_more'] is! bool) {
    throw const FormatException('Phản hồi đồng bộ không hợp lệ');
  }
  final Object? cursor = json['next_cursor'];
  return PullPage(
    items: <Note>[
      for (final Object? i in json['items'] as List<dynamic>) noteFromServerJson(i),
    ],
    nextCursor: cursor is String ? cursor : null,
    hasMore: json['has_more'] as bool,
  );
}
import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import '../../notes/domain/entities/note_category.dart';

class NamedPlace extends Equatable {
  const NamedPlace({
    required this.name,
    required this.position,
    required this.fromNote,
    this.category,
    this.id,
  });

  final String name;
  final LatLng position;
  final bool fromNote;
  final NoteCategory? category;

  /// Mã địa điểm OSM; null với địa điểm lấy từ ghi chú của người dùng.
  final String? id;

  @override
  List<Object?> get props => <Object?>[name, position, fromNote, category, id];
}
class StayNamer {
  StayNamer({
    required Future<List<NamedPlace>> Function() notes,
    required Future<List<NamedPlace>> Function(LatLng center, double radiusM) osm,
    this.noteRadiusM = 50,
    this.osmRadiusM = 60,
  })  : _notes = notes,
        _osm = osm;

  final Future<List<NamedPlace>> Function() _notes;
  final Future<List<NamedPlace>> Function(LatLng center, double radiusM) _osm;
  final double noteRadiusM;
  final double osmRadiusM;

  Future<NamedPlace?> resolve(LatLng position) async {
    final NamedPlace? note =
        _nearest(await _safe(() => _notes()), position, noteRadiusM);
    if (note != null) return note;
    final List<NamedPlace> osm =
        await _safe(() => _osm(position, osmRadiusM + 20));
    return _nearest(osm, position, osmRadiusM);
  }

  Future<List<NamedPlace>> _safe(Future<List<NamedPlace>> Function() f) async {
    try {
      return await f();
    } on Object {
      return const <NamedPlace>[];
    }
  }

  NamedPlace? _nearest(List<NamedPlace> list, LatLng pos, double maxM) {
    NamedPlace? best;
    double bestD = maxM;
    for (final NamedPlace p in list) {
      if (p.name.trim().isEmpty) continue;
      final double d = haversineM(pos, p.position);
      if (d <= bestD) {
        best = p;
        bestD = d;
      }
    }
    return best;
  }
}
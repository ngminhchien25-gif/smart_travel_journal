import 'dart:convert';
import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import '../../notes/domain/entities/note_category.dart';
import 'datasources/place_local_data_source.dart';
import 'models/place_model.dart';

class SeedCoverage extends Equatable {
  const SeedCoverage({required this.center, required this.radiusM});

  final LatLng center;
  final double radiusM;

  bool covers(LatLng origin, double queryRadiusM) =>
      haversineM(center, origin) + queryRadiusM <= radiusM;

  @override
  List<Object?> get props => <Object?>[center, radiusM];
}

abstract interface class PlaceSeedMeta {
  int? version();

  SeedCoverage? coverage();

  Future<void> save(int version, SeedCoverage coverage);
}

class HiveSeedMeta implements PlaceSeedMeta {
  HiveSeedMeta(this._box);

  final Box<int> _box;

  static const String _versionKey = '__seed_v';
  static const String _latKey = '__seed_lat';
  static const String _lonKey = '__seed_lon';
  static const String _radiusKey = '__seed_r';

  @override
  int? version() => _box.get(_versionKey);

  @override
  SeedCoverage? coverage() {
    final int? lat = _box.get(_latKey);
    final int? lon = _box.get(_lonKey);
    final int? r = _box.get(_radiusKey);
    if (lat == null || lon == null || r == null) return null;
    return SeedCoverage(
      center: LatLng(lat / 1e6, lon / 1e6),
      radiusM: r.toDouble(),
    );
  }

  @override
  Future<void> save(int version, SeedCoverage c) => _box.putAll(<String, int>{
    _versionKey: version,
    _latKey: (c.center.latitude * 1e6).round(),
    _lonKey: (c.center.longitude * 1e6).round(),
    _radiusKey: c.radiusM.round(),
  });
}

class SeedData {
  const SeedData({
    required this.version,
    required this.coverage,
    required this.places,
    required this.skipped,
  });

  final int version;
  final SeedCoverage coverage;
  final List<PlaceModel> places;

  final int skipped;
}

const int _maxNameLength = 120;

SeedData parseSeed(String text, int fetchedAtMs) {
  final dynamic json = jsonDecode(text);
  if (json is! Map)
    throw const FormatException('Tệp địa điểm không phải đối tượng JSON');
  final Object? v = json['v'];
  final Object? c = json['center'];
  final Object? r = json['radius_m'];
  final Object? ps = json['places'];
  if (v is! int ||
      c is! List ||
      c.length != 2 ||
      c[0] is! num ||
      c[1] is! num ||
      r is! num ||
      ps is! List) {
    throw const FormatException(
      'Tệp địa điểm thiếu v, center, radius_m hoặc places',
    );
  }

  final Set<String> known = <String>{
    for (final NoteCategory k in NoteCategory.values) k.id,
  };
  final Set<String> seen = <String>{};
  final List<PlaceModel> out = <PlaceModel>[];
  int skipped = 0;
  for (final Object? e in ps) {
    if (e is! List || e.length < 5) {
      skipped++;
      continue;
    }
    final Object? id = e[0], rawName = e[1], cat = e[2], lat = e[3], lon = e[4];
    if (id is! String ||
        id.isEmpty ||
        rawName is! String ||
        cat is! String ||
        lat is! num ||
        lon is! num) {
      skipped++;
      continue;
    }
    final String name = rawName.trim();
    if (name.isEmpty ||
        !known.contains(cat) ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180 ||
        !seen.add(id)) {
      skipped++;
      continue;
    }
    out.add(
      PlaceModel(
        id: id,
        name: name.length > _maxNameLength
            ? name.substring(0, _maxNameLength)
            : name,
        categoryId: cat,
        latitude: lat.toDouble(),
        longitude: lon.toDouble(),
        fetchedAtMs: fetchedAtMs,
      ),
    );
  }
  return SeedData(
    version: v,
    coverage: SeedCoverage(
      center: LatLng((c[0] as num).toDouble(), (c[1] as num).toDouble()),
      radiusM: r.toDouble(),
    ),
    places: out,
    skipped: skipped,
  );
}

enum SeedStatus { seeded, upToDate, missing, invalid }

class PlaceSeedLoader {
  PlaceSeedLoader({
    required Future<String> Function(String path) loadAsset,
    required PlaceLocalDataSource local,
    required PlaceSeedMeta meta,
    this.assetPath = 'assets/places/places_seed.json',
    this.chunkSize = 1500,
    DateTime Function()? clock,
  }) : _loadAsset = loadAsset,
       _local = local,
       _meta = meta,
       _clock = clock ?? DateTime.now;

  final Future<String> Function(String path) _loadAsset;
  final PlaceLocalDataSource _local;
  final PlaceSeedMeta _meta;
  final String assetPath;
  final int chunkSize;
  final DateTime Function() _clock;

  static final RegExp _versionHead = RegExp(r'^\s*\{\s*"v"\s*:\s*(\d+)');

  bool _upToDate(int? version) =>
      version != null && version == _meta.version() && _meta.coverage() != null;

  Future<SeedStatus> ensureSeeded() async {
    final String text;
    try {
      text = await _loadAsset(assetPath);
    } on Object {
      return SeedStatus.missing;
    }

    final RegExpMatch? head = _versionHead.firstMatch(text);
    if (_upToDate(head == null ? null : int.tryParse(head.group(1)!))) {
      return SeedStatus.upToDate;
    }

    final SeedData data;
    try {
      data = parseSeed(text, _clock().toUtc().millisecondsSinceEpoch);
    } on FormatException {
      return SeedStatus.invalid;
    }
    if (_upToDate(data.version)) return SeedStatus.upToDate;

    for (int i = 0; i < data.places.length; i += chunkSize) {
      await _local.upsertAll(
        data.places.sublist(i, math.min(i + chunkSize, data.places.length)),
      );
      await Future<void>.delayed(Duration.zero);
    }
    await _meta.save(data.version, data.coverage);
    return SeedStatus.seeded;
  }
}

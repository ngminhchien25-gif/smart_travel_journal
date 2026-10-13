import 'package:hive/hive.dart';

import '../models/place_model.dart';

abstract class PlaceLocalDataSource {
  Future<void> upsertAll(List<PlaceModel> places);
  List<PlaceModel> all();
  int? areaFetchedAtMs(String areaKey);
  Future<void> markAreaFetched(String areaKey, int atMs);
}

class PlaceLocalDataSourceImpl implements PlaceLocalDataSource {
  PlaceLocalDataSourceImpl({
    required Box<PlaceModel> placesBox,
    required Box<int> areasBox,
  })  : _places = placesBox,
        _areas = areasBox;

  final Box<PlaceModel> _places;
  final Box<int> _areas;

  @override
  Future<void> upsertAll(List<PlaceModel> places) =>
      _places.putAll(<String, PlaceModel>{for (final PlaceModel p in places) p.id: p});

  @override
  List<PlaceModel> all() => _places.values.toList();

  @override
  int? areaFetchedAtMs(String areaKey) => _areas.get(areaKey);

  @override
  Future<void> markAreaFetched(String areaKey, int atMs) =>
      _areas.put(areaKey, atMs);
}
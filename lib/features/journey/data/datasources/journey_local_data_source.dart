import 'package:hive/hive.dart';

import '../models/journey_model.dart';
import '../models/track_point_model.dart';

abstract class JourneyLocalDataSource {
  Future<void> startJourney(JourneyModel journey);
  Future<void> discardActive(String id);
  JourneyModel? getActiveJourney();

  Future<void> appendPoint(TrackPointModel point);
  TrackPointModel? lastPoint();
  List<TrackPointModel> getTrack();

  Future<void> finishJourney(JourneyModel finished);

  JourneyModel? getById(String id);
  List<JourneyModel> getAll();
  Future<void> put(JourneyModel journey);
}

class JourneyLocalDataSourceImpl implements JourneyLocalDataSource {
  JourneyLocalDataSourceImpl({
    required Box<JourneyModel> journeysBox,
    required Box<TrackPointModel> trackBox,
  })  : _journeys = journeysBox,
        _track = trackBox;

  final Box<JourneyModel> _journeys;
  final Box<TrackPointModel> _track;

  String? _activeId;
  bool _activeLoaded = false;
  @override
  Future<void> discardActive(String id) async {
    await _journeys.delete(id);
    _activeId = null;
    _activeLoaded = true;
    await _track.clear();
  }
  @override
  JourneyModel? getActiveJourney() {
    if (!_activeLoaded) {
      for (final JourneyModel j in _journeys.values) {
        if (j.endedAtMs == null && !j.isDeleted) {
          _activeId = j.id;
          break;
        }
      }
      _activeLoaded = true;
    }
    final String? id = _activeId;
    return id == null ? null : _journeys.get(id);
  }

  @override
  Future<void> startJourney(JourneyModel journey) async {
    await _track.clear();
    await _journeys.put(journey.id, journey);
    _activeId = journey.id;
    _activeLoaded = true;
  }

  @override
  Future<void> appendPoint(TrackPointModel point) => _track.add(point);

  @override
  TrackPointModel? lastPoint() =>
      _track.isEmpty ? null : _track.getAt(_track.length - 1);

  @override
  List<TrackPointModel> getTrack() => _track.values.toList();

  @override
  Future<void> finishJourney(JourneyModel finished) async {
    await _journeys.put(finished.id, finished);
    _activeId = null;
    _activeLoaded = true;
    await _track.clear();
  }

  @override
  JourneyModel? getById(String id) => _journeys.get(id);

  @override
  List<JourneyModel> getAll() => _journeys.values.toList();

  @override
  Future<void> put(JourneyModel journey) => _journeys.put(journey.id, journey);
}
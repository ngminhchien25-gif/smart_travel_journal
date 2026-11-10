import 'package:flutter/material.dart';

import '../../domain/radius_filter.dart';
import '../cubit/radius_filter_cubit.dart';

class RadiusFilterBar extends StatelessWidget {
  const RadiusFilterBar({
    super.key,
    required this.state,
    required this.hasPosition,
    required this.noteCount,
    required this.placeCount,
    required this.placesLoading,
    required this.placesError,
    required this.onToggle,
    required this.onRadiusChanged,
    required this.onToggleNotes,
    required this.onTogglePlaces,
    this.onRetryPlaces,
  });

  final RadiusFilterState state;

  final bool hasPosition;

  final int? noteCount;
  final int? placeCount;

  final bool placesLoading;
  final String? placesError;

  final VoidCallback onToggle;
  final ValueChanged<double> onRadiusChanged;
  final VoidCallback onToggleNotes;
  final VoidCallback onTogglePlaces;
  final VoidCallback? onRetryPlaces;

  String _summary() {
    final List<String> parts = <String>[];
    if (state.showNotes && noteCount != null) parts.add('$noteCount ghi chú');
    if (state.showPlaces &&
        placeCount != null &&
        !(placesLoading && placeCount == 0)) {
      parts.add(
        placeCount! > kMaxPlaceMarkers
            ? '$placeCount địa điểm (hiện $kMaxPlaceMarkers gần nhất)'
            : '$placeCount địa điểm',
      );
    }
    return parts.isEmpty
        ? ''
        : '${parts.join(' · ')} trong ${formatRadius(state.radiusM)}';
  }

  @override
  Widget build(BuildContext context) {
    final TextStyle? small = Theme.of(context).textTheme.bodySmall;
    final int index = kRadiusSteps.indexOf(snapRadius(state.radiusM));
    final String summary = _summary();

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.radar, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.enabled
                        ? 'Trong bán kính ${formatRadius(state.radiusM)}'
                        : 'Lọc theo bán kính',
                  ),
                ),
                Switch(
                  key: const ValueKey<String>('radius_switch'),
                  value: state.enabled,
                  onChanged: (_) => onToggle(),
                ),
              ],
            ),
            if (state.enabled) ...<Widget>[
              Wrap(
                spacing: 8,
                children: <Widget>[
                  FilterChip(
                    key: const ValueKey<String>('radius_chip_notes'),
                    label: const Text('Ghi chú'),
                    visualDensity: VisualDensity.compact,
                    selected: state.showNotes,
                    onSelected: (_) => onToggleNotes(),
                  ),
                  FilterChip(
                    key: const ValueKey<String>('radius_chip_places'),
                    label: const Text('Địa điểm'),
                    visualDensity: VisualDensity.compact,
                    selected: state.showPlaces,
                    onSelected: (_) => onTogglePlaces(),
                  ),
                ],
              ),
              if (!hasPosition)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6),
                  child: Text(
                    'Chưa có vị trí của bạn nên chưa lọc được.',
                    style: small,
                  ),
                ),
            ],
            if (state.enabled && hasPosition) ...<Widget>[
              Slider(
                key: const ValueKey<String>('radius_slider'),
                value: index.toDouble(),
                min: 0,
                max: (kRadiusSteps.length - 1).toDouble(),
                divisions: kRadiusSteps.length - 1,
                label: formatRadius(state.radiusM),
                onChanged: (double v) =>
                    onRadiusChanged(kRadiusSteps[v.round()]),
              ),
              if (summary.isNotEmpty)
                Text(
                  summary,
                  key: const ValueKey<String>('radius_count'),
                  style: small,
                ),
              if (state.showPlaces && placesLoading)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    key: const ValueKey<String>('radius_places_loading'),
                    children: <Widget>[
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text('Đang tải địa điểm...', style: small),
                    ],
                  ),
                ),
              if (state.showPlaces && placesError != null)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        placesError!,
                        key: const ValueKey<String>('radius_places_error'),
                        style: small,
                      ),
                    ),
                    if (onRetryPlaces != null)
                      TextButton(
                        key: const ValueKey<String>('radius_places_retry'),
                        onPressed: onRetryPlaces,
                        child: const Text('Thử lại'),
                      ),
                  ],
                ),
              if (state.showPlaces && state.radiusM > 2000)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Địa điểm chỉ được lấy trong 2 km quanh bạn.',
                    key: const ValueKey<String>('radius_places_note'),
                    style: small,
                  ),
                ),
              if (state.showPlaces)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '© OpenStreetMap contributors',
                    key: const ValueKey<String>('radius_osm_credit'),
                    style: small,
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

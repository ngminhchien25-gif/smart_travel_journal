import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'privacy_screen.dart';
import '../../../../core/di/injection_container.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../domain/period_stats.dart';
import '../cubit/weekly_summary_cubit.dart';
import '../cubit/weekly_summary_state.dart';
import '../trip_style.dart';

Future<void> openWeeklySummary(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider<WeeklySummaryCubit>(
        create: (_) => sl<WeeklySummaryCubit>()..load(),
        child: const WeeklySummaryScreen(),
      ),
    ),
  );
}

class WeeklySummaryScreen extends StatelessWidget {
  const WeeklySummaryScreen({super.key});

  static const Map<StatsPeriod, String> _labels = <StatsPeriod, String>{
    StatsPeriod.days7: '7 ngày',
    StatsPeriod.days30: '30 ngày',
    StatsPeriod.all: 'Tất cả',
  };

  static String _day(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng kết hành trình'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('open_privacy'),
            tooltip: 'Quyền riêng tư và dữ liệu',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () => openPrivacy(context),
          ),
        ],
      ),
      body: BlocBuilder<WeeklySummaryCubit, WeeklySummaryState>(
        builder: (BuildContext context, WeeklySummaryState s) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    for (final StatsPeriod p in StatsPeriod.values)
                      ChoiceChip(
                        key: ValueKey<String>('period_${p.name}'),
                        label: Text(_labels[p]!),
                        selected: s.period == p,
                        onSelected: (_) =>
                            context.read<WeeklySummaryCubit>().setPeriod(p),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                ..._body(context, s),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _body(BuildContext context, WeeklySummaryState s) {
    final TextTheme text = Theme.of(context).textTheme;
    switch (s.status) {
      case WeeklySummaryStatus.loading:
        return const <Widget>[
          Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
      case WeeklySummaryStatus.failure:
        return <Widget>[
          Text(s.message ?? 'Không tải được tổng kết.'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => context.read<WeeklySummaryCubit>().load(),
            child: const Text('Thử lại'),
          ),
        ];
      case WeeklySummaryStatus.ready:
        break;
    }

    final PeriodStats st = s.stats;
    final List<Widget> notes = <Widget>[
      if (s.tripsWithoutData > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '${s.tripsWithoutData} chuyến cũ chưa có dữ liệu GPS đầy đủ nên không được tính.',
            key: const ValueKey<String>('weekly_no_data_note'),
            style: text.bodySmall,
          ),
        ),
    ];

    if (st.tripCount == 0) {
      return <Widget>[
        const Text(
          'Chưa có chuyến nào có dữ liệu GPS đầy đủ trong khoảng này.',
          key: ValueKey<String>('weekly_empty'),
        ),
        ...notes,
      ];
    }

    final List<MapEntry<String, double>> modes =
        st.distanceByMode.entries.toList()..sort(
          (MapEntry<String, double> a, MapEntry<String, double> b) =>
              b.value.compareTo(a.value),
        );
    final double maxMode = modes.isEmpty || modes.first.value <= 0
        ? 1
        : modes.first.value;

    final List<MapEntry<DateTime, double>> days =
        st.distanceByDay.entries.toList()..sort(
          (MapEntry<DateTime, double> a, MapEntry<DateTime, double> b) =>
              a.key.compareTo(b.key),
        );
    final List<MapEntry<DateTime, double>> shownDays = days.length > 14
        ? days.sublist(days.length - 14)
        : days;
    final double maxDay = shownDays.isEmpty
        ? 1
        : shownDays
              .map((MapEntry<DateTime, double> e) => e.value)
              .reduce((double a, double b) => a > b ? a : b);

    return <Widget>[
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          _StatTile('Quãng đường', formatDistance(st.totalDistanceM)),
          _StatTile('Di chuyển', formatDuration(st.movingTime)),
          _StatTile('Đứng yên', formatDuration(st.stayTime)),
          _StatTile('Chuyến', '${st.tripCount}'),
        ],
      ),
      const SizedBox(height: 20),
      Text('Theo phương tiện', style: text.titleMedium),
      const SizedBox(height: 8),
      for (final MapEntry<String, double> e in modes)
        _BarRow(
          key: ValueKey<String>('mode_row_${e.key}'),
          leading: Icon(modeIcon(e.key), size: 18, color: modeColor(e.key)),
          label: modeLabel(e.key),
          fraction: e.value / maxMode,
          color: modeColor(e.key),
          value: formatDistance(e.value),
        ),
      const SizedBox(height: 20),
      Text('Theo ngày', style: text.titleMedium),
      const SizedBox(height: 8),
      for (final MapEntry<DateTime, double> e in shownDays)
        _BarRow(
          key: ValueKey<String>('day_row_${_day(e.key)}'),
          label: _day(e.key),
          fraction: e.value / maxDay,
          color: Theme.of(context).colorScheme.primary,
          value: formatDistance(e.value),
        ),
      const SizedBox(height: 20),
      Text('Nơi hay dừng', style: text.titleMedium),
      if (st.places.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Chưa có điểm dừng nào.'),
        ),
      for (int i = 0; i < st.places.take(5).length; i++)
        ListTile(
          key: ValueKey<String>('place_row_$i'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.place_outlined),
          title: Text(
            s.names[st.places[i].center]?.name ?? 'Nơi dừng chưa có tên',
          ),
          subtitle: Text(
            '${st.places[i].visits} lần · ${formatDuration(st.places[i].totalTime)}',
          ),
        ),
      if (st.gapTime > Duration.zero)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Mất tín hiệu GPS ${formatDuration(st.gapTime)} (không tính vào các số trên).',
            key: const ValueKey<String>('weekly_gap_note'),
            style: text.bodySmall,
          ),
        ),
      ...notes,
    ];
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    super.key,
    this.leading,
    required this.label,
    required this.fraction,
    required this.color,
    required this.value,
  });

  final Widget? leading;
  final String label;
  final double fraction;
  final Color color;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Row(
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: 6),
                ],
                Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0).toDouble(),
              color: color,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 72, child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

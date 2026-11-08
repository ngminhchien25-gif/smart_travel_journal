import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../insights/domain/trip_exporter.dart';
import '../../../insights/presentation/screens/weekly_summary_screen.dart';

import '../../../../core/di/injection_container.dart';
import '../../domain/entities/journey.dart';
import '../cubit/journeys_cubit.dart';
import '../cubit/journeys_state.dart';
import '../journey_format.dart';
import 'journey_detail_screen.dart';

Future<void> openJourneyList(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider<JourneysCubit>(
        create: (_) => sl<JourneysCubit>()..load(),
        child: const JourneyListScreen(),
      ),
    ),
  );
}

class JourneyListScreen extends StatelessWidget {
  const JourneyListScreen({super.key});

  Future<void> _confirmDelete(BuildContext context, Journey j) async {
    final JourneysCubit cubit = context.read<JourneysCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Xóa hành trình?'),
        content: Text('"${j.name}" sẽ bị xóa.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final String? error = await cubit.delete(j.id);
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _export(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final result = await sl<TripExporter>().export();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 15),
          content: Text(
            result.fold(
              (f) => f.message,
              (ExportResult r) =>
                  'Đã xuất ${r.tripCount} chuyến (${r.pointCount} điểm)'
                  '${r.skippedCount > 0 ? ', bỏ ${r.skippedCount} chuyến cũ chưa có dữ liệu thô' : ''}.',
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử hành trình'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('open_weekly_summary'),
            tooltip: 'Tổng kết',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => openWeeklySummary(context),
          ),
          IconButton(
            key: const ValueKey<String>('export_trips'),
            tooltip: 'Xuất dữ liệu huấn luyện',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: () => _export(context),
          ),
        ],
      ),
      body: BlocBuilder<JourneysCubit, JourneysState>(
        builder: (BuildContext context, JourneysState s) {
          switch (s.status) {
            case JourneysStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case JourneysStatus.failure:
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(s.errorMessage ?? 'Không tải được hành trình'),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => context.read<JourneysCubit>().load(),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              );
            case JourneysStatus.success:
              if (s.journeys.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Chưa có hành trình nào.\nBấm nút người đi bộ trên bản đồ để bắt đầu ghi.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView.separated(
                itemCount: s.journeys.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (BuildContext context, int i) {
                  final Journey j = s.journeys[i];
                  return ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.directions_walk),
                    ),
                    title: Text(j.name),
                    subtitle: Text(
                      '${formatDateTime(j.startedAt.toLocal())}'
                      ' · ${formatDistance(j.distanceM)}'
                      ' · ${formatDuration(j.duration)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Xóa hành trình',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmDelete(context, j),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => JourneyDetailScreen(journey: j),
                      ),
                    ),
                  );
                },
              );
          }
        },
      ),
    );
  }
}

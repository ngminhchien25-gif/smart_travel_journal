import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection_container.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../places/presentation/cubit/ai_places_cubit.dart';
import '../../../places/presentation/widgets/ai_places_view.dart';
import '../../domain/entities/recommendation.dart';
import '../../domain/entities/recommendation_reason.dart';
import '../cubit/recommendation_cubit.dart';
import '../cubit/recommendation_state.dart';
import '../recommendation_text.dart';

Future<void> showRecommendationSheet(
  BuildContext context, {
  required LatLng origin,
  required void Function(LatLng point) onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<RecommendationCubit>(
          create: (_) => sl<RecommendationCubit>()..load(origin),
        ),
        BlocProvider<AiPlacesCubit>(
          create: (_) => sl<AiPlacesCubit>(param1: origin),
        ),
      ],
      child: SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: <Widget>[
              const TabBar(
                tabs: <Widget>[Tab(text: 'Của bạn'), Tab(text: 'AI')],
              ),
              Expanded(
                child: TabBarView(
                  children: <Widget>[
                    RecommendationSheet(onSelect: onSelect),
                    AiPlacesView(onSelect: onSelect),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class RecommendationSheet extends StatelessWidget {
  const RecommendationSheet({super.key, required this.onSelect});

  final void Function(LatLng point) onSelect;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RecommendationCubit, RecommendationState>(
      builder: (BuildContext context, RecommendationState s) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Gợi ý quanh đây',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: <Widget>[
                  for (final double r in RecommendationCubit.radiusOptions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(radiusLabel(r)),
                        selected: s.radiusM == r,
                        onSelected: (_) =>
                            context.read<RecommendationCubit>().setRadius(r),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _buildBody(context, s)),
          ],
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, RecommendationState s) {
    switch (s.status) {
      case RecommendationStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case RecommendationStatus.failure:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(s.errorMessage ?? 'Không tải được gợi ý'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => context.read<RecommendationCubit>().retry(),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        );
      case RecommendationStatus.success:
        if (s.items.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Chưa có gợi ý quanh đây.\nHãy lưu thêm ghi chú hoặc tăng bán kính.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: s.items.length,
          itemBuilder: (BuildContext context, int i) => _RecommendationCard(
            recommendation: s.items[i],
            onSelect: onSelect,
          ),
        );
    }
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.onSelect,
  });

  final Recommendation recommendation;
  final void Function(LatLng point) onSelect;

  Future<void> _dismiss(BuildContext context) async {
    final RecommendationCubit cubit = context.read<RecommendationCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? error = await cubit.dismiss(recommendation.note.id);
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final Recommendation r = recommendation;
    return Card(
      key: ValueKey<String>('recommendation_${r.note.id}'),
      child: InkWell(
        onTap: () {
          Navigator.of(context).pop();
          onSelect(r.note.position);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(r.note.category.icon, color: r.note.category.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            r.note.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          scorePercent(r.score),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        for (final RecommendationReason reason in r.reasons)
                          Chip(
                            label: Text(
                              reasonText(reason),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                children: <Widget>[
                  IconButton(
                    tooltip: 'Chi tiết điểm',
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _BreakdownDialog(recommendation: r),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bỏ qua gợi ý',
                    icon: const Icon(Icons.close),
                    onPressed: () => _dismiss(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BreakdownDialog extends StatelessWidget {
  const _BreakdownDialog({required this.recommendation});

  final Recommendation recommendation;

  @override
  Widget build(BuildContext context) {
    final ScoreBreakdown b = recommendation.breakdown;
    return AlertDialog(
      title: Text(recommendation.note.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _row('Khoảng cách', b.distance, b.weights.distance),
          _row('Sở thích danh mục', b.category, b.weights.category),
          _row('Đánh giá', b.rating, b.weights.rating),
          _row('Khung giờ', b.time, b.weights.time),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Text('Tổng điểm'),
              Text(scorePercent(recommendation.score)),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
      ],
    );
  }

  Widget _row(String label, double value, double weight) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label),
          Text(weight == 0
              ? 'chưa dùng'
              : '${scorePercent(value)} × ${weightText(weight)}'),
        ],
      ),
    );
  }
}
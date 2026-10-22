import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection_container.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../cubit/ai_places_cubit.dart';
import 'ai_places_view.dart';

Future<void> showAiSuggestionSheet(
  BuildContext context, {
  required LatLng origin,
  required void Function(AiSuggestion place) onSelectPlace,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => BlocProvider<AiPlacesCubit>(
      create: (_) => sl<AiPlacesCubit>(param1: origin),
      child: SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Gợi ý AI quanh đây',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: AiPlacesView(onSelectPlace: onSelectPlace)),
          ],
        ),
      ),
    ),
  );
}
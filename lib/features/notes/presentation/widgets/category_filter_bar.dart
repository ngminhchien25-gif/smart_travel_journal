import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/note_category.dart';
import '../cubit/notes_cubit.dart';
import '../cubit/notes_state.dart';
import '../note_category_style.dart';

class CategoryFilterBar extends StatelessWidget {
  const CategoryFilterBar({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NotesCubit, NotesState>(
      buildWhen: (NotesState p, NotesState c) => p.categoryFilter != c.categoryFilter,
      builder: (BuildContext context, NotesState state) {
        return SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: <Widget>[
              _chip(context, label: 'Tất cả', selected: state.categoryFilter == null,
                  onSelected: () => context.read<NotesCubit>().setCategoryFilter(null)),
              for (final NoteCategory c in NoteCategory.values)
                _chip(context,
                    label: c.label,
                    icon: c.icon,
                    selected: state.categoryFilter == c,
                    onSelected: () => context.read<NotesCubit>().setCategoryFilter(c)),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: icon == null ? null : Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onSelected(),
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/labels.dart';

/// Section tabs plus the genre / year pickers.
///
/// The vocabulary comes from `/catalog/filters`; nothing here is hardcoded, so
/// a genre added upstream shows up without a release.
class FilterBar extends StatelessWidget {
  const FilterBar({
    required this.type,
    required this.filters,
    required this.genreSlug,
    required this.yearSlug,
    required this.onTypeChanged,
    required this.onGenreChanged,
    required this.onYearChanged,
    required this.onClear,
    super.key,
  });

  final ContentType type;
  final ContentTypeFilters? filters;
  final String? genreSlug;
  final String? yearSlug;
  final ValueChanged<ContentType> onTypeChanged;
  final ValueChanged<String?> onGenreChanged;
  final ValueChanged<String?> onYearChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasFilters = genreSlug != null || yearSlug != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: ContentType.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final value = ContentType.values[index];
              return ChoiceChip(
                label: Text(contentTypeLabel(value)),
                selected: value == type,
                onSelected: (_) => onTypeChanged(value),
              );
            },
          ),
        ),
        if (filters != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                _PickerChip(
                  label: 'Жанр',
                  value: filters!.genreBySlug(genreSlug ?? '')?.name,
                  onTap: () => _pickGenre(context),
                  onClear: genreSlug == null
                      ? null
                      : () => onGenreChanged(null),
                ),
                const SizedBox(width: 8),
                _PickerChip(
                  label: 'Рік',
                  value: yearSlug,
                  onTap: () => _pickYear(context),
                  onClear: yearSlug == null ? null : () => onYearChanged(null),
                ),
                const Spacer(),
                if (hasFilters)
                  TextButton(onPressed: onClear, child: const Text('Скинути')),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pickGenre(BuildContext context) async {
    final section = filters;
    if (section == null) return;

    final picked = await _showPicker<Genre>(
      context: context,
      title: 'Жанр',
      options: section.allGenres,
      labelOf: (genre) => genre.name,
      isSelected: (genre) => genre.slug == genreSlug,
    );
    if (picked != null) onGenreChanged(picked.slug);
  }

  Future<void> _pickYear(BuildContext context) async {
    final section = filters;
    if (section == null) return;

    final picked = await _showPicker<YearOption>(
      context: context,
      title: 'Рік',
      options: section.years,
      labelOf: (year) => year.name,
      isSelected: (year) => year.slug == yearSlug,
    );
    if (picked != null) onYearChanged(picked.slug);
  }
}

Future<T?> _showPicker<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required String Function(T option) labelOf,
  required bool Function(T option) isSelected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, controller) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: options.length,
              itemBuilder: (context, index) {
                final option = options[index];
                return ListTile(
                  title: Text(labelOf(option)),
                  trailing: isSelected(option)
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(option),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _PickerChip extends StatelessWidget {
  const _PickerChip({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final active = value != null && value!.isNotEmpty;

    return InputChip(
      avatar: active ? null : const Icon(Icons.expand_more_rounded, size: 18),
      label: Text(active ? value! : label),
      onPressed: onTap,
      backgroundColor: active
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.18)
          : null,
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      onDeleted: onClear,
    );
  }
}

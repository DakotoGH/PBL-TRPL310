import 'package:flutter/material.dart';

class QuickTagStrip extends StatelessWidget {
  final String heading;
  final List<String> tags;
  final Set<String> selectedTags;
  final ValueChanged<String> onTagTap;

  const QuickTagStrip({
    super.key,
    required this.heading,
    required this.tags,
    required this.onTagTap,
    this.selectedTags = const {},
  });

  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF68768C);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Text(
            heading,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tags.length,
            separatorBuilder: (_, _) => const SizedBox(width: 7),
            itemBuilder: (context, index) {
              final tag = tags[index];
              final selected = selectedTags.contains(tag);
              return FilterChip(
                label: Text(tag),
                selected: selected,
                onSelected: (_) => onTagTap(tag),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: Colors.white,
                selectedColor: Colors.black,
                side: BorderSide(
                  color: selected ? Colors.black : const Color(0xFFE1E6EF),
                ),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              );
            },
          ),
        ),
      ],
    );
  }
}

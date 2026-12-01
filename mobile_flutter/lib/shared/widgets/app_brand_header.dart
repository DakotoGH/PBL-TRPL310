import 'package:flutter/material.dart';

class AppBrandHeader extends StatelessWidget {
  final String sectionLabel;
  final VoidCallback? onProfileTap;

  const AppBrandHeader({
    super.key,
    required this.sectionLabel,
    this.onProfileTap,
  });

  static const _navy = Color(0xFF17243A);
  static const _gold = Color(0xFF976900);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Text(
            'V',
            style: TextStyle(
              color: Color(0xFFFFC928),
              fontSize: 23,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'V-EduMatch',
              style: TextStyle(
                color: _navy,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sectionLabel,
              style: const TextStyle(
                color: _gold,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const Spacer(),
        if (onProfileTap != null)
          IconButton(
            tooltip: 'Profil',
            onPressed: onProfileTap,
            style: IconButton.styleFrom(fixedSize: const Size(44, 44)),
            icon: const Icon(
              Icons.account_circle_rounded,
              color: _navy,
              size: 25,
            ),
          )
        else
          const SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.account_circle_rounded, color: _navy, size: 25),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

/// Small dark pill over a photo saying what it shows ("Soyunma odası").
class PhotoLabelChip extends StatelessWidget {
  const PhotoLabelChip({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: const Color(0xCC0E0F0C), borderRadius: BorderRadius.circular(999)),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: const Color(0xFFF7F7F3), fontWeight: FontWeight.w600),
      ),
    );
  }
}

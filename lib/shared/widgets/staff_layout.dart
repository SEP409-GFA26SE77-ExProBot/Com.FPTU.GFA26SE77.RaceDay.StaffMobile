import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class StaffContent extends StatelessWidget {
  final List<Widget> children;
  final ScrollPhysics? physics;
  final ScrollController? controller;

  const StaffContent({
    super.key,
    required this.children,
    this.physics,
    this.controller,
  });

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(
        controller: controller,
        physics: physics,
        padding: const EdgeInsets.all(16),
        children: children,
      ),
    ),
  );
}

class StaffHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const StaffHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.textPrimary,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFF263348),
            foregroundColor: const Color(0xFFFFAB85),
            child: Icon(icon, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle case final detail?) ...[
                  const SizedBox(height: 5),
                  Text(
                    detail,
                    style: const TextStyle(color: Color(0xFFCBD5E1)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class StaffSection extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  const StaffSection({super.key, this.title, required this.children});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final heading?) ...[
            Text(
              heading,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
          ],
          ...children,
        ],
      ),
    ),
  );
}

class StaffTag extends StatelessWidget {
  final String text;
  final Color color;

  const StaffTag(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    ),
  );
}

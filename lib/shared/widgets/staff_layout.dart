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
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 22, color: AppColors.primaryDark),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle case final detail?) ...[
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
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
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
          ],
          ...children,
        ],
      ),
    ),
  );
}

/// Actions pinned under the content, in reach however far it is scrolled.
class StaffActionBar extends StatelessWidget {
  final List<Widget> children;

  const StaffActionBar({super.key, required this.children});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 688),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// A category marker, always paired with a text label.
class StaffDot extends StatelessWidget {
  final Color color;

  const StaffDot(this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class StaffTag extends StatelessWidget {
  final String text;
  final Color color;

  const StaffTag(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.tint(color),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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

/// BIB as the number plate worn by the athlete: dark digits on white with an
/// orange frame, readable at a glance and not mistaken for a button.
class StaffBib extends StatelessWidget {
  final String bib;
  final bool large;

  const StaffBib(this.bib, {super.key, this.large = false});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(8);
    if (bib.isEmpty) {
      return Container(
        padding: large
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 18)
            : null,
        decoration: large
            ? BoxDecoration(
                border: Border.all(color: AppColors.border, width: 2),
                borderRadius: radius,
              )
            : null,
        child: const Text(
          'Chưa có BIB',
          style: TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: radius),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: AppColors.primary, width: 2),
        borderRadius: radius,
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (large)
              Container(
                color: AppColors.primaryDark,
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: const Text(
                  'BIB',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: large ? 12 : 8,
                vertical: 4,
              ),
              child: Text(
                bib,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: large ? 30 : 18,
                  height: 1.15,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../theme/listenvision_theme.dart';

class ProductPage extends StatelessWidget {
  const ProductPage({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: ProductScrollView(child: child),
  );
}

class ProductScrollView extends StatelessWidget {
  const ProductScrollView({
    super.key,
    required this.child,
    this.controller,
    this.padding = const EdgeInsets.fromLTRB(
      Space.xl,
      Space.xl,
      Space.xl,
      Space.xxl,
    ),
  });

  final Widget child;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: padding,
      controller: controller,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: child,
        ),
      ),
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

class ProductSection extends StatelessWidget {
  const ProductSection({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(title),
        const SizedBox(height: Space.sm),
        Card(child: child),
      ],
    ),
  );
}

class ProductNavigationRow extends StatelessWidget {
  const ProductNavigationRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 64,
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class ProductStatus extends StatelessWidget {
  const ProductStatus({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'System state: $title. $description',
    excludeSemantics: true,
    liveRegion: true,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            Icon(icon, color: ListenVisionColors.secondaryText),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: Space.xs),
                  Text(
                    description,
                    style: const TextStyle(
                      color: ListenVisionColors.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ListenVisionMark extends StatelessWidget {
  const ListenVisionMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: ListenVisionColors.navy,
        borderRadius: ListenVisionTheme.radius,
      ),
      child: Padding(
        padding: EdgeInsets.all(size * .125),
        child: CustomPaint(
          size: Size.square(size * .75),
          painter: const _SoundWavePainter(),
        ),
      ),
    ),
  );
}

class _SoundWavePainter extends CustomPainter {
  const _SoundWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 48;
    canvas.save();
    canvas.scale(scale);
    final eye = Path()
      ..moveTo(3, 24)
      ..quadraticBezierTo(24, 2, 45, 24)
      ..quadraticBezierTo(24, 46, 3, 24)
      ..close();
    canvas.drawPath(
      eye,
      Paint()
        ..color = ListenVisionColors.outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
    final wave = Path()
      ..moveTo(9, 25)
      ..lineTo(12, 25)
      ..cubicTo(16, 25, 17, 13, 21, 13)
      ..cubicTo(26, 13, 27, 35, 32, 35)
      ..cubicTo(36, 35, 36, 23, 40, 23)
      ..lineTo(39, 23);
    canvas.drawPath(
      wave,
      Paint()
        ..color = ListenVisionColors.amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoundWavePainter oldDelegate) => false;
}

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
    // Person walking with a cane, with sound arcs. Drawn on a 150-unit grid.
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 150 * .92);
    canvas.translate(-70, -72);
    final white = Paint()
      ..color = ListenVisionColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(
      const Offset(60, 36),
      10,
      Paint()..color = ListenVisionColors.text,
    );
    canvas.drawPath(
      Path()
        ..moveTo(60, 50)
        ..lineTo(68, 84)
        ..lineTo(56, 118)
        ..moveTo(68, 84)
        ..lineTo(84, 116)
        ..moveTo(63, 58)
        ..lineTo(88, 72),
      white,
    );
    final amber = Paint()
      ..color = ListenVisionColors.amber
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      const Offset(88, 72),
      const Offset(112, 122),
      amber..strokeWidth = 6,
    );
    canvas.drawPath(
      Path()
        ..moveTo(78, 28)
        ..arcToPoint(const Offset(78, 46), radius: const Radius.circular(16)),
      amber..strokeWidth = 5,
    );
    canvas.drawPath(
      Path()
        ..moveTo(88, 20)
        ..arcToPoint(const Offset(88, 54), radius: const Radius.circular(28)),
      Paint()
        ..color = ListenVisionColors.amber.withValues(alpha: .6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoundWavePainter oldDelegate) => false;
}

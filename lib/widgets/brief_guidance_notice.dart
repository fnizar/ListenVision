import 'dart:async';
import 'package:flutter/material.dart';
import '../models/guidance_decision.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'navigation_overlay.dart';

/// A short presentation cue. This timer never approves or suppresses speech.
class BriefGuidanceNotice extends StatefulWidget {
  final GuidanceDecision? decision;
  const BriefGuidanceNotice({super.key, required this.decision});
  @override
  State<BriefGuidanceNotice> createState() => _BriefGuidanceNoticeState();
}

class _BriefGuidanceNoticeState extends State<BriefGuidanceNotice> {
  Timer? _timer;
  String? _summary;
  bool _visible = false;

  void _update() {
    final observation = widget.decision?.observation;
    String? summary;
    if (NavigationOverlayStyle.highlights(observation)) {
      final category = observation!.category!;
      summary =
          '${category[0].toUpperCase()}${category.substring(1)} '
          '${PositionUtils.toReadableText(observation.position)}';
      if (observation.proximity != ProximityLevel.unknown) {
        final proximity = ProximityUtils.toReadableText(observation.proximity);
        summary += '\n${proximity[0].toUpperCase()}${proximity.substring(1)}';
      }
    }
    // Repeated frames and numeric-distance jitter cannot extend the cue.
    if (summary == _summary) return;
    _timer?.cancel();
    _summary = summary;
    _visible = summary != null;
    if (_visible) {
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _visible = false);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(covariant BriefGuidanceNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_visible
      ? const SizedBox.shrink()
      : Semantics(
          // AudioGuidanceService owns announcements; this cue remains readable
          // by TalkBack without automatically repeating the spoken warning.
          container: true,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: Colors.black87,
            child: Text(
              _summary!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
}

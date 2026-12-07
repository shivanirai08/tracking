import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:train_tracking/src/ui/app_copy.dart';

class StatusSheet extends StatelessWidget {
  final String state;
  final String updatedAgo;
  final String nextStation;
  final String nextDistance;
  final String nextEta;
  final String speed;
  final String delay;
  final String origin;
  final String dest;
  final double progress;
  final int stops;
  final String? serviceLabel;
  final bool hindi;
  final bool liveData;
  final VoidCallback? onShowRoute;

  const StatusSheet({
    super.key,
    required this.state,
    required this.updatedAgo,
    required this.nextStation,
    required this.nextDistance,
    required this.nextEta,
    required this.speed,
    required this.delay,
    required this.origin,
    required this.dest,
    required this.progress,
    this.stops = 5,
    this.serviceLabel,
    this.hindi = false,
    this.liveData = false,
    this.onShowRoute,
  });

  static const green = Color(0xFF14773A);
  static const ink = Color(0xFF19261F);
  static const grey = Color(0xFF606F66);
  static const slate = Color(0xFF36433B);
  static const brown = Color(0xFF6E4017);

  static TextStyle font(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = ink,
    double spacing = 0,
  }) => GoogleFonts.plusJakartaSans(
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: spacing,
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x29000000), blurRadius: 18, offset: Offset(0, 4)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LiveDot(live: liveData),
              const SizedBox(width: 9),
              Text(state, style: font(13.5)),
              const Spacer(),
              const Icon(Icons.sync, size: 15, color: slate),
              const SizedBox(width: 5),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: hindi ? 'अपडेट ' : 'Updated ',
                      style: font(11.5, weight: FontWeight.w400, color: grey),
                    ),
                    TextSpan(
                      text: updatedAgo,
                      style: font(11.5, weight: FontWeight.w500, color: slate),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (serviceLabel != null) ...[
            const SizedBox(height: 9),
            Text(serviceLabel!, maxLines: 1, overflow: TextOverflow.ellipsis, style: font(12, weight: FontWeight.w600, color: green)),
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 40,
                child: _labeled(
                  AppCopy(hindi).etaHeading(liveData),
                  Text(nextStation, maxLines: 1, style: font(17.5, weight: FontWeight.w400)),
                  detail: ' · $nextDistance · $nextEta',
                ),
              ),
              Expanded(
                flex: 21,
                child: _labeled(
                  hindi ? 'गति' : 'SPEED',
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '~$speed',
                          style: font(18, weight: FontWeight.w500),
                        ),
                        TextSpan(
                          text: ' km/h',
                          style: font(10, weight: FontWeight.w400, color: grey),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 17,
                child: _labeled(
                  AppCopy(hindi).delayHeading(liveData),
                  Text(
                    delay,
                    maxLines: 1,
                    style: font(17.5, weight: FontWeight.w500, color: brown),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ProgressRail(origin: origin, dest: dest, progress: progress, stops: stops),
          if (onShowRoute != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onShowRoute,
                icon: const Icon(Icons.route_rounded, size: 16),
                label: Text(hindi ? 'रूट और स्टेशन' : 'Route & stations'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _labeled(String label, Widget value, {String? detail}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: font(10, weight: FontWeight.w500, color: grey, spacing: 0.6),
            children: [
              if (detail != null)
                TextSpan(
                  text: detail,
                  style: font(10, weight: FontWeight.w500, color: slate),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 23,
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
        ),
      ],
    );
  }
}

class _LiveDot extends StatelessWidget {
  final bool live;
  const _LiveDot({required this.live});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(color: live ? const Color(0xFFD5EBDC) : const Color(0xFFE7E9EA), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: live ? StatusSheet.green : StatusSheet.grey, shape: BoxShape.circle),
      ),
    );
  }
}

class _ProgressRail extends StatelessWidget {
  final String origin;
  final String dest;
  final double progress;
  final int stops;
  const _ProgressRail({
    required this.origin,
    required this.dest,
    required this.progress,
    required this.stops,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(color: StatusSheet.green, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(origin, style: StatusSheet.font(11.5, weight: FontWeight.w400)),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 14,
            child: CustomPaint(painter: _RailPainter(progress.clamp(0, 1), stops)),
          ),
        ),
        const SizedBox(width: 8),
        Text(dest, style: StatusSheet.font(11.5, weight: FontWeight.w400)),
        const SizedBox(width: 7),
        const Icon(Icons.radio_button_checked, size: 15, color: StatusSheet.ink),
      ],
    );
  }
}

class _RailPainter extends CustomPainter {
  final double progress;
  final int stops;
  _RailPainter(this.progress, this.stops);

  @override
  void paint(Canvas canvas, Size size) {
    const green = StatusSheet.green;
    final y = size.height / 2;
    final filledX = size.width * progress;
    canvas.drawLine(
      Offset(filledX, y),
      Offset(size.width, y),
      Paint()
        ..color = const Color(0xFFE1E4E7)
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(0, y),
      Offset(filledX, y),
      Paint()
        ..color = green
        ..strokeWidth = 2,
    );

    for (var i = 0; i < stops; i++) {
      final x = size.width * (i + 1) / (stops + 1);
      final ringColor = x <= filledX ? green : const Color(0xFFC3C8CC);
      canvas.drawCircle(Offset(x, y), 2.6, Paint()..color = Colors.white);
      canvas.drawCircle(
        Offset(x, y),
        2.6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = ringColor,
      );
    }
    final head = Offset(filledX, y);
    canvas.drawCircle(head, 7.5, Paint()..color = const Color(0x3314773A));
    canvas.drawCircle(head, 6, Paint()..color = Colors.white);
    canvas.drawCircle(head, 4.4, Paint()..color = green);
  }

  @override
  bool shouldRepaint(_RailPainter old) => old.progress != progress || old.stops != stops;
}

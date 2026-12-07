import 'package:flutter/material.dart';

import 'package:train_tracking/src/ui/widgets/status_sheet.dart';
import 'package:train_tracking/src/ui/app_copy.dart';

class StationLabel extends StatelessWidget {
  final String name;
  const StationLabel(this.name, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
          child: Text(
            name,
            style: StatusSheet.font(11, weight: FontWeight.w700, color: StatusSheet.ink),
          ),
        ),
        CustomPaint(size: const Size(10, 6), painter: _TailPainter()),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_TailPainter old) => false;
}

class InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const InfoChip({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
        decoration: BoxDecoration(
          color: const Color(0xE6202124),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color(0xFF7CD39A)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: StatusSheet.font(12, weight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FollowButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool hindi;
  const FollowButton({super.key, required this.onTap, this.hindi = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 18, 9),
        decoration: BoxDecoration(
          color: const Color(0xFF1C5A33),
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.navigation, size: 15, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              AppCopy(hindi).followTrain,
              style: StatusSheet.font(13, weight: FontWeight.w600, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class CoachPin extends StatelessWidget {
  final String letter;
  const CoachPin({super.key, required this.letter});

  static const width = 22.0;
  static const height = 46.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Column(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: const Color(0xFF26302A),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.0),
              boxShadow: const [
                BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2)),
              ],
            ),
            alignment: Alignment.center,
            // Bengali fonts reserve room above the matra for vowel signs: nudge to optical centre.
            child: Transform.translate(
              offset: const Offset(0, 1.4),
              child: Text(
                letter,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Expanded(child: Container(width: 1.2, color: Colors.white)),
        ],
      ),
    );
  }
}

class StationDot extends StatelessWidget {
  const StationDot({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF1F6B33), width: 3),
      ),
    );
  }
}

class PositionDot extends StatelessWidget {
  const PositionDot({super.key});

  static const size = 18.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF1A73E8),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
      ),
    );
  }
}

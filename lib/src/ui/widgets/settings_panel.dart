import 'package:flutter/material.dart';

import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/ui/app_copy.dart';
import 'package:train_tracking/src/ui/widgets/status_sheet.dart';

class SettingsPanel extends StatelessWidget {
  final Drive drive;
  final ValueChanged<Drive> onDrive;
  final double speedFactor;
  final double minSpeedFactor, maxSpeedFactor;
  final double baseTopKmh;
  final ValueChanged<double> onSpeedFactor;
  final bool coachKAtFront;
  final ValueChanged<bool> onCoachKAtFront;
  final double gapUnits;
  final double minGapUnits, maxGapUnits;
  final ValueChanged<double> onGapUnits;
  final bool stationNames, coachPin;
  final bool hindi;
  final ValueChanged<bool> onStationNames, onCoachPin;

  const SettingsPanel({
    super.key,
    required this.drive,
    required this.onDrive,
    required this.speedFactor,
    required this.minSpeedFactor,
    required this.maxSpeedFactor,
    required this.baseTopKmh,
    required this.onSpeedFactor,
    required this.coachKAtFront,
    required this.onCoachKAtFront,
    required this.gapUnits,
    required this.minGapUnits,
    required this.maxGapUnits,
    required this.onGapUnits,
    required this.stationNames,
    required this.onStationNames,
    required this.coachPin,
    required this.onCoachPin,
    this.hindi = false,
  });

  static const _font = StatusSheet.font;
  static const _green = StatusSheet.green;
  static const _gapStep = 0.05;

  @override
  Widget build(BuildContext context) {
    final demo = drive == Drive.demo;
    final copy = AppCopy(hindi);
    return Drawer(
      width: 304,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(copy.settings, style: _font(20, weight: FontWeight.w600)),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: StatusSheet.slate),
                ),
              ],
            ),
            _section(copy.dataSource),
            _sourceTile(
              Drive.demo,
              Icons.play_circle_outline_rounded,
              copy.demoSimulation,
              '${copy.station('New Delhi')} → ${copy.station('Agra Cantt')}',
            ),
            const SizedBox(height: 8),
            _sourceTile(Drive.gps, Icons.gps_fixed_rounded, copy.liveGps, copy.thisPhone),
            _section(copy.demoSpeed),
            Opacity(
              opacity: demo ? 1 : 0.4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${_x(speedFactor)}×', style: _font(17, weight: FontWeight.w600)),
                      const Spacer(),
                      Text(
                        '${copy.topSpeed} ${(baseTopKmh * speedFactor).round()} km/h',
                        style: _font(12, weight: FontWeight.w400, color: StatusSheet.grey),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _stepButton(
                        Icons.remove_rounded,
                        demo ? () => onSpeedFactor(speedFactor - 0.25) : null,
                      ),
                      Expanded(
                        child: Slider(
                          value: speedFactor.clamp(minSpeedFactor, maxSpeedFactor),
                          min: minSpeedFactor,
                          max: maxSpeedFactor,
                          divisions: ((maxSpeedFactor - minSpeedFactor) / 0.25).round(),
                          activeColor: _green,
                          onChanged: demo ? onSpeedFactor : null,
                        ),
                      ),
                      _stepButton(
                        Icons.add_rounded,
                        demo ? () => onSpeedFactor(speedFactor + 0.25) : null,
                      ),
                    ],
                  ),
                  if (!demo)
                    Text(
                      copy.realSpeedHint,
                      style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
                    ),
                ],
              ),
            ),
            _section(copy.coachPosition),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.first_page_rounded),
                    label: Text(copy.firstCoach),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.last_page_rounded),
                    label: Text(copy.lastCoach),
                  ),
                ],
                selected: {coachKAtFront},
                showSelectedIcon: false,
                onSelectionChanged: (v) => onCoachKAtFront(v.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: const Color(0xFFE8F3EC),
                  selectedForegroundColor: _green,
                  foregroundColor: StatusSheet.slate,
                  textStyle: _font(13.5),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              coachKAtFront
                  ? '${copy.firstCoach}, ${copy.firstCoachHint}'
                  : '${copy.lastCoach}, ${copy.lastCoachHint}',
              style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
            ),
            _section(copy.coachGap),
            Text('${gapUnits.toStringAsFixed(2)} units', style: _font(17, weight: FontWeight.w600)),
            Row(
              children: [
                _stepButton(Icons.remove_rounded, () => onGapUnits(gapUnits - _gapStep)),
                Expanded(
                  child: Slider(
                    value: gapUnits.clamp(minGapUnits, maxGapUnits),
                    min: minGapUnits,
                    max: maxGapUnits,
                    divisions: ((maxGapUnits - minGapUnits) / _gapStep).round(),
                    activeColor: _green,
                    onChanged: onGapUnits,
                  ),
                ),
                _stepButton(Icons.add_rounded, () => onGapUnits(gapUnits + _gapStep)),
              ],
            ),
            Text(
              copy.gapDescription,
              style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
            ),
            _section(copy.map),
            _switch(Icons.label_outline_rounded, copy.stationNames, stationNames, onStationNames),
            _switch(Icons.push_pin_outlined, copy.coachPin, coachPin, onCoachPin),
          ],
        ),
      ),
    );
  }

  static String _x(double f) =>
      f == f.roundToDouble() ? f.toStringAsFixed(1) : f.toStringAsFixed(2);

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(title, style: _font(10.5, color: StatusSheet.grey, spacing: 0.6)),
  );

  Widget _sourceTile(Drive d, IconData icon, String title, String subtitle) {
    final selected = drive == d;
    return Material(
      color: selected ? const Color(0xFFE8F3EC) : const Color(0xFFF4F5F6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onDrive(d),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: selected ? _green : StatusSheet.slate),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _font(14.5)),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? _green : const Color(0xFFC3C8CC),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepButton(IconData icon, VoidCallback? onTap) => IconButton.filledTonal(
    onPressed: onTap,
    icon: Icon(icon, size: 18),
    visualDensity: VisualDensity.compact,
  );

  Widget _switch(IconData icon, String title, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, color: StatusSheet.slate),
        title: Text(title, style: _font(14, weight: FontWeight.w400)),
        value: value,
        activeThumbColor: Colors.white,
        activeTrackColor: _green,
        onChanged: onChanged,
      );
}

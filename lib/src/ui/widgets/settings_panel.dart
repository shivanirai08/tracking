import 'package:flutter/material.dart';

import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/ui/widgets/status_sheet.dart';

class SettingsPanel extends StatelessWidget {
  final Drive drive;
  final ValueChanged<Drive> onDrive;
  final double speedFactor;
  final double minSpeedFactor, maxSpeedFactor;
  final double baseTopKmh;
  final ValueChanged<double> onSpeedFactor;
  final bool firstCoachAtFront;
  final ValueChanged<bool> onFirstCoachAtFront;
  final double gapUnits;
  final double minGapUnits, maxGapUnits;
  final ValueChanged<double> onGapUnits;
  final bool stationNames, coachPin;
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
    required this.firstCoachAtFront,
    required this.onFirstCoachAtFront,
    required this.gapUnits,
    required this.minGapUnits,
    required this.maxGapUnits,
    required this.onGapUnits,
    required this.stationNames,
    required this.onStationNames,
    required this.coachPin,
    required this.onCoachPin,
  });

  static const _font = StatusSheet.font;
  static const _green = StatusSheet.green;
  static const _gapStep = 0.05;

  @override
  Widget build(BuildContext context) {
    final demo = drive == Drive.demo;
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
                  child: Text('Settings', style: _font(20, weight: FontWeight.w600)),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: StatusSheet.slate),
                ),
              ],
            ),
            _section('DATA SOURCE'),
            _sourceTile(
              Drive.demo,
              Icons.play_circle_outline_rounded,
              'Demo simulation',
              'New Delhi → Agra Cantt',
            ),
            const SizedBox(height: 8),
            _sourceTile(Drive.gps, Icons.gps_fixed_rounded, 'Live GPS', 'This phone\'s location'),
            _section('DEMO SPEED'),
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
                        'top ${(baseTopKmh * speedFactor).round()} km/h',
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
                      'Live GPS uses the real speed.',
                      style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
                    ),
                ],
              ),
            ),
            _section('COACH A1 POSITION'),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.first_page_rounded),
                    label: Text('First coach'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.last_page_rounded),
                    label: Text('Last coach'),
                  ),
                ],
                selected: {firstCoachAtFront},
                showSelectedIcon: false,
                onSelectionChanged: (v) => onFirstCoachAtFront(v.first),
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
              firstCoachAtFront
                  ? 'First coach, right behind the locomotive.'
                  : 'Last coach, at the end of the train.',
              style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
            ),
            _section('COACH GAP'),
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
              'Space between vehicles; a vehicle is 4 units long.',
              style: _font(11.5, weight: FontWeight.w400, color: StatusSheet.grey),
            ),
            _section('MAP'),
            _switch(Icons.label_outline_rounded, 'Station names', stationNames, onStationNames),
            _switch(Icons.push_pin_outlined, 'Coach pin (A1)', coachPin, onCoachPin),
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

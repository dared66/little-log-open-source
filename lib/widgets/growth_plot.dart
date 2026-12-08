import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import '../design.dart';
import '../services/growth_reference.dart';
import 'measurement_field.dart';

const _bands = [
  (3, -1.880794),
  (15, -1.036433),
  (50, 0.0),
  (85, 1.036433),
  (97, 1.880794),
];

class GrowthPlot extends StatelessWidget {
  const GrowthPlot({
    super.key,
    required this.reference,
    required this.sex,
    required this.metric,
    required this.unit,
    required this.visits,
    required this.selectedId,
    required this.trend,
    required this.corrected,
    required this.onSelected,
  });
  final WhoGrowthReference reference;
  final String sex, unit;
  final GrowthMetric metric;
  final List<GrowthVisit> visits;
  final String? selectedId;
  final bool trend, corrected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = logPalette(context);
    final last = visits.last.day!;
    final end = [
      28,
      91,
      183,
      365,
      WhoGrowthReference.lastDay,
    ].firstWhere((n) => n >= last);
    final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
    final painter = _GrowthPainter(
      reference: reference,
      sex: sex,
      metric: metric,
      unit: unit,
      visits: visits,
      selectedId: selectedId,
      trend: trend,
      end: end,
      ink: activityAccent('growth', context: context),
      muted: palette.secondary,
      paper: palette.surface,
      axisStyle: Theme.of(context).textTheme.labelSmall!,
      scale: scale.clamp(1.0, 1.6),
    );
    return Column(
      children: [
        SizedBox(
          height: 188 * painter.scale,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = Size(box.maxWidth, box.maxHeight);
              return Semantics(
                image: true,
                label:
                    '${metric.label} by ${corrected ? 'corrected age' : 'age since birth'}. '
                    '${visits.length} measurements. Values are listed below.',
                child: GestureDetector(
                  onTapUp: (tap) {
                    final points = painter.points(size);
                    var nearest = 0;
                    for (var i = 1; i < points.length; i++) {
                      if ((tap.localPosition - points[i]).distanceSquared <
                          (tap.localPosition - points[nearest])
                              .distanceSquared) {
                        nearest = i;
                      }
                    }
                    onSelected(visits[nearest].record.id);
                  },
                  child: CustomPaint(painter: painter, size: size),
                ),
              );
            },
          ),
        ),
        Text(
          '${corrected ? 'Corrected age' : 'Age since birth'} (${end <= 91 ? 'weeks' : 'months'})',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _GrowthPainter extends CustomPainter {
  _GrowthPainter({
    required this.reference,
    required this.sex,
    required this.metric,
    required this.unit,
    required this.visits,
    required this.selectedId,
    required this.trend,
    required this.end,
    required this.ink,
    required this.muted,
    required this.paper,
    required this.axisStyle,
    required this.scale,
  });
  final WhoGrowthReference reference;
  final GrowthMetric metric;
  final String sex, unit;
  final List<GrowthVisit> visits;
  final String? selectedId;
  final bool trend;
  final int end;
  final Color ink, muted, paper;
  final TextStyle axisStyle;
  final double scale;

  double curve(int day, (int, double) band) => trend
      ? band.$1.toDouble()
      : measurementFromBase(
          reference.at(sex, metric, day).valueAt(band.$2),
          unit,
        );

  double value(GrowthVisit visit) => trend
      ? reference.at(sex, metric, visit.day!).percentile(visit.value)
      : measurementFromBase(visit.value, unit);

  // Include every visit and the full extent of the reference curves, including
  // the small early drop in weight during the first days of life.
  late final (double, double, double) bounds = _bounds();
  (double, double, double) _bounds() {
    if (trend) return (0, 100, 25);
    double low = double.infinity, high = 0;
    for (var day = 0; day <= end; day++) {
      low = math.min(low, curve(day, _bands.first));
      high = math.max(high, curve(day, _bands.last));
    }
    for (final visit in visits) {
      low = math.min(low, value(visit));
      high = math.max(high, value(visit));
    }
    final raw = (high - low) / 4;
    final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step =
        [
          1,
          2,
          2.5,
          5,
          10,
        ].firstWhere((s) => s * power >= raw, orElse: () => 10) *
        power;
    return ((low / step).floor() * step, (high / step).ceil() * step, step);
  }

  Rect area(Size s) => Rect.fromLTRB(
    34 * scale,
    13 * scale,
    s.width - 34 * scale,
    s.height - 25 * scale,
  );
  Offset point(Rect r, int day, double v) => Offset(
    r.left + day / end * r.width,
    r.bottom - (v - bounds.$1) / (bounds.$2 - bounds.$1) * r.height,
  );
  List<Offset> points(Size s) => [
    for (final v in visits) point(area(s), v.day!, value(v)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final r = area(size);
    if (r.width <= 0 || r.height <= 0) return;
    void label(String s, Offset p, {double anchor = 0}) {
      final text = TextPainter(
        text: TextSpan(
          text: s,
          style: axisStyle.copyWith(fontSize: 10 * scale, color: muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, p - Offset(text.width * anchor, text.height / 2));
      text.dispose();
    }

    final guide = Paint()..color = muted.withValues(alpha: .22);
    final tickCount = ((bounds.$2 - bounds.$1) / bounds.$3).round();
    for (var i = 0; i <= tickCount; i++) {
      final v = bounds.$1 + bounds.$3 * i;
      final y = point(r, 0, v).dy;
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y), guide);
      final tick = v.abs() >= 10000
          ? v.toStringAsExponential(0)
          : NumberFormat('0.##').format(v);
      label(tick, Offset(r.left - 5, y), anchor: 1);
    }
    final weeks = end <= 91,
        ticks = weeks
            ? (end == 28 ? [0, 1, 2, 3, 4] : [0, 4, 8, 12])
            : (end == 183
                  ? [0, 2, 4, 6]
                  : end == 365
                  ? [0, 3, 6, 9, 12]
                  : [0, 6, 12, 18, 24]);
    for (final t in ticks) {
      final d = (t * (weeks ? 7 : 30.4375)).round().clamp(0, end);
      label('$t', Offset(point(r, d, 0).dx, r.bottom + 12 * scale), anchor: .5);
    }
    for (final band in _bands) {
      final path = Path();
      for (var d = 0; d <= end; d++) {
        final p = point(r, d, curve(d, band));
        if (d == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band.$1 == 50 ? 1.4 : .8
        ..color = muted.withValues(alpha: band.$1 == 50 ? 0.8 : 0.55);
      canvas.drawPath(path, line);
    }
    // Space labels even when early-age curves converge at this scale.
    var previousY = r.top - 12 * scale;
    for (final band in _bands.reversed) {
      final y = point(r, end, curve(end, band)).dy;
      final labelY = math.max(previousY + 12 * scale, y);
      label('${band.$1}', Offset(r.right + 4, labelY));
      previousY = labelY;
    }
    final coords = points(size);
    final line = Paint()
      ..color = ink
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(coords, false), line);
    for (var i = 0; i < coords.length; i++) {
      if (visits[i].record.id != selectedId) {
        canvas.drawCircle(coords[i], 3.6, Paint()..color = ink);
      }
    }
    final index = visits.indexWhere((v) => v.record.id == selectedId);
    if (index >= 0) {
      canvas.drawCircle(coords[index], 6.8, Paint()..color = ink);
      canvas.drawCircle(coords[index], 5, Paint()..color = paper);
      canvas.drawCircle(coords[index], 3.3, Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_GrowthPainter old) => true;
}

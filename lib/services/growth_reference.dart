import 'dart:math' as math;
import 'package:flutter/services.dart';
import '../models.dart';
import '../widgets/measurement_field.dart' show measurementToBase;

enum GrowthMetric {
  weight('Weight', 'kg', 'lb'),
  length('Length', 'cm', 'in'),
  head('Head circumference', 'cm', 'in');

  const GrowthMetric(this.label, this.metricUnit, this.imperialUnit);
  final String label, metricUnit, imperialUnit;
}

class GrowthLms {
  const GrowthLms(this.l, this.m, this.s);
  final double l, m, s;

  double valueAt(double z) =>
      l == 0 ? m * math.exp(s * z) : m * math.pow(1 + l * s * z, 1 / l);

  double percentile(double value) {
    final z = l == 0
        ? math.log(value / m) / s
        : (math.pow(value / m, l) - 1) / (l * s);
    // Standard normal CDF (Abramowitz & Stegun 26.2.17).
    final t = 1 / (1 + .2316419 * z.abs());
    final tail =
        math.exp(-z * z / 2) /
        math.sqrt(2 * math.pi) *
        t *
        (.319381530 +
            t *
                (-.356563782 +
                    t * (1.781477937 + t * (-1.821255978 + t * 1.330274429))));
    return 100 * (z < 0 ? tail : 1 - tail);
  }
}

class WhoGrowthReference {
  WhoGrowthReference._(this._rows);
  final List<List<GrowthLms>> _rows;
  static const lastDay = 730;
  static Future<WhoGrowthReference>? _cached;
  static Future<WhoGrowthReference> load() => _cached ??= rootBundle
      .loadString('assets/growth/who_lms.csv')
      .then(parse)
      .onError((Object error, StackTrace trace) {
        _cached = null;
        Error.throwWithStackTrace(error, trace);
      });

  static WhoGrowthReference parse(String csv) {
    final rows = <List<GrowthLms>>[];
    for (final line in csv.trim().split('\n').skip(1)) {
      final parts = line.split(',');
      final offset = rows.length;
      if (parts.length != 11 ||
          int.parse(parts[0]) != offset ~/ (lastDay + 1) + 1 ||
          int.parse(parts[1]) != offset % (lastDay + 1)) {
        throw const FormatException('Invalid WHO reference table');
      }
      rows.add([
        for (var i = 2; i < 11; i += 3)
          GrowthLms(
            double.parse(parts[i]),
            double.parse(parts[i + 1]),
            double.parse(parts[i + 2]),
          ),
      ]);
    }
    if (rows.length != 2 * (lastDay + 1)) {
      throw const FormatException('Incomplete WHO reference table');
    }
    return WhoGrowthReference._(rows);
  }

  GrowthLms at(String sex, GrowthMetric metric, int day) {
    if (sex != 'MALE' && sex != 'FEMALE') throw ArgumentError.value(sex);
    RangeError.checkValueInInterval(day, 0, lastDay, 'day');
    return _rows[(sex == 'FEMALE' ? lastDay + 1 : 0) + day][metric.index];
  }
}

String rankLabel(double rank) {
  if (rank < 1) return '<1st';
  if (rank > 99) return '>99th';
  final n = rank.round();
  final suffix = n % 100 >= 11 && n % 100 <= 13
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

DateTime _calendarDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Each point uses the local calendar day displayed in Little Log history.
int? whoAgeDay(DateTime birth, DateTime at, int correction) {
  final date = _calendarDate(at.toLocal()), born = _calendarDate(birth);
  final secondBirthday = DateTime.utc(born.year + 2, born.month, born.day);
  if (!date.isBefore(secondBirthday)) return null;
  final day = date.difference(born).inDays - correction;
  return day >= 0 && day <= WhoGrowthReference.lastDay ? day : null;
}

class GrowthVisit {
  const GrowthVisit(this.record, this.value, this.day);
  final Feeding record;
  final double value;
  final int? day;
}

List<GrowthVisit> growthVisits(
  Iterable<Feeding> records,
  String familyId,
  GrowthMetric metric,
  DateTime? birth,
  int? correction,
) {
  final visits = <GrowthVisit>[];
  for (final r in records) {
    if (r.deleted ||
        r.familyId != familyId ||
        r.method != 'growth' ||
        r.details['measurement'] != metric.label) {
      continue;
    }
    final value = r.details['value'], unit = r.details['unit'];
    if (value is! num ||
        !value.isFinite ||
        value <= 0 ||
        (unit != metric.metricUnit && unit != metric.imperialUnit)) {
      continue;
    }
    final base = measurementToBase(value.toDouble(), unit as String);
    if (!base.isFinite || base <= 0) continue;
    visits.add(
      GrowthVisit(
        r,
        base,
        birth == null || correction == null
            ? null
            : whoAgeDay(birth, r.at, correction),
      ),
    );
  }
  visits.sort((a, b) {
    final byDate = a.record.at.compareTo(b.record.at);
    return byDate != 0 ? byDate : a.record.id.compareTo(b.record.id);
  });
  return visits;
}

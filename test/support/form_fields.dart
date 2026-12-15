import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_log/widgets/measurement_field.dart';

/// A measurement's label can move above its input at larger text sizes.
Finder labeledFormField(String label) {
  final measurement = find.widgetWithText(MeasurementField, label);
  if (measurement.evaluate().isNotEmpty) {
    return find.descendant(
      of: measurement,
      matching: find.byType(TextFormField),
    );
  }
  return find.widgetWithText(TextFormField, label);
}

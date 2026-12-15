import '../design.dart';
import 'package:flutter/material.dart';
import 'toggle_pill.dart';

/// Converts through an exact base quantity so repeated unit switches do not
/// accumulate the rounding used to display the number.
double measurementToBase(double value, String unit) => switch (unit) {
  'lb' => value / 2.2046226218,
  'in' => value * 2.54,
  '°F' => (value - 32) * 5 / 9,
  _ => value,
};

double measurementFromBase(double value, String unit) => switch (unit) {
  'lb' => value * 2.2046226218,
  'in' => value / 2.54,
  '°F' => value * 9 / 5 + 32,
  _ => value,
};

class MeasurementField extends StatefulWidget {
  const MeasurementField({
    super.key,
    required this.label,
    required this.units,
    required this.initialUnit,
    required this.onChanged,
    this.initialValue,
    this.enabled = true,
    this.optional = false,
    this.visitMeasurement = false,
  });
  final String label, initialUnit;
  final List<String> units;
  final double? initialValue;
  final bool enabled, optional, visitMeasurement;
  final void Function(double? value, String unit) onChanged;

  @override
  State<MeasurementField> createState() => _MeasurementFieldState();
}

class _MeasurementFieldState extends State<MeasurementField> {
  final input = TextEditingController();
  final field = GlobalKey<FormFieldState<String>>();
  late String unit;
  double? base;

  @override
  void initState() {
    super.initState();
    unit = widget.initialUnit;
    base = widget.initialValue == null
        ? null
        : measurementToBase(widget.initialValue!, unit);
    if (widget.initialValue != null) input.text = '${widget.initialValue}';
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void edit(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    base = value == null ? null : measurementToBase(value, unit);
    widget.onChanged(value, unit);
  }

  void choose(String next) {
    if (unit == next) return;
    setState(() {
      unit = next;
      if (base != null && base!.isFinite) {
        input.text = measurementFromBase(
          base!,
          unit,
        ).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
      }
    });
    field.currentState?.didChange(input.text);
    widget.onChanged(
      base == null ? null : measurementFromBase(base!, unit),
      unit,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget amount({Widget? units, bool externalLabel = false}) => TextFormField(
      key: field,
      controller: input,
      enabled: widget.enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: externalLabel ? null : '${widget.label} ($unit)',
        suffixIcon: units,
        suffixIconConstraints: const BoxConstraints(minHeight: 48),
        helperText: widget.optional && !widget.visitMeasurement
            ? 'Optional'
            : null,
        errorMaxLines: 3,
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: edit,
      validator: (_) {
        if (input.text.trim().isEmpty) {
          return widget.optional ? null : 'Enter ${widget.label} ($unit)';
        }
        final value = base == null ? null : measurementFromBase(base!, unit);
        if (value == null || !value.isFinite || value <= 0) {
          return 'Enter a positive number';
        }
        return null;
      },
    );
    final pill = TogglePill<String>(
      options: widget.units,
      value: unit,
      label: (unit) => unit,
      semanticLabel: (unit) => '${widget.label}: $unit',
      optionKey: (unit) => ValueKey('${widget.label}-unit-$unit'),
      onChanged: widget.enabled ? choose : null,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: LogSpacing.field),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final theme = Theme.of(context);
          // Size a whole visit for its longest label so switching units or
          // focusing one row doesn't move the controls in the other rows.
          final labelWidth = TextPainter.computeWidth(
            text: TextSpan(
              text: widget.visitMeasurement
                  ? 'Head circumference (cm)'
                  : '${widget.label} ($unit)',
              style: theme.textTheme.bodyLarge!.copyWith(
                fontWeight: MediaQuery.boldTextOf(context)
                    ? FontWeight.bold
                    : null,
              ),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
            maxLines: 1,
          ).ceilToDouble();
          // The outlined field keeps a gap on both sides of the label.
          final padding =
              theme.inputDecorationTheme.contentPadding?.horizontal ?? 32;
          final fieldWidth = labelWidth + padding + 8;
          final separateLabel =
              constraints.maxWidth < 280 ||
              scaler.scale(14) > 21 ||
              constraints.maxWidth < fieldWidth;
          // Two 40-point choices, pill border and padding, plus the inset.
          final stackUnits = constraints.maxWidth < fieldWidth + 88;
          if (separateLabel || stackUnits) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (separateLabel) ...[
                  FieldLabel('${widget.label} ($unit)'),
                  Semantics(
                    label: '${widget.label} ($unit)',
                    child: amount(externalLabel: true),
                  ),
                ] else
                  amount(),
                const SizedBox(height: LogSpacing.content),
                pill,
              ],
            );
          }
          return amount(
            units: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: pill,
              ),
            ),
          );
        },
      ),
    );
  }
}

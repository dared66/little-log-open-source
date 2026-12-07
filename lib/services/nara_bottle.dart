import 'import_issue.dart';

/// Nara can export a bottle total independently of its optional breakdown.
/// The full source fields stay in provenance even when the split is unknown.
({double amount, Map<String, Object?> details}) naraBottle({
  double? total,
  double? milk,
  double? formula,
  required bool milkOnly,
  required bool formulaOnly,
  String? formulaName,
}) {
  final hasParts = milk != null || formula != null;
  final sum = (milk ?? 0.0) + (formula ?? 0.0);
  // Keep the exact representation of previously importable rows for retries.
  final matchesTotal = total == null || (total - sum).abs() <= 0.00001;
  final amount = hasParts && matchesTotal ? sum : total;
  if (amount == null || !amount.isFinite || amount <= 0 || amount > 2000) {
    throw const NaraEntryExcluded(
      'Bottle needs a volume above 0 and at most 2000 mL.',
    );
  }
  final details = <String, Object?>{};
  if (hasParts &&
      matchesTotal &&
      !(milkOnly && (formula ?? 0) > 0 || formulaOnly && (milk ?? 0) > 0)) {
    details.addAll({'breastMilkMl': milk ?? 0.0, 'formulaMl': formula ?? 0.0});
  } else if (!hasParts && (milkOnly || formulaOnly)) {
    details.addAll({
      'breastMilkMl': milkOnly ? amount : 0.0,
      'formulaMl': formulaOnly ? amount : 0.0,
    });
  }
  if (details.isNotEmpty &&
      formulaName != null &&
      formulaName.isNotEmpty &&
      formulaName.length <= 500) {
    details['formulaName'] = formulaName;
  }
  return (amount: amount, details: details);
}

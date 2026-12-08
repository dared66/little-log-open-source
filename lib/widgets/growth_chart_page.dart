import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controller.dart';
import '../design.dart';
import '../services/growth_reference.dart';
import 'growth_plot.dart';
import 'measurement_field.dart';
import 'profile_page.dart';

class GrowthChartButton extends StatelessWidget {
  const GrowthChartButton({super.key, required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      icon: const Icon(Icons.show_chart),
      label: const Text('Growth chart'),
      onPressed: controller.family == null
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GrowthChartPage(controller: controller),
              ),
            ),
    ),
  );
}

class GrowthChartPage extends StatefulWidget {
  const GrowthChartPage({super.key, required this.controller});
  final AppController controller;
  @override
  State<GrowthChartPage> createState() => _GrowthChartPageState();
}

class _GrowthChartPageState extends State<GrowthChartPage> {
  late final familyId = widget.controller.family!.id;
  late Future<(WhoGrowthReference, int?)> settings = load();
  GrowthMetric metric = GrowthMetric.weight;
  bool trend = false;
  String? selectedId;
  String? saveError;

  Future<(WhoGrowthReference, int?)> load() async => (
    await WhoGrowthReference.load(),
    await widget.controller.repository.growthCorrectionDays(familyId),
  );

  Future<void> chooseTiming(int? previous) async {
    final days = await showDialog<int>(
      context: context,
      builder: (_) => _BirthTimingDialog(initial: previous),
    );
    if (days == null || !mounted || widget.controller.family?.id != familyId) {
      return;
    }
    try {
      await widget.controller.repository.saveGrowthCorrectionDays(
        familyId,
        days,
      );
      if (mounted) {
        setState(() {
          settings = load();
          saveError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => saveError = AppController.friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: logPageAppBar(context, 'Growth chart'),
    body: LogPageFrame(
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          if (c.family?.id != familyId) {
            return const Center(child: Text('The selected baby has changed.'));
          }
          return FutureBuilder(
            future: settings,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() => settings = load()),
                    child: const Text('Reload growth chart'),
                  ),
                );
              }
              if (snapshot.connectionState != ConnectionState.done ||
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final (reference, correction) = snapshot.data!;
              final profile = c.babyProfile, name = c.family!.babyName;
              final birth = DateTime.tryParse(
                profile['birthDate']?.toString() ?? '',
              );
              final sex = profile['gender'];
              final hasSex = sex == 'FEMALE' || sex == 'MALE';
              final ready = birth != null && hasSex && correction != null;
              final visits = growthVisits(
                c.feeds,
                familyId,
                metric,
                birth,
                correction,
              );
              final plotted = visits
                  .where((v) => ready && v.day != null)
                  .toList();
              final selected =
                  visits.where((v) => v.record.id == selectedId).firstOrNull ??
                  plotted.lastOrNull ??
                  visits.lastOrNull;
              final unit = metric == GrowthMetric.weight
                  ? c.weightUnit
                  : c.lengthUnit;
              final number = NumberFormat(
                metric == GrowthMetric.weight ? '0.##' : '0.#',
              );
              String amount(GrowthVisit v) =>
                  '${number.format(measurementFromBase(v.value, unit))} $unit';
              String? rank(GrowthVisit v) => ready && v.day != null
                  ? rankLabel(
                      reference
                          .at(sex as String, metric, v.day!)
                          .percentile(v.value),
                    )
                  : null;
              final title = Theme.of(context).textTheme;
              final accent = activityAccent('growth', context: context);
              final muted = logPalette(context).secondary;
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                itemCount: visits.length + 1,
                itemBuilder: (context, index) {
                  if (index > 0) {
                    final v = visits[visits.length - index],
                        percentile = rank(v);
                    return ListTile(
                      key: ValueKey(v.record.id),
                      selected: v.record.id == selected?.record.id,
                      selectedTileColor: logPalette(context).actionTint,
                      title: Text(amount(v)),
                      subtitle: Text(
                        DateFormat.yMMMd().add_jm().format(
                          v.record.at.toLocal(),
                        ),
                      ),
                      trailing: percentile == null ? null : Text(percentile),
                      onTap: () => setState(() => selectedId = v.record.id),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          name,
                          if (hasSex)
                            'WHO ${sex == 'FEMALE' ? 'girls' : 'boys'}',
                        ].join(' · '),
                        style: title.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final m in GrowthMetric.values)
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text(
                                m == GrowthMetric.head ? 'Head circ.' : m.label,
                              ),
                              tooltip: m.label,
                              selected: metric == m,
                              onSelected: (_) => setState(() {
                                metric = m;
                                selectedId = null;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (birth == null || !hasSex) ...[
                        Text(
                          'Add a birth date and a female or male chart reference in the baby profile to see percentiles.',
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => ProfilePage(controller: c),
                            ),
                          ),
                          child: const Text('Edit baby profile'),
                        ),
                      ] else ...[
                        if (correction == null)
                          const Text(
                            'Choose birth timing to show WHO percentiles.',
                          ),
                        TextButton.icon(
                          icon: const Icon(Icons.tune, size: 18),
                          onPressed: () => chooseTiming(correction),
                          label: Text(
                            correction == null
                                ? 'Set birth timing'
                                : correction == 0
                                ? 'Birth timing · 37 weeks or later'
                                : 'Birth timing · ${(280 - correction) ~/ 7}w ${(280 - correction) % 7}d',
                          ),
                        ),
                      ],
                      if (saveError != null) Text(saveError!),
                      if (plotted.isNotEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DateFormat.yMMMd().format(
                                    selected!.record.at.toLocal(),
                                  ),
                                  style: title.bodySmall,
                                ),
                                Wrap(
                                  spacing: 12,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      amount(selected),
                                      style: title.headlineMedium,
                                    ),
                                    if (rank(selected) case final p?)
                                      Text(
                                        '$p percentile',
                                        style: TextStyle(color: accent),
                                      ),
                                  ],
                                ),
                                if (selected.day == null)
                                  const Text(
                                    'Outside the WHO chart age range.',
                                  ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    for (final mode in [false, true])
                                      ChoiceChip(
                                        showCheckmark: false,
                                        selected: trend == mode,
                                        label: Text(
                                          mode
                                              ? 'Percentile trend'
                                              : 'Measurement',
                                        ),
                                        onSelected: (_) =>
                                            setState(() => trend = mode),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  trend
                                      ? 'Percentile'
                                      : '${metric.label} ($unit)',
                                  style: title.bodySmall,
                                ),
                                GrowthPlot(
                                  reference: reference,
                                  sex: sex as String,
                                  metric: metric,
                                  unit: unit,
                                  visits: plotted,
                                  selectedId: selected.record.id,
                                  trend: trend,
                                  corrected: correction! > 0,
                                  onSelected: (id) =>
                                      setState(() => selectedId = id),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 4,
                                  children: [
                                    _Legend(
                                      color: accent,
                                      label: name,
                                      dot: true,
                                    ),
                                    _Legend(
                                      color: muted,
                                      label: 'WHO percentiles',
                                      dot: false,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (ready && visits.any((v) => v.day == null))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            correction > 0
                                ? 'WHO percentiles cover visits from the due date until the second birthday, using corrected age.'
                                : 'WHO percentiles cover visits from birth until the second birthday.',
                          ),
                        ),
                      const SizedBox(height: 12),
                      Text('Measurements', style: title.titleMedium),
                      if (visits.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'No ${metric.label.toLowerCase()} measurements yet.',
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, required this.dot});
  final Color color;
  final String label;
  final bool dot;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        dot ? Icons.circle : Icons.horizontal_rule,
        size: dot ? 9 : 18,
        color: color,
      ),
      const SizedBox(width: 5),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}

class _BirthTimingDialog extends StatefulWidget {
  const _BirthTimingDialog({this.initial});
  final int? initial;
  @override
  State<_BirthTimingDialog> createState() => _BirthTimingDialogState();
}

class _BirthTimingDialogState extends State<_BirthTimingDialog> {
  late bool? preterm = widget.initial == null ? null : widget.initial! > 0;
  late int? weeks = preterm == true ? (280 - widget.initial!) ~/ 7 : null;
  late int days = preterm == true ? (280 - widget.initial!) % 7 : 0;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Birth timing'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Saved for this baby on this device.'),
        const SizedBox(height: 12),
        for (final early in [false, true])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              preterm == early
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            selected: preterm == early,
            title: Text(early ? 'Before 37 weeks' : '37 weeks or later'),
            onTap: () => setState(() => preterm = early),
          ),
        if (preterm == true) ...[
          DropdownButtonFormField<int>(
            decoration: const InputDecoration(labelText: 'Weeks at birth'),
            initialValue: weeks,
            items: [
              for (var w = 20; w <= 36; w++)
                DropdownMenuItem(value: w, child: Text('$w')),
            ],
            onChanged: (v) => setState(() => weeks = v),
          ),
          DropdownButtonFormField<int>(
            decoration: const InputDecoration(labelText: 'Additional days'),
            initialValue: days,
            items: [
              for (var d = 0; d < 7; d++)
                DropdownMenuItem(value: d, child: Text('$d')),
            ],
            onChanged: (v) => setState(() => days = v!),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: preterm == null || (preterm == true && weeks == null)
            ? null
            : () => Navigator.pop(
                context,
                preterm == true ? 280 - weeks! * 7 - days : 0,
              ),
        child: const Text('Save'),
      ),
    ],
  );
}

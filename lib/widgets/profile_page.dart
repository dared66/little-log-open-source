import '../design.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controller.dart';
import '../models.dart' show minPretermCorrectionDays, maxPretermCorrectionDays;

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.controller});
  final AppController controller;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final String familyId, babyName;
  DateTime? birthDate, dueDate;
  late final int originalCorrection;
  String? gender;
  TimeOfDay? nightStart, nightEnd;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    familyId = widget.controller.family!.id;
    babyName = widget.controller.family!.babyName;
    final p = widget.controller.babyProfile;
    birthDate = DateTime.tryParse(p['birthDate'] as String? ?? '');
    originalCorrection = widget.controller.growthCorrectionDays;
    if (originalCorrection > 0 && birthDate != null) {
      dueDate = DateUtils.addDaysToDate(birthDate!, originalCorrection);
    }
    gender = p['gender'] as String?;
    TimeOfDay? time(Object? v) {
      if (v is! String) return null;
      final x = v.split(':');
      return TimeOfDay(hour: int.parse(x[0]), minute: int.parse(x[1]));
    }

    nightStart = time(p['nightStart']);
    nightEnd = time(p['nightEnd']);
  }

  Future<void> pickDueDate() async {
    final birth = birthDate!;
    final first = DateUtils.addDaysToDate(birth, minPretermCorrectionDays);
    final last = DateUtils.addDaysToDate(birth, maxPretermCorrectionDays);
    final old = dueDate;
    final date = await showDatePicker(
      context: context,
      helpText: 'Estimated due date',
      initialEntryMode: DatePickerEntryMode.input,
      initialDate: old != null && !old.isBefore(first) && !old.isAfter(last)
          ? old
          : null,
      firstDate: first,
      lastDate: last,
    );
    if (date != null && mounted) setState(() => dueDate = date);
  }

  int correctionDays() {
    if (dueDate == null || birthDate == null) return 0;
    DateTime calendarDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final days = calendarDate(
      dueDate!,
    ).difference(calendarDate(birthDate!)).inDays;
    if (days < minPretermCorrectionDays || days > maxPretermCorrectionDays) {
      throw const FormatException(
        'Check the due date after changing the birth date.',
      );
    }
    return days;
  }

  String clock(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: logPageAppBar(context, '$babyName’s profile'),
    body: LogPageFrame(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Birth date'),
            subtitle: Text(
              birthDate == null
                  ? 'Not recorded'
                  : DateFormat.yMMMd().format(birthDate!),
            ),
            trailing: const Icon(Icons.calendar_today),
            onTap: saving
                ? null
                : () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: birthDate ?? DateTime.now(),
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                    );
                    if (date != null && mounted) {
                      setState(() => birthDate = date);
                    }
                  },
          ),
          if (birthDate != null)
            Text(
              'Age: ${DateTime.now().difference(birthDate!).inDays ~/ 7} weeks, ${DateTime.now().difference(birthDate!).inDays % 7} days',
            ),
          if (birthDate != null)
            dueDate == null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: saving ? null : pickDueDate,
                      child: const Text('Born prematurely? Add due date'),
                    ),
                  )
                : ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Due date · ${DateFormat.yMMMd().format(dueDate!)}',
                    ),
                    subtitle: const Text(
                      'Used for corrected age on this device.',
                    ),
                    onTap: saving ? null : pickDueDate,
                    trailing: IconButton(
                      tooltip: 'Remove due date',
                      icon: const Icon(Icons.close),
                      onPressed: saving
                          ? null
                          : () => setState(() => dueDate = null),
                    ),
                  ),
          const SizedBox(height: LogSpacing.section),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: gender ?? 'UNSPECIFIED',
            decoration: const InputDecoration(labelText: 'Sex (optional)'),
            items: const [
              DropdownMenuItem(
                value: 'UNSPECIFIED',
                child: Text('Not recorded'),
              ),
              DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
              DropdownMenuItem(value: 'MALE', child: Text('Male')),
              DropdownMenuItem(value: 'OTHER', child: Text('Other')),
            ],
            onChanged: saving ? null : (v) => setState(() => gender = v),
          ),
          const SizedBox(height: LogSpacing.section),
          const SectionHeading(title: 'Night hours'),
          for (final start in [true, false])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(start ? 'Night begins' : 'Night ends'),
              subtitle: Text(
                (start ? nightStart : nightEnd)?.format(context) ??
                    'Not recorded',
              ),
              onTap: saving
                  ? null
                  : () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime:
                            (start ? nightStart : nightEnd) ??
                            const TimeOfDay(hour: 19, minute: 0),
                      );
                      if (t != null && mounted) {
                        setState(() {
                          if (start) {
                            nightStart = t;
                          } else {
                            nightEnd = t;
                          }
                        });
                      }
                    },
            ),
          const SizedBox(height: LogSpacing.section),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    setState(() {
                      saving = true;
                      error = null;
                    });
                    try {
                      final correction = correctionDays();
                      await widget.controller.saveBabyProfile(
                        {
                          if (birthDate != null)
                            'birthDate': DateFormat(
                              'yyyy-MM-dd',
                            ).format(birthDate!),
                          'gender': ?gender,
                          if (nightStart != null)
                            'nightStart': clock(nightStart!),
                          if (nightEnd != null) 'nightEnd': clock(nightEnd!),
                        },
                        familyId,
                        correctionDays: correction != originalCorrection
                            ? correction
                            : null,
                      );
                      if (context.mounted) Navigator.pop(context);
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          saving = false;
                          error = AppController.friendlyError(e);
                        });
                      }
                    }
                  },
            child: Text(saving ? 'Saving…' : 'Save profile'),
          ),
          if (error != null) Text(error!),
        ],
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;
import 'package:little_log/controller.dart';
import 'package:little_log/design.dart';
import 'package:little_log/models.dart';
import 'package:little_log/services/google_auth.dart';
import 'package:little_log/services/google_drive.dart';
import 'package:little_log/services/growth_reference.dart';
import 'package:little_log/storage/repository.dart';
import 'package:little_log/widgets/growth_chart_page.dart';
import 'package:little_log/widgets/growth_plot.dart';
import 'package:little_log/widgets/profile_page.dart';
import 'support/test_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final birth = DateTime(2024, 9, 14);
  Feeding entry(
    String id,
    int days,
    double value, {
    String unit = 'kg',
    String family = 'sample',
    bool deleted = false,
    String metric = 'Weight',
  }) => Feeding(
    id: id,
    familyId: family,
    at: DateTime(birth.year, birth.month, birth.day + days, 12),
    method: 'growth',
    deleted: deleted,
    details: {'measurement': metric, 'value': value, 'unit': unit},
  );

  test(
    'official daily LMS medians, published percentiles and extreme ranks',
    () async {
      final reference = await WhoGrowthReference.load();
      expect(reference.at('MALE', GrowthMetric.weight, 0).m, 3.3464);
      expect(reference.at('FEMALE', GrowthMetric.head, 84).m, 39.2501);
      expect(reference.at('FEMALE', GrowthMetric.length, 730).m, 86.4008);
      // WHO girls' published birth weight table gives 2.4 and 4.2 kg at P3 and P97 (rounded).
      final birthWeight = reference.at('FEMALE', GrowthMetric.weight, 0);
      expect(birthWeight.valueAt(-1.880794), closeTo(2.4, .05));
      expect(birthWeight.valueAt(1.880794), closeTo(4.2, .05));
      for (final sex in ['FEMALE', 'MALE']) {
        for (final m in GrowthMetric.values) {
          for (var day = 0; day <= 730; day++) {
            final lms = reference.at(sex, m, day);
            expect(lms.percentile(lms.m), closeTo(50, .00001));
            expect(lms.percentile(lms.valueAt(-1.036433)), closeTo(15, .0001));
            expect(lms.percentile(lms.valueAt(1.880794)), closeTo(97, .0001));
          }
        }
      }
      expect(rankLabel(.4), '<1st');
      expect(rankLabel(99.4), '>99th');
      expect(rankLabel(11), '11th');
      expect(rankLabel(22), '22nd');
      expect(
        () => reference.at('OTHER', GrowthMetric.weight, 30),
        throwsArgumentError,
      );
      expect(
        () => reference.at('FEMALE', GrowthMetric.length, 731),
        throwsRangeError,
      );
    },
  );

  test('calendar age, due date, leap year and second-birthday boundaries', () {
    expect(whoAgeDay(birth, DateTime(2024, 9, 13), 0), isNull);
    expect(whoAgeDay(birth, birth, 0), 0);
    expect(whoAgeDay(birth, DateTime(2024, 10, 25), 42), isNull);
    expect(whoAgeDay(birth, DateTime(2024, 10, 26), 42), 0);
    expect(whoAgeDay(birth, DateTime(2024, 10, 27, 23), 42), 1);
    expect(whoAgeDay(DateTime(2023, 1, 1), DateTime(2024, 12, 31), 0), 730);
    expect(whoAgeDay(birth, DateTime(2026, 9, 14), 42), isNull);
    expect(whoAgeDay(DateTime(2024, 3, 9), DateTime(2024, 3, 11), 0), 2);
  });

  test(
    'keeps visits in order, converts units and excludes removed and unrelated records',
    () {
      final visits = growthVisits(
        [
          entry('b', 14, 2.2046226218, unit: 'lb'),
          entry('a', 14, 1),
          entry('c', 0, 3),
          entry('old', 20, 20, deleted: true),
          entry('other', 20, 20, family: 'two'),
          entry('head', 20, 20, metric: 'Head circumference', unit: 'cm'),
          entry('bad', 12, 10, unit: 'oz'),
        ],
        'sample',
        GrowthMetric.weight,
        birth,
        0,
      );
      expect(visits.map((v) => v.record.id), ['c', 'a', 'b']);
      expect(visits.last.value, closeTo(1, 1e-9));
      expect(
        growthVisits(
          [entry('l', 1, 20, metric: 'Length', unit: 'in')],
          'sample',
          GrowthMetric.length,
          null,
          null,
        ).single.value,
        50.8,
      );
    },
  );

  test('birth timing is local to one baby and removed with the log', () async {
    final db = await databaseFactoryMemory.openDatabase(newId.v4());
    final repo = Repository(db);
    const f = Family(id: 'sample', name: 'Family', babyName: 'Robin');
    await repo.saveFamily(f);
    final before = await repo.export(f);
    await repo.saveGrowthCorrectionDays(f.id, 42);
    expect(await Repository(db).growthCorrectionDays(f.id), 42);
    expect(await repo.growthCorrectionDays('other'), isNull);
    expect(await repo.export(f), before);
    await expectLater(
      repo.saveGrowthCorrectionDays(f.id, 14),
      throwsArgumentError,
    );
    await repo.deleteBaby(f.id);
    expect(await repo.growthCorrectionDays(f.id), isNull);
    await expectLater(repo.saveGrowthCorrectionDays(f.id, 0), throwsStateError);
    await db.close();
  });

  test('profile and optional age correction save together', () async {
    final db = await databaseFactoryMemory.openDatabase(newId.v4());
    addTearDown(db.close);
    final repo = Repository(db);
    final auth = GoogleAuth();
    final c = AppController(repo, auth, GoogleDrive(auth));
    addTearDown(c.dispose);
    await c.createLocal('Sample family', 'Robin');
    final id = c.family!.id;
    final details = {'birthDate': '2024-09-14', 'gender': 'FEMALE'};
    await c.saveBabyProfile(details, id, correctionDays: 42);
    final profileId = c.profileRecord!.id;
    expect(c.growthCorrectionDays, 42);
    await expectLater(
      c.saveBabyProfile({...details, 'gender': 'MALE'}, id, correctionDays: 7),
      throwsArgumentError,
    );
    await c.refresh();
    expect(c.profileRecord!.id, profileId);
    expect(c.babyProfile, details);
    expect(c.growthCorrectionDays, 42);
    await c.saveBabyProfile(details, id, correctionDays: 0);
    expect(c.profileRecord!.id, profileId);
    expect(c.growthCorrectionDays, 0);
  });

  testWidgets(
    'profile cancels, saves, restores and removes a due date without changing shared history',
    (t) async {
      final c = (await t.runAsync(() async {
        final db = await databaseFactoryMemory.openDatabase(newId.v4());
        final auth = GoogleAuth();
        final c = AppController(Repository(db), auth, GoogleDrive(auth));
        await c.createLocal('Samples', 'Robin');
        await c.saveBabyProfile({
          'birthDate': '2024-09-14',
          'gender': 'FEMALE',
        }, c.family!.id);
        return c;
      }))!;
      addTearDown(() async {
        c.dispose();
        await c.repository.db.close();
      });
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ProfilePage(controller: c),
                ),
              ),
              child: const Text('Baby profile'),
            ),
          ),
        ),
      );
      Future<void> openProfile() async {
        await t.tap(find.text('Baby profile'));
        await t.pumpAndSettle();
      }

      Future<void> enterDate() async {
        final add = find.text('Born prematurely? Add due date');
        await t.ensureVisible(add);
        await t.tap(add);
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), '10/26/2024');
        await t.tap(find.text('OK'));
        await t.pumpAndSettle();
        expect(find.text('Due date · Oct 26, 2024'), findsOneWidget);
      }

      final original = c.profileRecord!.id;
      Future<void> save(int days) async {
        final button = find.text('Save profile');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        for (var i = 0; i < 100 && c.growthCorrectionDays != days; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pump();
        }
        await t.pumpAndSettle();
        expect(c.growthCorrectionDays, days);
        expect(c.profileRecord!.id, original);
        expect(find.byType(ProfilePage), findsNothing);
      }

      await openProfile();
      await enterDate();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(c.growthCorrectionDays, 0);
      await openProfile();
      await enterDate();
      await save(42);
      await t.runAsync(c.refresh);
      await openProfile();
      expect(find.text('Due date · Oct 26, 2024'), findsOneWidget);
      await t.tap(find.byTooltip('Remove due date'));
      await save(0);
    },
  );

  testWidgets(
    'chart opens from the entry point without setup and supports metric, trend and visit selection',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final c = (await t.runAsync(() async {
        await loadTestFonts();
        await WhoGrowthReference.load();
        final db = await databaseFactoryMemory.openDatabase(newId.v4());
        final repo = Repository(db), auth = GoogleAuth();
        const f = Family(id: 'sample', name: 'Family', babyName: 'Robin');
        await repo.saveFamily(f);
        return AppController(repo, auth, GoogleDrive(auth))
          ..family = f
          ..profileRecord = Feeding(
            id: 'profile',
            familyId: f.id,
            at: birth,
            method: 'profile',
            details: const {'birthDate': '2024-09-14', 'gender': 'FEMALE'},
          )
          ..feeds = [
            entry('first', 0, 3.34),
            entry('middle', 28, 4.31),
            entry('latest', 84, 5.9),
            entry('head', 84, 39.8, metric: 'Head circumference', unit: 'cm'),
          ];
      }))!;
      addTearDown(() async {
        c.dispose();
        await c.repository.db.close();
      });
      Future<void> settleStorage() async {
        // Sembast uses the real event loop while widget frames use fake time.
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 25));
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          if (i > 1 &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty) {
            break;
          }
        }
        await t.pumpAndSettle();
      }

      await t.pumpWidget(
        MaterialApp(
          theme: littleLogTheme(),
          home: Scaffold(body: GrowthChartButton(controller: c)),
        ),
      );
      await t.tap(find.text('Growth chart'));
      await settleStorage();
      expect(find.text('Set birth timing'), findsNothing);
      expect(find.text('Age since birth (weeks)'), findsOneWidget);
      expect(find.byType(GrowthPlot), findsOneWidget);
      expect(find.text('61st percentile'), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('first')));
      await t.tap(find.byKey(const ValueKey('first')));
      await t.pumpAndSettle();
      expect(find.text('59th percentile'), findsOneWidget);
      await t.ensureVisible(find.text('Percentile trend'));
      await t.tap(find.text('Percentile trend'));
      await t.pumpAndSettle();
      expect(t.widget<GrowthPlot>(find.byType(GrowthPlot)).trend, isTrue);
      await t.ensureVisible(find.byTooltip('Head circumference'));
      await t.tap(find.byTooltip('Head circumference'));
      await t.pumpAndSettle();
      expect(find.text('39.8 cm'), findsWidgets);
      await t.tap(find.text('Length'));
      await t.pumpAndSettle();
      expect(find.text('No length measurements yet.'), findsOneWidget);
      await t.tap(find.text('Weight'));
      await t.pumpAndSettle();
      await t.tap(find.text('Measurement'));
      await t.pumpAndSettle();
      if (const bool.fromEnvironment('CAPTURE_GROWTH')) {
        await expectLater(
          find.byType(Scaffold).last,
          matchesGoldenFile('file:///tmp/little-log-who-growth.png'),
        );
      }
      t.view.physicalSize = const Size(320, 640);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
}

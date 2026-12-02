import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_log/controller.dart';
import 'package:little_log/config.dart';
import 'package:little_log/main.dart';
import 'package:little_log/models.dart';
import 'package:little_log/widgets/baby_picker.dart';
import 'backup_flow_test.dart' show fixture, BackupAuth, BackupDrive;
import 'manual_sync_test.dart' show Account;

class DisconnectAuth extends BackupAuth {
  int signOuts = 0;
  @override
  Future<void> signOut() async {
    signOuts++;
    user = null;
    notifyListeners();
  }
}

void main() {
  for (final shared in [false, true]) {
    testWidgets(
      'removal explains ${shared ? 'Drive' : 'local'} data and preserves other logs',
      (t) async {
        final c = (await t.runAsync(fixture))!;
        final drive = c.drive as BackupDrive;
        if (shared) {
          final linked = Family(
            id: 'family',
            name: 'Family',
            babyName: 'Robin',
            driveFileId: 'synthetic-file',
            accountId: 'account',
          );
          await t.runAsync(() async {
            await c.repository.saveFamily(linked);
            c.family = linked;
            await c.refresh();
          });
        }
        final before = (await t.runAsync(
          () => c.repository.feeds('other'),
        ))!.map((r) => r.toJson()).toList();
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ManageBabyTile(controller: c)),
          ),
        );
        Future<void> tap(Finder finder) async {
          await t.ensureVisible(finder);
          await t.pumpAndSettle();
          await t.runAsync(() async {
            await t.tap(finder);
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });
          await t.pumpAndSettle();
        }

        await tap(find.text('Manage baby'));
        await tap(find.byKey(const ValueKey('delete-family')));
        expect(find.text('Remove Robin from this device?'), findsOneWidget);
        expect(
          find.textContaining(
            shared
                ? 'Google Drive file and caregivers’ access will remain'
                : 'This log is stored only here. This cannot be undone.',
          ),
          findsOneWidget,
        );
        if (shared) {
          expect(
            find.textContaining('Entries that have not synced will be lost'),
            findsOneWidget,
          );
        }
        await tap(find.text('Cancel'));
        expect(c.families, hasLength(2));
        expect(
          (await t.runAsync(() => c.repository.feeds('family')))!,
          hasLength(2),
        );
        await tap(find.byKey(const ValueKey('delete-family')));
        await tap(
          find.widgetWithText(TextButton, 'Remove from this device').last,
        );
        for (
          var attempt = 0;
          attempt < 100 && c.families.length != 1;
          attempt++
        ) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump();
        }
        expect(c.families, hasLength(1));
        expect(c.families.single.id, 'other');
        expect(
          (await t.runAsync(
            () => c.repository.feeds('other'),
          ))!.map((r) => r.toJson()).toList(),
          before,
        );
        expect(drive.writes, 0);
        expect(drive.creations, 0);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        c.dispose();
        await t.runAsync(c.repository.db.close);
      },
    );
  }

  testWidgets(
    'disconnect cancellation and confirmation retain logs and Drive selections',
    (t) async {
      final initial = (await t.runAsync(fixture))!;
      initial.dispose();
      final auth = DisconnectAuth()..ready = true;
      auth.user = Account();
      final drive = BackupDrive(auth);
      final c = AppController(initial.repository, auth, drive)
        ..family = initial.family
        ..loading = false;
      await t.runAsync(() async {
        final linked = Family(
          id: 'family',
          name: 'Family',
          babyName: 'Robin',
          driveFileId: 'synthetic-file',
          accountId: 'account',
          ownerEmail: 'sample@example.com',
          ownerName: 'Robin’s parent',
          driveShared: false,
        );
        await c.repository.saveFamily(linked);
        c.family = linked;
        await c.refresh();
      });
      final before = (await t.runAsync(
        c.repository.families,
      ))!.map((f) => f.toJson()).toList();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FamilyPanel(controller: c)),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.runAsync(() async {
          await t.tap(target);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await t.pumpAndSettle();
      }

      if (!AppConfig.configured) {
        expect(
          find.text(
            'Google Drive is unavailable in this build. Entries are stored locally.',
          ),
          findsOneWidget,
        );
        expect(find.text('Disconnect Google Drive'), findsNothing);
        await t.pumpWidget(const SizedBox());
        c.dispose();
        await t.runAsync(c.repository.db.close);
        return;
      }
      await tap('Disconnect Google Drive');
      expect(
        find.textContaining('pauses sync for all connected logs'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Google Drive files and caregivers’ access remain'),
        findsOneWidget,
      );
      await tap('Cancel');
      expect(auth.signOuts, 0);
      expect(auth.user, isNotNull);
      await tap('Disconnect Google Drive');
      await tap('Disconnect');
      expect(auth.signOuts, 1);
      expect(auth.user, isNull);
      expect(
        (await t.runAsync(
          c.repository.families,
        ))!.map((f) => f.toJson()).toList(),
        before,
      );
      expect(
        (await t.runAsync(() => c.repository.feeds('family')))!,
        hasLength(2),
      );
      expect(
        (await t.runAsync(() => c.repository.feeds('other')))!,
        hasLength(1),
      );
      expect(drive.writes, 0);
      expect(drive.creations, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
      await t.runAsync(c.repository.db.close);
    },
  );
}

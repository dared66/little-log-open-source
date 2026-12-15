import 'package:flutter_test/flutter_test.dart';

import '../scripts/check_who_growth.dart' as who;

void main() {
  late List<Map<String, String>> listing;

  setUp(() {
    listing = [
      for (final table in who.baseline.entries)
        {'name': table.key, 'sha': table.value, 'type': 'file'},
    ];
  });

  test('unrelated changes leave the tracked WHO tables current', () {
    listing.add({'name': 'another-table.txt', 'sha': 'other', 'type': 'file'});
    expect(who.changedTables(listing.reversed.toList()), isEmpty);
  });

  test('reports both a revised table and a removed table', () {
    final revised = listing.first;
    final previous = revised['sha'];
    final removed = listing.removeLast();
    revised['sha'] = '0123456789abcdef0123456789abcdef01234567';
    expect(
      who.changedTables(listing),
      unorderedEquals([
        "${revised['name']}: $previous -> ${revised['sha']}",
        "${removed['name']}: ${removed['sha']} -> missing",
      ]),
    );
  });

  test('an invalid or incomplete response cannot report a match', () {
    for (final response in [
      null,
      {},
      [],
      [
        {'name': 'weianthro.txt'},
      ],
    ]) {
      expect(() => who.changedTables(response), throwsFormatException);
    }
  });
}

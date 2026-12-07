// Runs on the build host, independently of Flutter packages and app data.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const tablesUrl =
    'https://api.github.com/repos/WorldHealthOrganization/anthro/contents/'
    'data-raw/growthstandards';
// Git blob IDs identify the exact contents, independently of unrelated commits.
const baseline = {
  'weianthro.txt': 'e2af85d4a973ca1fe4f731c401a770287c57e1db',
  'lenanthro.txt': 'e592bb0dbf4f1c25c4607a7160a33d84b0fb5308',
  'hcanthro.txt': '53e2f8bf9a367976052af1fb0d84be177c80dd8a',
};

List<String> changedTables(Object? listing) {
  if (listing is! List || listing.isEmpty) {
    throw const FormatException('Unexpected WHO directory listing');
  }
  final current = <String, String>{};
  for (final entry in listing) {
    if (entry is! Map || entry['name'] is! String) {
      throw const FormatException('Invalid WHO directory entry');
    }
    final name = entry['name'] as String;
    if (!baseline.containsKey(name)) continue;
    final sha = entry['sha'];
    if (entry['type'] != 'file' ||
        sha is! String ||
        !RegExp(r'^[0-9a-f]{40}$').hasMatch(sha)) {
      throw FormatException('Invalid WHO file metadata for $name');
    }
    current[name] = sha;
  }
  return [
    for (final table in baseline.entries)
      if (current[table.key] != table.value)
        '${table.key}: ${table.value} -> ${current[table.key] ?? 'missing'}',
  ];
}

Future<List<String>> fetchChanges(HttpClient client) async {
  final request = await client.getUrl(Uri.parse(tablesUrl));
  request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
  request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException(
      'WHO Anthro directory returned HTTP ${response.statusCode}',
    );
  }
  return changedTables(
    jsonDecode(await response.transform(utf8.decoder).join()),
  );
}

Future<void> main() async {
  final client = HttpClient()..userAgent = 'Little-Log-growth-reference-check';
  String message;
  var warning = false;
  try {
    final changes = await fetchChanges(
      client,
    ).timeout(const Duration(seconds: 8));
    warning = changes.isNotEmpty;
    message = warning
        ? 'WHO growth reference changed. Review before updating the baseline: ${changes.join(', ')}'
        : 'WHO growth reference: all three tracked tables match the baseline.';
  } on Exception catch (error) {
    warning = true;
    message = 'WHO growth reference could not be verified: $error';
  } finally {
    client.close(force: true);
  }
  if (warning) {
    stderr.writeln('warning: $message');
  } else {
    stdout.writeln(message);
  }
  final summary = Platform.environment['GITHUB_STEP_SUMMARY'];
  if (summary != null && summary.isNotEmpty) {
    try {
      await File(summary).writeAsString(
        '${warning ? "**Warning** " : ""}$message\n',
        mode: FileMode.append,
      );
    } on FileSystemException {
      stderr.writeln(
        'warning: Could not write the WHO check to the CI summary.',
      );
    }
  }
}

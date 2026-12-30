// Licences of the Android and Windows libraries that are built into the app.
// Flutter collects those of Dart packages by itself, but not these.

import "package:flutter/foundation.dart";

final _separator = RegExp(r"^-{80}$", multiLine: true);

/// Reads assets/native_licenses.txt: entries between lines of 80 dashes,
/// each with the library names, an empty line and the licence.
List<LicenseEntry> parseNativeLicenses(String text) => [
  for (final entry in text.split(_separator))
    if (entry.trim().split("\n\n") case [final names, ...final body])
      LicenseEntryWithLineBreaks(names.split("\n"), body.join("\n\n")),
];

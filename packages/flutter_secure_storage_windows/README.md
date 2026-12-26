# Flutter Secure Storage for Windows

Source: https://pub.dev/packages/flutter_secure_storage_windows/versions/4.2.2
BSD-3-Clause, see LICENSE. The contents of lib/ are unchanged.

DictBund has never used the legacy Windows credential store. The package
manifest registers only the upstream Dart plugin, which calls DPAPI via FFI.
The old native migration plugin requires ATL and is omitted. Keep
WindowsOptions.useBackwardCompatibility disabled. When updating, refresh
the Dart files and license from the same release, or remove the override
once upstream supports Dart-only registration directly.

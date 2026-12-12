# Release notes

## 0.1.1 · 12 December 2026

### Fixed

The Android and Windows loaders now name the affected boot file when startup fails. An empty `petite.boot` or `app.boot` previously produced a generic message that could omit the reason. The loader distinguishes empty files from read failures and reports the first error before attempting to load another file.

### Compatibility

The Scheme API and public commands are unchanged. There are no breaking changes. Android keeps the application ID `org.moi.scheme` and advances `versionCode` from 1 to 2. Install the matching debug APK over 0.1.0 using the same signing key. On Windows, extract the full bundle so the executable, DLLs and boot files stay together.

## 0.1.0 · 12 December 2026

Initial development release for Android ARM64, Android x86-64 and Windows x64, using Chez Scheme and SDL3.

# Release notes

## 0.1.3 · 13 December 2026

### Android startup and memory

On Android 15 and later, moi skips SDL's duplicate request for windowed mode at startup. This avoids a 500 ms wait when the surface already fills the display and no resize occurs. Fullscreen transitions still go through SDL.

The downloadable demo APKs now run with debugging disabled to reduce startup overhead and memory use. Local development commands still produce debuggable APKs.

### Performance checks

The [performance checks](docs/performance.md) now track time spent before Chez initialization separately and test the regression thresholds. Petite keeps gzip compression after comparisons on an emulator and native ARM64.

### Compatibility

The Scheme API and public commands are unchanged. Android keeps `org.moi.scheme` and advances `versionCode` from 3 to 4. The demo APKs use the same development signing key for in-place upgrades from 0.1.2. Use your own release key for store distribution.

## 0.1.2 · 12 December 2026

### Startup and package size

Normal launches skip the smoke test's forced garbage collection. SDL initializes sensors on the first accelerometer request. The Android build now optimizes the Chez kernel and native bridge. Both platforms compress the Scheme boot files and omit unused source metadata from Petite.

The ARM64 demo APK shrank from 6,046,418 to 5,010,533 bytes and the x86-64 APK from 6,542,364 to 5,297,159 bytes. The [performance checks](docs/performance.md) measure Android launch time, Chez startup, first presentation and process memory separately. Earlier releases lack the first-frame marker.

### Mascot

The demo's pixel robot is now the framework logo and the Android and Windows app icon. SVG, PNG and ICO files are in [assets](assets).

### Compatibility

The documented Scheme procedures and commands are unchanged. Android keeps `org.moi.scheme` and advances `versionCode` from 2 to 3. Use a matching debug signing key to upgrade. On Windows, extract the full bundle together.

## 0.1.1 · 12 December 2026

### Fixed

The Android and Windows loaders now name the affected boot file when startup fails. An empty `petite.boot` or `app.boot` previously produced a generic message that could omit the reason. The loader distinguishes empty files from read failures and reports the first error before attempting to load another file.

### Compatibility

The Scheme API and public commands are unchanged. There are no breaking changes. Android keeps the application ID `org.moi.scheme` and advances `versionCode` from 1 to 2. Install the matching debug APK over 0.1.0 using the same signing key. On Windows, extract the full bundle so the executable, DLLs and boot files stay together.

## 0.1.0 · 12 December 2026

Initial development release for Android ARM64, Android x86-64 and Windows x64, using Chez Scheme and SDL3.

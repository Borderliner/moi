# Native tiles

Use moi 0.65.0 or later. This example contains [one app](app/main.moi) and two independently packaged plugins. [Ocean](sample-ocean/moi-package.json) calls AndroidX Startup from an AAR and includes a C plugin. [Grove](sample-grove/moi-package.json) calls Gson from a JAR, demonstrates a class kept by name during R8 optimization and supplies only Java on the native side. Both own the logical provider `tile`. Each contributes a permission, visibility queries, public metadata and initialization. No account, ad SDK or external service is involved.

## Run the example

Use the checkout’s `moi` launcher from the SDK root. Prepare the Android SDK and a running emulator. Copy the contents of the [app directory](app) into a new `build/TileDemo` directory. Create an empty `vendor` directory inside that copy. The following commands build independent ZIPs and write their exact pins into the copied project.

```sh
moi package tests/fixtures/distributions/sample-ocean --format library --output build/TileDemo/vendor
moi package tests/fixtures/distributions/sample-grove --format library --output build/TileDemo/vendor
moi add build/TileDemo/vendor/sample-ocean-0.1.0.zip --project build/TileDemo --flavor ocean
moi add build/TileDemo/vendor/sample-grove-0.1.0.zip --project build/TileDemo --flavor grove
moi test build/TileDemo --flavor ocean
moi build build/TileDemo --target x86_64 --flavor ocean --write-lock
```

Check the new [Maven lock](../../../docs/distribution.md#android-dependency-locks) in `build/TileDemo/moi-lock`. The first resolution needs access to any uncached artifacts. Review each new lock before packaging.

```sh
moi run build/TileDemo --target x86_64 --flavor ocean --offline
moi build build/TileDemo --target x86_64 --flavor ocean --release --write-lock
moi build build/TileDemo --target x86_64 --flavor ocean --release --offline
moi package build/TileDemo --format aab --target x86_64 --flavor ocean --offline
```

Substitute `grove` throughout for the other provider, or `arm64-v8a` for a phone. Both flavors share the release ID `org.moi.example.tiles` and use a separate debug ID ending in `.qa`. Use a disposable device. Sign release APKs with a test key before installing them. On Windows, run `moi build build/TileDemo --release --target windows` without a flavor. The base app shows a fallback and needs no Android SDK.

## Exercise the host

- A 220 × 50 dp inline button and a 320 × 50 dp footer appear after the provider reports readiness. The caption displays the last measurement or event. Tap either native button and verify the corresponding key and provider.
- Toggle the dock rapidly. Space returns to SDL after removal. In `adb logcat -s Demo`, each close should be followed by `Late accepted false` while the process remains alive. The intentional delayed callback holds only the invalidated channel.
- Switch direction and theme. Check both native buttons, including the Persian label. Open the text field with the software keyboard enabled. The footer should disappear and the visible inline area should stay interactive.
- Compare gesture and three-button navigation. Check the gap below the footer and the SDL content edge. Narrow the window below 320 usable dp to hide the footer. Restore the width and change density to check measurement.
- Send the app Home, reopen it, recreate the activity and exit. Check pause, resume, close and mount order. Compare activity and view counts across repeated mount cycles with `adb shell dumpsys meminfo org.moi.example.tiles`. Stable counts are a smoke check. For a real provider, inspect retained references in a heap dump and test TalkBack, network failures and the SDK’s own cancellation paths.

The [distribution integration suite](../../integration/distributions.ss) creates its own scratch copy and performs the package and artifact checks automatically. See [testing](../../../docs/testing.md#distribution-and-native-view-checks) and the [provider contract](../../../docs/native-views.md).

# macOS desktop

Use `--target macos` on the build Mac. Check packages against `macos-arm64` or `macos-x64` as appropriate. All [examples](../examples/) build on both architectures with the 0.54.0 catalog. [Sona](../examples/sona/) loads its bundled libmpv from `Contents/Frameworks`. Add `moi-metadata` for local tags, versioned directory entries and embedded JPEG or PNG artwork. AVFoundation can read a different set of formats than libmpv can play. Handle absent tags and covers.

Use a native Apple silicon or Intel Mac with Xcode command line tools, CMake and Ninja. The CI matrix uses macOS 15. Run a native shell for your architecture. Each build uses the host Chez compiler and produces a single-architecture binary.

```bash
./moi setup --target macos
./moi doctor --target macos
./moi new Counter --id org.example.counter
./moi run Counter --target macos
./moi build Counter --target macos --release
```

The desktop toolchain builds pinned SDL3 and Chez from source on first use without downloading Android tools. The release ZIP is in `build/release/org.example.counter/`. Extract it with Finder or `ditto -x -k` to preserve the app bundle. The archive suffix is `macos-arm64` or `macos-x64`.

The app uses the project name, identifier, version, version code and optional executable name. Supply a square PNG in `macosIcon` in `moi.json`, ideally 1024 × 1024. The fallback is `androidIcon`, then the moi mascot. App resources include private fonts and the application boot images. Release builds apply and verify a local ad-hoc signature. Public distribution requires your own signing and notarization process. See [Apple's distribution guide](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases).

Cocoa sizes windows in points and renders to the backing display resolution. SDL handles composition and text input. Editing uses Command shortcuts, including Command–Shift–Z to redo. Core Text measures, shapes and draws labels with the same fonts used for caret placement. Controls publish an AppKit accessibility tree and respect Reduce Motion. Playback remains unavailable.

Import `moi/http` or `moi/websocket` to link the [network module](async.md#http-and-https). It uses ephemeral [URLSession](https://developer.apple.com/documentation/foundation/urlsessionwebsockettask) instances, the platform trust store and a serial queue for each transport. A worker waits for the response or the operation timeout. Cancelling a worker suppresses late results. In-flight I/O ends on completion or timeout. HTTP redirects return to the caller.

Use `--renderer gpu` to request SDL GPU with Metal. The built-in filters work with the system Metal runtime. Compiling [project shaders](canvas.md#project-shaders) or running the full tests requires Xcode with the Metal tools installed.

Run `./moi test --suite macos` in a graphical Mac session to build and verify the desktop examples. Run `./moi test --suite macos-controls` after setup and an app build to test a visible Cocoa window, Unicode carets, input composition, Command keys and accessibility actions. The [runner workflow](../.github/workflows/macos-desktop.yml) saves extracted-app screenshots and release archives for inspection.

## Cross-compilation

[xtool 2.0.0-beta.2](https://github.com/xtool-org/xtool/tree/2.0.0-beta.2) targets SwiftPM-based iOS apps. Its iOS packaging and device deployment support is worth revisiting for a mobile port. It cannot verify a native AppKit window, accessibility actions or a macOS application signature on Windows. The desktop workflow uses a native Mac for each CPU.

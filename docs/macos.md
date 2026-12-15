# macOS desktop

Use a native Apple silicon or Intel Mac with Xcode command line tools, PowerShell 7.4+, CMake and Ninja. The CI matrix uses macOS 15. Run a native shell and PowerShell of the same architecture. Each build uses the host Chez compiler and produces a single-architecture binary.

```bash
pwsh -File moi.ps1 setup --target macos
pwsh -File moi.ps1 doctor --target macos
pwsh -File moi.ps1 new Counter -Id org.example.counter
pwsh -File moi.ps1 run Counter --target macos
pwsh -File moi.ps1 build Counter --target macos --release
```

The desktop toolchain builds pinned SDL3 and Chez from source on first use without downloading Android tools. The release ZIP is in `build/release/org.example.counter/`. Extract it with Finder or `ditto -x -k` to preserve the app bundle. The archive suffix is `macos-arm64` or `macos-x64`.

The app uses the project name, identifier, version, version code and optional executable name. Supply a square PNG in `macosIcon` in `moi.json`, ideally 1024 × 1024. The fallback is `androidIcon`, then the moi mascot. App resources include private fonts and the application boot images. Release builds apply and verify a local ad-hoc signature. Public distribution requires your own signing and notarization process. See [Apple's distribution guide](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases).

Cocoa sizes windows in points and renders to the backing display resolution. SDL handles composition and text input. Editing uses Command shortcuts, including Command–Shift–Z to redo. Core Text measures, shapes and draws labels with the same fonts used for caret placement. Controls publish an AppKit accessibility tree and respect Reduce Motion. The optional playback and networking backends are unavailable on this target.

Use `-Renderer gpu` to request SDL GPU with Metal. The built-in filters work with the system Metal runtime. Compiling [project shaders](canvas.md#project-shaders) or running the full tests requires Xcode with the Metal tools installed.

Run `bash tests/macos.sh` in a graphical Mac session to build and verify the desktop examples. Run `bash tests/macos/controls.sh` after setup and an app build to test a visible Cocoa window, Unicode carets, input composition, Command keys and accessibility actions. The [runner workflow](../.github/workflows/macos-desktop.yml) saves extracted-app screenshots and release archives for inspection.

## Cross-compilation

[xtool 2.0.0-beta.2](https://github.com/xtool-org/xtool/tree/2.0.0-beta.2) targets SwiftPM-based iOS apps. Its iOS packaging and device deployment support is worth revisiting for a mobile port. It cannot verify a native AppKit window, accessibility actions or a macOS application signature on Windows. The desktop workflow uses a native Mac for each CPU.

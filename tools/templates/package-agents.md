# Working on this moi package

moi is a reactive application framework built with Chez Scheme and SDL3. This project provides a reusable library to apps. Read `moi-package.json` for the package namespace, version, exact dependencies, assets and any native target declarations. Check the public API in `src/` and usage in `README.md`.

## Implement the library

- Write Chez Scheme `.sls` libraries. For a package named `my-library`, `src/my-library.sls` declares `(library (my-library) ...)`. Keep sublibraries under `src/my-library/`. Export only the intended API.
- A `.moi` consumer can use `(import my-library:widget)` and call `widget/` exports. Show a working import and example in `README.md`. See `moi docs language` for the consuming app's syntax.
- For UI code, accept stable keys, data and events from the caller. Let the app own its model, navigation and effects. See `moi docs views` and `moi docs runtime`.
- Declare package assets and dependencies explicitly. If `native/plugin.c` exists, check the plugin ABI, SDK range, permission declarations, target support and cleanup on shutdown. Keep OS-specific files separate and test each advertised target.

## Check the consumer experience

Run `moi docs plugins` for the authoring guide and `moi docs libraries` for resolution and packaging. Run `moi docs` for all topics and the SDK path. Check native contracts under that SDK's `native/include/`. The [public directory](https://github.com/moi-meta/moi-registry/blob/main/PACKAGES.md) links to real packages.

1. Run the package's own tests. Build a local archive with `moi package . --format library`.
2. In a separate scratch app created with `moi new Probe`, run `moi add PATH_TO_ZIP`. Import the library, exercise its exports and run `moi check .` and `moi test .` in the app. For native code, run the app on the relevant targets as well.
3. Document target limitations, permissions, examples and license terms. Leave licensing and release decisions to the maintainer. Keep published versions and checksums immutable.

## Run the generated tests

New Scheme and UI packages include `tests/check.ss`. Run `scheme --libdirs "src;../moi/scheme" --script tests/check.ss` from a package beside an SDK checkout. Use a colon between directories on Unix. The UI starter uses `moi/view/tree` so the test needs no native window.

Native packages include `tests/probe/main.moi`. Run `moi test --suite package-probe --source ../package-name` from the SDK checkout. This builds and runs a temporary release against the package ZIP. Test all advertised targets before publishing.

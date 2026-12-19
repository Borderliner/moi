# Distributing a project

From the parent of a [project](projects.md), pass `--release` and select the target explicitly. Desktop builds use the matching host OS. Give the app its own ID, version and icons before packaging. The [SDK release procedure](../AGENTS.md) applies to maintainers of moi itself.

## Windows

`moi build Counter --release --target windows` produces a portable ZIP in the SDK checkout under `build/release/<id>/`. The command prints its path. Extract the whole ZIP and start the executable. It runs without a console. Standard input returns EOF and ordinary Scheme output is discarded. Use `moi/log-line` for diagnostic messages. Keep all DLLs, the boot images, notices and content next to it.

Set `executable`, `version` and `id` in [moi.json](projects.md). The executable defaults to the final segment of the ID. The ZIP filename includes the application version. New projects start at `0.1.0`. Old projects without a version use `0.1.0` for desktop filenames. Keep the matching PDB private alongside the archive for native debugging. The ZIP has no PDB, source tree, hot reload service or REPL. The executable is unsigned.

## macOS desktop preview

Run `moi build Counter --release --target macos` on a Mac. The ZIP under `build/release/<id>/` contains an ad-hoc signed `.app` for the host CPU. The macOS demo archives are local testing builds with the same signing limitations. Gatekeeper can block downloaded apps. Build from verified source on your Mac for local testing or use Developer ID signing and notarization for public distribution. See the [macOS guide](macos.md).

## Linux x64 preview

Run `./moi build Counter --release --target linux` from the checkout on Linux. Distribute the resulting `build/release/<id>/<executable>-<version>-linux-x64.tar.gz`. Extract it with `tar -xzf` to preserve the executable bit and keep the boot files, notices and content next to the executable. Check the [Linux runtime requirements](linux.md#release-builds) on a clean destination.

## Android

Projects can set `androidReleaseExclude` in `moi.json` to an array of case-sensitive wildcard patterns, such as `["demo/*", "*.mp4"]`. Matches use paths relative to `assets/` with forward slashes. The CLI omits matching files from release APKs and Android App Bundles. Debug and desktop builds keep them.

```sh
moi build Counter --release
moi package Counter --format aab
moi build Counter --release --target x86_64
```

The first command builds a non-debuggable APK. The second builds an Android App Bundle. Both default to ARM64. Each file contains a single ABI because the Chez boot image contains native machine code. Use the x86-64 variant for emulator testing. `moi package Counter --format apk` is equivalent to `moi build Counter --release`. Release files go into `build/release/<id>/` in the SDK checkout. Use `moi build Counter` for the separate development APK.

Before distributing an update, check `id`, `version` and `versionCode` in [moi.json](projects.md). Use a new SemVer string and increase the Android version code. The CLI reads these settings without changing them. Older projects missing a setting inherit the framework's Android value.

### Shrinking and crash reports

From moi 0.65.0, Android release APKs and app bundles run R8 and remove unused Android resources by default. Debug and live builds keep their development behavior. This step does not compress Chez boot images, strip app assets or remove native libraries. Use `androidReleaseExclude` for unwanted assets.

In moi 0.66.0 or later, set only the options you want to change in `moi.json`. This example keeps Java class and method names readable. The partner edition also retains unused Android resources.

```json
{
  "name": "Counter",
  "id": "com.example.counter",
  "androidOptimization": {"obfuscate": false},
  "flavors": {
    "partner": {
      "targets": ["arm64-v8a", "x86_64"],
      "release": {"androidOptimization": {"shrinkResources": false}}
    }
  }
}
```

All four fields are booleans and default to `true`. For each field, the most specific setting wins, in order from the project to the selected flavor to its `release` block. An empty object inherits every setting. Desktop, live and debug builds ignore these settings. Unknown names and invalid types fail validation even in an unselected flavor.

| Field | Effect of setting it to `false` |
| --- | --- |
| `minify` | Disable R8 and resource shrinking together. The other three switches are inactive. The output has an `-unshrunk` suffix and no R8 mapping. |
| `shrinkResources` | Keep unused Android resources while R8 still shrinks code. |
| `obfuscate` | Keep Java and Kotlin names. Code can still be removed or inlined. |
| `optimize` | Disable R8 code optimizations such as inlining. Unused code can still be removed and names can still change. |

Project files under `assets/` are packaged by default, including files read by name at runtime. The CLI checks the packaged bytes against the staged files. Use `androidReleaseExclude` for unwanted files. Libraries with JNI or reflective lookups can declare [plugin keep rules](libraries.md#android-plugin-fields) without turning off optimization across the app.

Save the matching `<name>-apk-mapping.txt` or `<name>-aab-mapping.txt` privately with each artifact and its native symbols before rebuilding the same version. Use Android’s [retrace](https://developer.android.com/tools/retrace) with that mapping for obfuscated Java and Kotlin stack traces. The bundle also embeds its own mapping. Keep mappings separate by ABI, flavor and output format.

To isolate a release-only problem, repeat the same build with `--no-shrink`. The flag takes precedence over all saved settings. For example, `moi build Counter --release --no-shrink` and `moi package Counter --format aab --no-shrink` produce separate `-unshrunk` files without a mapping. The flag disables both R8 optimization and resource shrinking for that invocation. Signing and dependency verification still apply. Use the same lock for both builds.

Test native calls, reflection, store services and resources loaded by name with the optimized build. Review missing-class errors against the dependency graph before adding any [plugin exceptions](libraries.md#android-plugin-fields). Apps using Adivery need `moi-adivery@0.2.0` or later for R8. Use `moi-adivery@0.2.1` for packaged editor help on SDK 0.71.0.

### Distribution flavors

Select one shared-source distribution with `--flavor` on `add`, `update`, `remove`, `deps`, `check`, `test`, `run`, `build` or `package`. Omit it for the original app. Each entry in the optional `flavors` map declares CLI targets. For example, add this field to a project.

```json
{
  "flavors": {
    "partner": {
      "targets": ["arm64-v8a", "x86_64"],
      "name": "Partner Edition",
      "values": {"channel": "partner"},
      "debug": {"idSuffix": "qa", "values": {"channel": "simulation"}},
      "release": {"publicEnv": {"client": "MOI_PUBLIC_CLIENT"}, "signing": "PARTNER"}
    }
  }
}
```

Run `moi test . --flavor partner` for host tests with debug settings. Run `moi package . --format aab --flavor partner` for release. Select `--target` to validate a particular architecture. Host tests do not load Android code. Set `MOI_EDITOR_FLAVOR` and optionally `MOI_EDITOR_MODE=release` in the environment of either editor, then restart its language server. Run `moi deps . --flavor partner` to populate package sources.

The CLI applies the base, selected flavor and one mode in order. A layer can override the ordinary identity, version, icon, renderer, executable, link scheme and Android exclusion fields. Each [Android optimization setting](#shrinking-and-crash-reports) inherits independently. `idSuffix` adds a dotted component. `assets` names a project-relative directory of [package-style files](libraries.md#package-assets) copied over common content. Declare simulation packages only under `debug`. Each layer can add distinct exact `dependencies` pins and a `plugins` array of native roots needed even without a Scheme import. Package editing commands change the named flavor’s shared pins. Mode-specific pins are edited as JSON. Use a single runtime owner for each package name in a selected graph.

Import `moi/build` for `(build/flavor)` and `(build/setting "channel")`. Both return strings or `#f`. Values and required `MOI_PUBLIC_*` environment bindings are **public**, compiled into the app. Never use secrets. The optional release signing prefix requires the signing variables below with that prefix, for example `PARTNER_MOI_KEYSTORE`. Missing settings fail the selected build. Outputs use `build/release/<id>/<flavor>/`. Intermediate directories and boot caches are separated by project, mode and effective configuration. Live development sessions use the base app.

Keep each flavor’s assets outside the shared `assets/` directory. Every build includes shared content. Android release exclusions apply to both shared and overlay files. An SVG or GIF supplied only by the selected edition enables the image decoder for that edition.

### Android dependency locks

Only selected native plugins contribute dependencies. Google Maven and Maven Central are built in. A custom Maven group requires the same exact group and HTTPS URL in the plugin’s `repositories` and the app’s `androidRepositories` map. Gradle [reserves that group](https://docs.gradle.org/current/userguide/filtering_repository_content.html) exclusively for the approved repository. List each group separately. Reserved groups stay excluded from public repositories even for transitive dependencies when their custom repository is inactive. Credentials, URL parameters, wildcard groups and repository scripts are unsupported. Approve only repositories and executable package code you trust.

```sh
moi build . --flavor partner --target arm64-v8a --release --write-lock
moi package . --flavor partner --target arm64-v8a --format aab --offline
```

The first command resolves the compile and runtime graphs and stops before packaging. Review and commit the corresponding `moi-lock/android[-flavor]-<mode>-<abi>.json` alongside the package pins. Compare new SHA-256 values with independently trusted sources. First resolution records what the repositories returned and cannot establish publisher identity. Repeat for each mode and ABI. Keep the same lock for APK and AAB. Rebuild normally to verify the selected graph and artifact hashes before packaging. `--offline` requires a prepared SDK, cached packages, Gradle plugins and Maven dependencies. It cannot sandbox a compiler macro or a running app.

Pin exact direct versions in the package’s `maven` array. Starting in 0.60.1, Gradle resolves ordinary conflicts between transitive requests when writing and checking a lock. A direct SDK must resolve to the requested coordinate on both classpaths. Dynamic and changing dependencies still fail. A normal build compares the selected graph and hashes with the reviewed lock and never updates it.

Leave `constraints` out by default. Existing explicit overrides keep their force semantics. Use one only for a documented compatibility requirement and test it with every supported combination of packages. Conflicting explicit pins fail. When upgrading from a package with overrides, regenerate the affected locks with `--write-lock`, review the diff and rerun the offline build before committing. Old pins and locks remain valid for unchanged projects.

If Gradle resolves the same module version and file name through multiple variants, moi hashes each copy. Matching copies share one lock entry. Different bytes for the same key fail even when writing a new lock. Locks cover the selected component edges and JAR/AAR bytes, including dependencies of the selected host modules. They do not authenticate every Maven metadata file or the build toolchain. Inspect [16 KiB native alignment](https://developer.android.com/guide/practices/page-sizes) and test on target devices before distribution.

The CLI removes standard signing variables and the signing prefixes declared by all flavors before invoking the compiler or Gradle. Keep unrelated credentials out of the build environment. The `MOI_PUBLIC_` namespace cannot serve as a signing prefix.

### Signing

With no key configured the CLI adds `-unsigned` to the filename and prints a warning. A project release never inherits the mascot demo's signing key. An unsigned APK needs signing before installation.

For a signed build, set the following environment variables in the build process. Keep the key store outside the project. Provide passwords through your secret store or an interactive prompt. No password goes into `moi.json` or the signing command line.

| Variable | Value |
| --- | --- |
| `MOI_KEYSTORE` | Absolute path to your existing key store |
| `MOI_KEY_ALIAS` | The signing alias for the application |
| `MOI_STORE_PASSWORD` | Password for the store |
| `MOI_KEY_PASSWORD` | Optional private key password. Defaults to the store password. |

Incomplete settings stop the build. After Gradle finishes, moi signs APKs with `apksigner` and bundles with `jarsigner`. It verifies signatures, checks target libraries and boot image hashes and checks the APK alignment and metadata. Keep the matching signing identity for updates. APK builds write a separate native symbols ZIP. The bundle includes native debug metadata.

## Diagnosing failures

Release builds link the application as a whole program and strip Scheme inspector, source and profiling annotations. Keep a copy of the exact source revision and private symbols for each shipped version.

In `.moi`, import `moi/diagnostics`. In Scheme, import `(prefix (moi diagnostics) diagnostics/)` to offer an error detail screen after a restart. In a project release, `diagnostics/release-info` is an association list with string values under `id`, `version` and `target`. `(diagnostics/last-failure)` returns the most recent uncaught Scheme callback failure as a string, or `#f`. `(diagnostics/clear-failure!)` removes it. In development the release and failure values are `#f` and the normal verbose error log remains available.

Only one report is retained in local application storage, keyed by application ID. It contains the callback phase, condition category, build metadata and UTC timestamp. It excludes event payloads, user text and exception messages. Storage failure leaves the normal error callback available. The framework sends no report over the network. The optional error handler still receives the original condition so your own logging policy matters.

The callback report cannot capture process termination, failures before the event loop starts or native crashes. For those, use the matching Windows PDB with a native dump or Android symbol files with the crash stack.

## Show the app and SDK versions

Import `moi/build` and use `(build/app-version)` for the explicit SemVer string from the selected project or flavor. Use `(build/sdk-version)` for the SDK that compiled the app. A missing version returns `#f`. Neither value depends on an environment variable at application startup. The Android version code remains a separate integer.

```scheme
(import moi/build)

(defn about []
  (format "Version ~a · moi ~a"
    (or (build/app-version) "unversioned")
    (or (build/sdk-version) "unknown")))
```

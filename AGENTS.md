# Working on moi

moi is a reactive UI framework for Android and desktop applications. Chez Scheme compiles the program for the target CPU. SDL3 supplies the window, input and rendering foundation. The SDK owns platform integration so a project can consist of `main.moi`, imported libraries, `moi.json`, assets and tests.

Read the [quick start](README.md), [architecture](docs/architecture.md) and [roadmap](PLAN.md) before changing a subsystem. [CHANGELOG.md](CHANGELOG.md) describes shipped behavior. Unchecked milestones are proposals. Match the scope of the request and preserve unrelated working changes.

## Find the owner of a change

| Area | Start here | Keep in mind |
| --- | --- | --- |
| Application language | [language guide](docs/language.md), [frontend](tools/language.ss), [language library](scheme/moi/private/language.sls), [syntax](scheme/moi/syntax.sls) | Keep the Chez reader. Test expansion, source positions, hygiene, single evaluation and useful errors. |
| Runtime | [public libraries](scheme/moi/), [loop](scheme/moi/private/loop.sls), [native entry](native/runtime/main.c) | Scheme owns models, transitions, effects and views. Native code hosts Chez, queues events and provides OS primitives. |
| UI | [named properties](scheme/moi/ui.sls), [view](scheme/moi/view.sls), [tree](scheme/moi/view/tree.sls), [controls](scheme/moi/controls.sls) | Preserve identity, focus, event routing, accessibility, reduced motion and keyboard behavior. |
| Graphics | [canvas](scheme/moi/canvas.sls), [renderer](native/rendering/), [platform hosts](platforms/) | Exercise the default renderer and relevant GPU or software paths. Treat GPU selection as an app setting. |
| Native services | [capability catalog](scheme/moi/private/capabilities.sls), [modules](native/modules/), [platform matrix](docs/capabilities.md) | Keep OS code under `platforms/<os>/`. Reflect actual support, permissions and fallbacks in the matrix and tests. |
| Packages | [resolver](tools/cli/resolve.ss), [registry snapshot](registry/registry-v1.json), [plugin headers](native/include/) | Keep feature-specific code in independent packages. Check both inclusion and absence in release builds. |
| Tooling | [dispatcher](tools/cli/main.ss), [options](tools/cli/options.ss), [help](tools/cli/help.txt), [compiler](tools/compile.ss) | Implement portable tooling and integration tests in Chez. Shells handle bootstrap, installation and small OS-specific coordination. |
| Editor support | [shared server](tools/editor/), [VS Code](editors/vscode/), [Zed](editors/zed/) | Update signatures, examples, navigation, diagnostics, formatting and highlights when public syntax or APIs change. |

## Development conventions

- Write application code and examples in [`.moi`](docs/language.md). Use short slash imports such as `moi/view` or `moi-sound:sound`, readable names and one import per line. Use `(open …)` deliberately. Format exports in groups of up to five. Keep framework libraries in idiomatic Chez Scheme (`.sls`) and tools in `.ss`.
- Start from the [starter project](tools/starter/) or a relevant [example](examples/). Keep product rules and assets in the app. A reusable primitive needs a clear owner, a documented contract and tests outside its original use case.
- Write named host tests with `(open moi/test)` and add `moi/test/screen` for view interactions. Use `moi test . --filter TEXT` to isolate a case. Keep test imports in test files.
- Keep long work off the UI thread. Return results as events. Bound queues, handle cancellation and late results, and release owned resources on replacement and shutdown. Avoid replaying an effect from a view.
- Public procedures and macros need meaningful hover help including arguments, return values, examples and limitations. Keep macro expansion a separate editor action. Update the [guides](docs/) and examples alongside the API.
- Preserve the host/target split. Windows builds should not depend on Bash. Unix builds should not depend on PowerShell. Use SDK commands instead of adding Python wrappers. Keep generated files under the SDK build directory. Use `MOI_SDK` for toolchain overrides.
- The [public registry](https://github.com/moi-meta/moi-registry) and package repositories are independent of this checkout. Never edit a published package pin or archive. Follow the [package guide](docs/plugins.md) and keep retained versions resolvable. Document removals and migration steps. A README change alone does not warrant republishing a package.

## Check the work

Run from the checkout using `.\moi.cmd` on Windows or `./moi` on Linux and macOS. Commands below use the Unix spelling. An installed `moi` can point at a different version.

| Change | Useful checks |
| --- | --- |
| Framework, language or UI | `./moi test`, then `./moi test examples/daybreak` or the affected project and `./moi check examples/daybreak` |
| Editor | `./moi test --suite lsp`, `./moi fmt examples/relay --check` and the relevant client checks in the [editor guide](docs/editors.md) |
| Tooling or packages | `./moi tools test-cli`, `./moi test --suite registry` and the applicable suites from `./moi test --suite list` |
| Native host or plugin | Build an affected app with `--release` for the relevant targets. Check [capabilities and isolation](docs/testing.md), lifecycle, cleanup, unsupported cases and packaging. |
| Documentation | Check links, anchors, current paths and commands. Compare examples with the implementation and compile complete snippets. Keep dated measurements and published versions identifiable. |

Use [the testing guide](docs/testing.md) to choose additional checks. Prefer release measurements for performance decisions. Identify the CPU, renderer, host, device or emulator and build profile in reports. Keep debug diagnostics distinct from release evidence. Report untested targets explicitly. Use disposable test data and preserve installed apps and signing keys.

## Atomic commits

- Commit each logical change independently. Include the tests and documentation needed for that change in the same commit.
- Separate unrelated fixes, refactors and formatting changes. Each commit should build and be independently reviewable and reversible.
- Stage only the intended changes. Review the staged diff, run the relevant checks and describe the change in the commit subject.
- Use the maintainer's configured Git identity and signing settings. Keep generated builds, SDKs and local credentials out of Git.
- Push completed changes to the agreed branch and verify its remote commit. Keep commits in different repositories separate.

## Releases

- Follow [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html) and the [public API policy](README.md#versioning). The initial release is `0.1.0`.
- Choose the version from the combined changes since the last release. A commit alone does not trigger a release.
- When publishing Android demo builds, match Android `versionName` to the SemVer string, increment the independent Android `versionCode`, and verify both APKs and any legacy signing variants. Use a signed annotated Git tag named `v<version>` on the release commit.
- Never move a published release tag or replace artifacts for a released version. Issue a new version for changes.
- Verify the signed tag points to the tested commit. Check the release manifest and signature, archive contents, all uploaded digests and Android certificate continuity for any APKs. See [release packaging](docs/testing.md#release-packages).
- Default to SDK-only releases. Compile and publish example apps, including the mascot, only on explicit request. Keep the example workflows manual. Follow [release packaging](docs/testing.md#release-packages), generate the matching download guide and sign the complete checksum list.
- Publish a requested release after verification. Documentation-only work stays on the branch without a new tag or replacement assets.

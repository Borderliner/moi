# moi roadmap

[SDK 0.71.0](https://github.com/moi-meta/moi/releases/tag/v0.71.0) lets packages [describe their own forms](docs/extensions.md). See the [changelog](CHANGELOG.md) for shipped behavior and the [guides](docs/) for current commands. Unchecked items are planned work.

## Next milestones

The goal for **1.0.0** is a framework that a new developer can learn, use to ship an application and upgrade with confidence. Windows and Android are the planned stable targets. [Linux](docs/linux.md) and [macOS](docs/macos.md) can graduate from preview independently after validation on native hardware.

The language, reactive model, renderer, animation system and live tools already work together. The biggest risks are the SDK version boundary, the gap between small declarative examples and large applications, and the behavior of controls under real input, accessibility and lifecycle conditions.

| Version | Focus | Evidence of completion |
| --- | --- | --- |
| [0.72.0](#0720--sdk-identity-and-package-compatibility) | SDK identity and package compatibility | Rehearse a 1.0 upgrade and rollback with representative packages. |
| [0.73.0](#0730--unified-declarative-ui) | Unified declarative UI | Express real screens with named properties and preserve behavior. |
| [0.74.0](#0740--complete-application-controls) | Everyday controls and forms | Complete a responsive form by touch, mouse and keyboard. |
| [0.75.0](#0750--text-and-internationalization) | Text and internationalization | Edit mixed scripts and compose text with real input methods. |
| [0.76.0](#0760--accessibility-and-interaction) | Accessibility and interaction | Complete core workflows with Narrator and TalkBack. |
| [0.77.0](#0770--runtime-resilience) | Runtime resilience | Recover from interruption, failed storage and late work. |
| [0.78.0](#0780--performance-and-build-speed) | Performance and build speed | Establish repeatable release budgets on reference hardware. |
| [0.79.0](#0790--developer-experience-and-distribution) | Developer experience and distribution | Take a new project from installation to an independently runnable release. |
| [0.80.0](#0800--api-stabilization-and-ecosystem-migration) | API stabilization and ecosystem migration | Freeze the feature set and rehearse the full ecosystem upgrade. |
| [Release candidates](#phase-3--release-candidates) | Production validation | Exercise clean installs, upgrades and real devices with the frozen API. |
| [1.0.0](#100--stable-release) | Stable release | Meet the published acceptance criteria and begin the 1.x compatibility commitment. |

Use the [application validation plan](#application-validation) throughout these milestones. After 0.80.0, move directly to release candidates, allowing extra fixes and candidates as needed. [Deferred work](#work-deferred-beyond-10) stays off the critical path to 1.0.

## Original prototype

**First milestone** — An ARM64 Android APK displays `Hello from Chez Scheme!` through SDL3. Change only the greeting in Scheme, rebuild, and verify that the new text appears. That second run proves the packaged Scheme code controls the screen.

## Implementation status

The first milestone passed on Android 11 emulators on 12 December 2026. The ARM64 APK ran with ARM translation. The x86-64 build ran directly on the emulator. Both survived repeated cold starts and pause/resume tests. The [project guide](docs/projects.md) covers the current generator and build commands.

The maintainer confirmed the demo, vibration and sensors on a physical phone. The [stability report](docs/stability.md) covers cold starts, memory, process death, real permission dialogs, hosted builds and 16 KiB emulator tests. Physical 16 KiB hardware remains unverified.

## 0.2.0 · Core framework

The public [Scheme libraries](scheme/moi.sls) link at build time. [State, events and effects](docs/runtime.md) defines the model lifecycle, queued dispatch, active-time timers and error reporting. The [project generator](README.md#create-a-project) includes a separate model library and its tests. This milestone used a Windows PowerShell CLI. The current [toolchain](docs/toolchain.md) runs in Chez Scheme.

## 0.3.0 · Rendering and layout

- [x] SDL3 renderer selection, backend and texture capability queries, and a software fallback.
- [x] Unicode text shaping and measurement with system fonts and project fonts.
- [x] Rounded rectangles, single-contour polygon paths and two-stop gradients.
- [x] Project asset packaging, PNG drawing and binary loading with a bounded texture cache.
- [x] Responsive constraints, alignment, rows, columns and stacks in [pure Scheme](docs/layout.md).
- [x] Scoped clipping, translation, scale, rotation and opacity on the [canvas](docs/canvas.md).
- [x] Stable sibling keys for hit testing and interpolation across layout changes.
- [x] Display scaling, safe-area queries and matching input coordinates.

## 0.4.0 · Declarative UI

- [x] Compose [views](docs/ui.md) from Scheme functions and immutable element descriptions.
- [x] Reconcile by parent, key and kind. Preserve interaction state when siblings move.
- [x] Provide labels, buttons, checkboxes, controlled single-line fields and custom canvas painting.
- [x] Route primary-pointer presses, drag, cancellation and long press through the existing update loop.
- [x] Traverse controls with Tab and Shift+Tab. Commit Unicode text and display IME composition.
- [x] Publish virtual Android accessibility nodes and Windows MSAA children. Queue assistive actions on the SDL thread.
- [x] Exercise the model, tree, generated project, Windows accessibility interface and Android form.

## 0.5.0 · Motion

- [x] Sample [tweens and springs](docs/motion.md) using elapsed foreground time and carry velocity across spring interruptions.
- [x] Animate the bounds of keyed controls. Use the same geometry for painting, pointer input, keyboard placement and accessibility.
- [x] Bind scalar values to painters. Follow a drag immediately and spring back on release.
- [x] Respect reduced motion on Windows and Android. Stop requesting frames when motion ends.
- [x] Test frame-rate independence, gesture interruption and the live UI scheduler on both platforms.

## 0.6.0 · Moi design system

- [x] Ship [Night, Day and High Contrast](docs/themes.md) with replaceable colors, typography, spacing, shapes and motion.
- [x] Resolve themes by subtree and preserve control identity, focus, composition and pointer capture during live switches.
- [x] Use the resolved font in text measurement, control drawing and caret positioning.
- [x] Offer solid panels and opt-in tinted glass with opaque fallbacks for software rendering, disabled transparency and insufficient contrast.
- [x] Exercise the [Theme studio](examples/themes.moi), Windows pixel tests and Android theme changes, including accessibility focus.

## 0.7.0 · Scheme macros and Daybreak

- [x] Generate immutable records with named updates and check field names at expansion time.
- [x] Match event shapes and construct conditional effects in order.
- [x] Group modifiers and canvas operations, compose keyed children and declare reusable components.
- [x] Use the new forms in the generated starter, mascot demo and [Daybreak](examples/daybreak).
- [x] Verify layout, accessibility, rendering and persisted data on Windows and Android.

## 0.8.0 · SDL GPU migration

- [x] Add an SDL GPU renderer alongside the existing SDL renderer. Keep the public Scheme drawing API stable.
- [x] Compare startup, peak memory, frame intervals and visual output on Windows and an Android emulator. Include Daybreak’s calendar and editor.
- [x] Repeat the [comparison](docs/renderer.md#0300) on a physical Android phone.
- [x] Exercise shader effects, simulated device loss and fallback rendering with no suitable GPU driver.
- [x] Keep the new backend opt-in based on the [renderer results](docs/renderer.md).

## 0.9.0 · Hot reload

- [x] [Watch Scheme files](docs/development.md) and reload changes to views and update functions in a running development build on Windows and Android.
- [x] Preserve the model and keyed UI state across compatible edits. Offer a restart when the model changes incompatibly.
- [x] Keep the last working version running if compilation fails and show the error to the developer.

## 0.10.0 · REPL and developer tools

- [x] Connect an [interactive Scheme REPL](docs/development.md#repl-and-inspector) to a running development build to inspect app state and evaluate expressions.
- [x] Add a UI inspector for the live element tree, layout bounds and focus.
- [x] Verify that release builds exclude the reload service, REPL and inspector.

## 0.11.0 · Native services

- [x] Provide [app-private](docs/services.md) file and directory operations with binary and text I/O and atomic replacement.
- [x] Support [persistent SQLite databases](docs/services.md#sqlite-databases), parameter binding, transactions, schema migrations and typed records.
- [x] [Enumerate cameras](docs/services.md#camera), request access, preview frames and save a photo. Report denial, disconnection and unavailable hardware.
- [x] [Expose peripherals](docs/services.md#clipboard-and-controllers) through portable modules, including gamepads, clipboard access, battery, sensors and haptics.
- [x] [Exercise the services](docs/services.md#verification) on Windows and Android, including lifecycle changes, cleanup and error handling.

## Milestone history from 0.12.0 through 0.71.0

Exercise each feature in an application and in focused tests. Keep Scheme in control of the model, preserve the current APIs where possible and keep app projects free of platform glue. Match [test suites](docs/testing.md) to affected targets. Record release results separately for native hardware, emulators, translated runs and hosted runners.

### 0.12.0 · Scrolling and virtualized lists

- [x] Add vertical and horizontal viewports with direct manipulation, interruptible momentum, spring overscroll and reduced motion.
- [x] Route wheel, trackpad, keyboard and accessibility actions. Resolve competing gestures and clip input, painting and semantics together.
- [x] Preserve positions across updates, expose programmatic scrolling and mount only visible rows plus a buffer for 10,000 items.
- [x] Replace Daybreak’s manual task paging with the framework list.

### 0.13.0 · Text editing

- [x] Support multiline fields, cursor placement by touch, selection handles, copy, cut, paste, select all, undo and redo.
- [x] Add password fields, numeric and email input modes, validation and error states.
- [x] Edit by grapheme and support bidirectional text and RTL layouts. Exercise Persian and Arabic input on both platforms.

### 0.14.0 · Navigation

- [x] Add screen stacks, tabs, Back handling, interactive swipe to return and deep links.
- [x] Animate screen and shared element transitions and provide reusable modal dialogs and bottom sheets.
- [x] Restore screen state across navigation and process restarts.

### 0.15.0 · Asynchronous work and networking

- [x] Deliver worker results as effects on the SDL thread with cancellation, deadlines and progress.
- [x] Support HTTP, HTTPS, JSON and WebSockets with repeatable local integration tests.
- [x] Keep database operations off the frame path with an asynchronous API.

### 0.16.0 · Fine-grained reactivity

- [x] Add opt-in signals, computed values, dependency tracking, batched updates and memoized components alongside immutable models.
- [x] Rebuild affected subtrees selectively. Inspect dependencies and measure component costs in a live session.

### 0.17.0 · Components

- [x] Add switches, radio buttons, sliders, dropdowns, date and time pickers, and search fields.
- [x] Compose cards, drawers, tabs, navigation bars, split views, responsive grids and bottom sheets.
- [x] Provide dialogs, toasts, snackbars, progress indicators, tooltips, skeletons and loading states.
- [x] Share keyboard and accessibility behavior across custom appearances and the default theme.

### 0.18.0 · Graphics

- [x] Add backdrop blur, glass surfaces and GPU shadows with affordable fallbacks.
- [x] Support SVG, advanced gradients, masks, compositing, custom shaders, image transformations and animated images.
- [x] Keep SDL GPU optional and compare rendering quality, resource use and frame times.

### 0.19.0 · Production builds and distribution

- [x] Support `moi build MyApp --release`, `moi build MyApp --release --target windows` and `moi package MyApp --format aab`.
- [x] Provide app-specific signing, independent versions, custom Windows executable names and console-free desktop packaging.
- [x] Add release optimization, crash diagnostics and dependency and package management.

### 0.20.0 · Profiling and optimization

- [x] Integrate `moi profile MyApp` with the developer tools. Report frame times, memory, GC pauses, rebuilds, layout, drawing and startup costs.
- [x] Use repeatable traces to identify bottlenecks, optimize them and catch regressions.

### 0.21.0 · Reusable APIs and macros from Sona

- [x] Review [Sona](examples/sona) for patterns other apps could use, including interruptible sheets and dialogs, scrolling titles, gesture handling and cancellation of background work.
- [x] Compare each candidate with [existing moi APIs](docs/runtime.md#choosing-a-helper). Move broadly useful behavior into the appropriate core library, keep media dependencies optional and leave player-specific decisions in Sona.
- [x] Add hygienic Scheme macros for repeated tasks such as coordinating timers and effects or composing animated controls. Document each with a before-and-after example.
- [x] Adopt the new APIs in Sona and exercise them in [Characters](examples/characters) and [Daybreak](examples/daybreak). Test expansion errors, interrupted transitions, reduced motion and keyboard input on Windows and Android.

### 0.22.0 · Opt-in Clojure-inspired syntax

- [x] Provide `(moi syntax)` as an explicit import. Expand hygienic macros into existing Chez Scheme and moi forms. Keep the standard reader, existing imports and ordinary Scheme code working unchanged.
- [x] Add `def`, `defn` and `fn` with bracketed parameter lists, optional docstrings and multiple arities. Use `case-lambda` for arity dispatch and make docstrings available in the REPL.
- [x] Support nested destructuring in function parameters and local bindings. Specify how to bind list and vector elements, remaining values and named model fields. Evaluate each source expression once.
- [x] Add `defstruct`, `defmodel`, `defview` and `defevent` for immutable records, models, views and event handlers. Reuse moi’s existing field checks, component identity and event semantics.
- [x] Provide the threading macros `->`, `->>` and `as->` and conditional bindings `when-let` and `if-let`. Document how Chez reads brackets and how to mix both styles in one library.
- [x] Publish equivalent examples in standard Scheme and `(moi syntax)`. Test both against the same behavior on Windows and Android, including macro hygiene, malformed patterns and ambiguous arities.
- [x] Compare the opt-in syntax with the original [Sona](examples/sona) player and verify equivalent playback.

### 0.23.0 · Native packages and optional media backends

- [x] Extend the [Scheme package manager](docs/libraries.md) with native packages. Keep existing source packages working. Support adding and removing dependencies through the CLI, pin versions and SHA-256 digests, and resolve only the current platform and ABI.
- [x] Specify a declarative manifest for native libraries, Scheme bindings, SDK compatibility, permissions, dependencies and license notices. Validate archives and conflicts before building. Avoid arbitrary install scripts.
- [x] Move the libmpv integration into an independently versioned first-party package. Use Sona as the first consumer, keep the platform playback API usable on its own and document migration for existing projects.
- [x] Test installation, cache reuse, upgrades, removal and live development on Windows and Android. Verify that unrelated apps download and ship no optional codecs and that a missing or invalid dependency fails with an actionable diagnostic.

### 0.24.0 · Plugin authoring and publishing

- [x] Scaffold Scheme, UI and native packages. Document the versioned C interface, lifecycle, event handling, drawing, cleanup and platform-specific sources.
- [x] Build a second native package outside the media stack and a reusable UI package. Exercise both in a real app on Windows and Android.
- [x] Validate and assemble reproducible publishing artifacts with a license, README and SHA-256 digest. Support installation from a local archive, HTTPS or a versioned GitHub release. Document how third parties publish independently.

### 0.25.0 · Package discovery and registry

- [x] Publish a versioned, searchable package index with SDK compatibility, supported targets, documentation, sources, licenses and immutable release pins. Allow independent registries.
- [x] Add CLI search, package details and installation by name or exact version. Resolve dependencies, check for conflicts and support explicit upgrades while keeping builds reproducible offline.
- [x] Publish browsable package documentation and a contribution guide. Test a new project from discovery through installation, build, update and removal on Windows and Android.

### 0.26.0 · Record access and field patterns

- [x] Prepare shared record reads for the application frontend. Read nested fields across library boundaries, evaluate each receiver once and report missing fields without exposing opaque records.
- [x] Extend the existing pattern macros with explicit field aliases and test nested patterns, rest bindings, collisions and compatibility with published Scheme code.

### 0.27.0 · Unified moi language specification

The [language specification](docs/language.md) builds on the [existing macros](docs/syntax.md) and keeps Chez Scheme as the native compiler and runtime. The [executable examples](tests/language) cover the program and library boundary.

**Readability is a design criterion for every new form.** Compare equivalent examples side by side. A reader new to Lisp should be able to identify where a value comes from, what appears on screen and which event an interaction sends. Prefer the simpler spelling when extra syntax obscures those answers.

- [x] Specify the application vocabulary and imports. Use `.moi` for new application code, `.sls` for Scheme libraries and `.ss` for scripts and legacy applications. Share procedures, records, values and events across the boundary. Keep framework internals in idiomatic Scheme.
- [x] Define one spelling for each declaration. Retain shared forms such as `let`, `if`, `cond`, `case`, `when`, `unless`, `and`, `or`, `map` and `filter`. Cover docstrings, multiple arities, threading, conditional bindings, immutable updates and event dispatch.
- [x] Specify compile-time errors for replaced forms in application source, including nested definitions. Provide equivalent functionality before retiring a spelling. Report the original file, line, column and suggested replacement.

| Purpose | moi application form | Scheme form to diagnose |
| --- | --- | --- |
| Values and named functions | `def`, `defn` | `define` |
| Anonymous and multi-arity functions | `fn`, multi-arity `fn` or `defn` | `lambda`, `case-lambda` |
| Records and immutable models | `defstruct`, `defmodel` | `define-record-type`, `define-model` |
| Views and event handlers | `defview`, `defevent` | `define-component`, `event-case` in handler definitions |

#### Namespace qualification

- [x] Choose one separator for imported names in `.moi` files. Compare `ui/button`, the existing `ui:button` convention and `ui::button` in the same view. Try `(ui/button task.title (key task.id) (on-click (list 'open task.id)))` to judge how easily readers can distinguish a library binding from a field read.
- [x] Resolve qualified names through declared imports. Check division `(/ width 2)`, existing identifiers such as `call/cc` and `call/1cc`, renamed imports, alias collisions and possible keyword literals such as `:name`. Preserve existing Scheme library prefixes during migration.

Use `/` for imported names, `.` for fields and a leading `:` for a literal symbol. Keep the familiar `?` suffix for predicates and `!` for effectful operations such as `save!`. This greeting uses [named view properties](docs/views.md).

```scheme
(defview greeting [user]
  (ui/text user.name
    (font-size 24)
    (font-weight :bold)
    (color :primary)))
```

#### Dotted field access and readable destructuring

- [x] Make `task.title`, `task.completed?` and nested reads such as `task.owner.name` first-class field access on records and models. Specify how to resolve fields across libraries, distinguish dotted names from field reads and diagnose unknown fields. Evaluate each receiver once. Keep updates explicit and immutable.
- [x] Prefer named parameters and dotted reads when several values have the same fields. For example, keep the point names visible throughout a distance calculation.

```scheme
(defstruct Point [x y])

(defn distance [start end]
  (let ([dx (- end.x start.x)]
        [dy (- end.y start.y)])
    (sqrt (+ (* dx dx) (* dy dy)))))
```

- [x] Support destructuring in function parameters and local bindings. Keep the shorthand for fields that retain their names. Evaluate an explicit alias such as `(fields Point [x as start-x] y)`, where field `x` becomes local `start-x` and `y` keeps its name. Compare it with plain dotted reads before settling the grammar. Test nested patterns, rest bindings, duplicate names and single evaluation.
- [x] Decide separately how vector literals, maps, keywords and booleans should work. Resolve the overlap between bracketed parameters and collection literals, and preserve the meaning of quoted data. Document which forms require reader support.

### 0.28.0 · Language frontend and migration

- [x] Implement a controlled application environment using hygienic macros. Expand `defn` and `defstruct` into their underlying Chez forms while rejecting those forms when handwritten. Test imports, aliases, prefixes, re-exports and rebinding. Preserve quoted symbols such as `'define` and legitimate macro expansions.
- [x] Implement dotted access and the agreed patterns with source locations intact. Use the standard Chez reader wherever possible. Isolate any necessary reader extensions to moi source and the application REPL.
- [x] Apply the same language rules to `moi check`, builds, tests, [hot reload and the application REPL](docs/development.md). Keep a separate low-level Scheme environment for framework development. Verify diagnostics and interoperation on Windows and Android.
- [x] Generate new apps in `.moi` and provide a migration tool that previews edits, converts unambiguous forms and flags cases for review. Keep existing Scheme projects and published packages working. Verify [Sona](examples/sona) against its original playback behavior and dependencies.

### 0.29.0 · Declarative UI ergonomics

Build on [`defview`](docs/syntax.md), [`container/with`](docs/ui.md), [controls](docs/controls.md), [theme tokens](docs/themes.md) and [spring motion](docs/motion.md). Keep the existing constructors, event dispatch and component identity rules.

- [x] Implement the same task card with today's API and with proposed shorthand. Use a checkbox, title, flexible space, favorite button, padding, rounded corners and a spring transition. Compare the source and macro expansions before choosing the syntax.
- [x] Use `task.title` and `task.completed?` in named properties for control values and pass `task.id` to event handlers. Support concise padding, corner radius, font size and weight overrides that compose with themes. Diagnose duplicate or unsupported properties at expansion time.
- [x] Infer keys for unambiguous static children. Keep explicit stable identities for dynamic collections and reordering. Test focus, text selection and animation continuity across insertion, deletion and hot reload.
- [x] Provide accessible icon buttons and simplify reusable components and conditional transitions. Test keyboard activation, interrupted motion and reduced motion. Verify that both task-card implementations produce the same events and accessibility semantics.

Import `(prefix (moi ui) ui/)` for the shorthand below. [Tasks](examples/tasks) implements the card with both APIs and includes each task title in the accessible names. The checkbox and star send the same ID to different handlers.

```scheme
(defview task-card [task]
  (ui/card
    (ui/row
      (ui/checkbox
        (checked task.completed?)
        (on-change (toggle-task task.id)))

      (ui/text task.title
        (font-size 16)
        (font-weight :medium))

      (ui/spacer)

      (ui/icon-button :star
        (selected task.favorite?)
        (on-click (favorite-task task.id))))

    (padding 16)
    (corner-radius 20)
    (animate :spring)))
```

### 0.30.0 · Performance on real devices

- [x] Establish [release baselines](docs/performance.md#0300-results) on Windows and a physical ARM64 Galaxy A34. Separate launch to first present, Chez startup and first scripted interaction. Record idle and peak memory, allocation rates and per-frame garbage collection time.
- [x] Complete the physical [renderer comparison](docs/renderer.md#0300) from 0.8.0. Compare the same Daybreak data, refresh rate and actions, check visual parity and report emulator results separately.
- [x] Trace Daybreak's calendar, scrolling and searching in Folio, and Sona's library over paused video. Report median and p95 frame work, slow frames and scripted response times.
- [x] Reduce boot asset processing and Folio search allocations. Trace rebuilds, layout and drawing. Bound text and geometry caches, reuse accessibility snapshots and avoid redundant clipping changes.
- [x] Adapt idle waits to SDL input and timer deadlines. Check idle loop frequency, wake latency, animation, playback and lifecycle handling.
- [x] Publish repeatable [release tests](docs/performance.md#reproduce-the-comparison) and regression budgets per device and workload.

Follow-up measurements continue in [0.39.0](#0390--windows-and-android-performance).

### 0.31.0 · Editor support and diagnostics

- [x] Build a [language server](docs/language.md#language-server) using the moi frontend. Provide completion, go-to-definition, references, hover documentation and signature help across `.moi` files, imported Scheme libraries and installed packages. Resolve renamed and prefixed imports.
- [x] Offer field completion after `task.` when its record or model is known. Navigate from `task.completed?` to its declaration and distinguish missing fields from unresolved receiver types.
- [x] Report frontend diagnostics as developers edit, suggest canonical forms and expose SDK macro expansions. Share rules with the CLI and reserve application macro evaluation for `moi check`.
- [x] Add `moi fmt` and `moi lint` with check modes for CI. Preserve comments, grouping and quoted data. Test formatting idempotence across the examples.
- [x] Ship [VS Code and Zed extensions](docs/editors.md) using the same server. Verify navigation from an application to a Scheme dependency and back in VS Code and live diagnostics in Zed.

### 0.32.0 · Visual development tools

- [x] Extend the [live inspector](docs/development.md#pick-a-control) with on-screen element selection, layout bounds and constraints. Select a control on Android or Windows and jump to its original source in the editor.
- [x] [Preview individual components](docs/development.md#preview-a-component) with sample models, screen sizes and themes. Try temporary property edits and reset them without changing application data.
- [x] [Visualize reactive dependencies](docs/development.md#trace-a-rebuild) and show which state change triggered a rebuild. Connect the graph to a frame timeline showing update, layout, drawing and GC costs.
- [x] Add [slow-motion playback](docs/development.md#slow-down-motion) for animations. Keep previews, editing hooks and inspection services out of release builds.

### 0.33.0 · SDK installation and build speed

- [x] Add [host measurements](docs/build-speed.md) for clean installation, first build, single edits, live update compilation and disk use. Exercise the benchmark on Windows and in the Linux and macOS host matrix.
- [x] Cache compiled libraries by source, dependencies, compiler, flags and target. Compile independent work in parallel. Verify that changes to macros and native packages invalidate all affected outputs.
- [x] Offer a verified Windows x64 toolchain with release library objects for Windows and both Android ABIs. Retain source builds, download platform tools on demand and support [per-project SDK pins](docs/projects.md#pin-a-project-to-an-sdk).
- [x] Move the Windows bundle test and emulator helper to PowerShell. Use [Chez Scheme for dependency planning](tools/plan.ss) and keep the one-line shell and PowerShell installers.

Build-time measurements continue in [0.39.0](#0390--windows-and-android-performance).

### 0.34.0 · Optional packages and discovery

- [x] Deliver [moi-icons, moi-forms, moi-i18n and moi-test](https://github.com/moi-meta/moi-registry/blob/main/PACKAGES.md) through the public package interface. Use them in Sona, Daybreak and Folio. Exercise all six independent packages in the [release fixture](tests/integration/ecosystem.ss).
- [x] Distribute [declared package assets](docs/libraries.md#package-assets) under package namespaces. Exclude unused assets and test-only dependencies from applications. Validate batch updates and offline builds.
- [x] Publish charts and Markdown as explicit previews. Use existing canvas drawing and UI tree primitives. Keep the existing image decoder, texture cache, mpv playback and glass rendering available through their current interfaces.
- [x] Publish a searchable [package explorer](https://moi-meta.github.io/moi-registry/) and [independent static registry](https://github.com/moi-meta/moi-registry) on GitHub Pages. Publish versioned, checksummed ZIPs on GitHub Releases. Support contributions from independent authors.

See [optional packages](#optional-packages) for future work outside the 1.0 release criteria.

### 0.35.0 · Reusable UI primitives

- [x] Give declarative views the `(moi ui)` library and put lower-level layout and runtime APIs in `(moi container)`. Use `ui/` and `container/` throughout the SDK.
- [x] Share placement, local painting, interaction state, root animation lookup and grapheme-safe text fitting across Sona and Daybreak.
- [x] Let keyed panels finish their exit motion before unmounting. Test interrupted transitions, focus, input and reduced motion.

### 0.36.0 · Native plugin capabilities and module isolation

- [x] Link camera and gamepad code only for apps using those modules. Preserve the clipboard and existing imports.
- [x] Support declared Windows C++ sources, system libraries, Android Java sources and resources. Validate paths and targets without running package build scripts.
- [x] Publish the playback provider interface and test it alongside the original ABI.

### 0.37.0 · Independent package releases

- [x] Publish Spectrum, Swatches and mpv from separate repositories. Retain the original SDK pins and immutable registry entries.
- [x] Update Palette and Sona. Verify upgrades, offline rebuilds, removal and native distribution on Windows and Android.

### 0.38.0 · Readable imports

- [x] Give `moi/ui` the named controls and `moi/view` the view tree and application loop. Keep existing container imports working for applications and pinned packages.
- [x] Infer namespaces from paths, support `path:alias`, `open` and `only`, and share the rules across builds, editors, preview and REPL.
- [x] Update the starter, migration tool and examples. Check examples for one-letter namespaces and verify release builds on Windows and Android.

### 0.39.0 · Windows and Android performance

- [x] Measure [launch through the first visible window on Windows and first present on ARM64](docs/performance.md#launch-and-frame-times). Investigate the 200 ms and 500 ms goals respectively.
- [x] Separate [submission and synchronization costs in Sona](docs/performance.md#sona-over-paused-video) over paused video. Check compositor buffer latches and input latency in a system trace.
- [x] Measure [idle energy on battery](docs/performance.md#idle-energy-on-battery) with longer, controlled runs.
- [x] Profile whole-program compilation and Android packaging. Repeat [release builds, single edits and live save-to-paint measurements](docs/build-speed.md#windows-and-android-build-times).

Daybreak reached 357 ms on Windows and 645 ms on ARM64 with the faster renderer on each device. On the A34, narrowing Chez boot writes brought Sona's launch down to 555 ms. Batching GPU state changes and reusing filtered backdrops lifted title scrolling from 32.5 to 55.3 FPS. The traces accounted for every numbered buffer submitted but lacked per-frame display deadlines.

### 0.40.0 · Linux desktop preview, reactive declarations and build cleanup

- [x] Add `defsignal`, `defcomputed`, `defmemo` and tracked `@name` reads. Cover the [signal counter](examples/signals.moi) and Reading Log in the docs and both editor clients.
- [x] Add a [Linux x64 desktop target](docs/linux.md) with a native Chez kernel, SDL3, Pango and AT-SPI. Keep the desktop toolchain independent of Android downloads.
- [x] Run extracted Counter, Tasks and Characters releases on [Ubuntu 24.04](https://github.com/moi-meta/moi/actions/runs/49505529934). Check X11 input, Unicode text, AT-SPI actions, live changes, the REPL, SDL_GPU with software Vulkan and a first frame on headless Wayland. Verify packaged fonts with two typefaces from Daybreak.
- [x] Run all three release apps under [WSLg](docs/linux.md#check-graphics-under-wslg) with Wayland and X11. Verify AT-SPI actions and check the active graphics device. Mesa's D3D12 driver used the Quadro P3200 for OpenGL. The default OpenGL and Vulkan paths used software rendering on the test machine.
- [x] Add [`moi clean`](docs/projects.md#clean-build-outputs) with a size preview, target selection and explicit cache cleanup. Limit cached programs and discard temporary benchmark and packaging builds while preserving results.
- [x] Run Daybreak and Sona from extracted Linux releases. Check pinned forms, icons and test packages, native playback providers, HTTP, WebSockets, metadata and embedded covers. Verify [mpv 2.1.0](https://github.com/moi-meta/mpv/releases/tag/v2.1.0) with upstream mpv 0.41.0 on Linux x64, Windows x64 and both Android ABIs.

### 0.41.0 · macOS desktop

- [x] Build and run extracted Counter, mascot, Tasks, Characters, fonts and effects releases on [Apple silicon and Intel GitHub runners](https://github.com/moi-meta/moi/actions/runs/49631548786). Record [desktop and Android host measurements](docs/build-speed.md#hosted-macos-desktop-builds).
- [x] Verify ad-hoc signed bundles, Cocoa window and input behavior, Core Text, accessibility actions, Metal effects and software fallback. Physical Retina displays, live IME sessions and VoiceOver still need hands-on testing.
- [x] Document [native plugin requirements](docs/plugins.md#platform-sources) and test an Objective-C plugin on both CPUs. Keep [xtool](docs/macos.md#cross-compilation) as a candidate for iOS work and use native Macs for desktop verification.

### 0.42.0 · Trace a running UI element back to its source

- [x] Extend the 0.32.0 picker from a control's definition to the exact call site that created the selected instance. Show the owning component, key, source file and line. Let developers follow a macro-generated control back to the form they wrote.
- [x] Support mouse clicks and touch in inspection mode without activating the underlying control. For custom drawing, link to the owning painter and let authors identify individual drawn regions.
- [x] Pick a repeated task in [Daybreak](examples/daybreak), follow it into the editor, then repeat after reordering the list and reloading the view. Verify that source locations stay accurate.

### 0.43.0 · Portable tooling in Chez Scheme

- [x] Run the same Chez CLI on Windows, Linux and macOS. Reserve native shell scripts for bootstrapping the pinned compiler and thin launchers. Never install PowerShell on Unix or require Bash on Windows.
- [x] Move project creation, configuration, SDK selection, package verification, compilation, caching, cleanup, tests, live tools and release builds into Scheme. Pass arguments directly to platform compilers, signing tools and device utilities.
- [x] Exercise checkout and installed commands, both editor integrations, offline packages and release builds with no cross-platform shell dependency. Keep the installation guides and CI in sync.

### 0.44.0 · Integration tests in Chez Scheme

- [x] Share assertions, bounded subprocesses, temporary projects and failure reporting across suites. Exercise the installed command and real tools with spaces and Unicode in paths.
- [x] Move compiler, editor, live development, package, release, performance and device integration checks into Chez. Keep platform adapters small and test native shell activation in the relevant shell.
- [x] Run the migrated suites in CI and document how to run each one locally. Check both success and failure paths, including corrupt files, rollback, timeouts and cleanup. Prioritize release builds.

[The integration runner](docs/testing.md#integration-runner) now covers the former PowerShell and Python fixtures and desktop release tests. The standalone shell checks exercise installation and shell activation.

### 0.45.0 · Native architecture and capability contracts

- [x] Separate the runtime, rendering, input, text, accessibility, platform adapters, plugin host and optional services. Keep existing application imports and ABI 1 headers compatible.
- [x] Publish a platform matrix and provide `moi/system` queries for supported, experimental, unavailable and unimplemented capabilities. Distinguish platform support from what an app linked.
- [x] Exercise the contract on Windows, Android, Linux and both Mac architectures. Verify optional module isolation in release builds and keep existing examples working.

The [platform matrix](docs/capabilities.md) tracks support by target. The [release probe](tests/integration/capabilities.ss) checks the API and executable with and without database and gamepad imports. [Native module boundaries](native/README.md) now separate playback from the metadata package that provides artwork.

### 0.46.0 · Media packages and a general plugin ABI

- [x] Put public `moi_` headers in [`native/include/`](native/include/) and keep the [plugin manager](native/plugins/plugin_manager.h) private. Preserve ABI 1 include names and check the boundary in package builds.
- [x] Move playback and metadata, including embedded artwork, into independent packages. Keep playlist and subtitle policy in the player. Preserve existing users through a documented migration.
- [x] Replace the playback-specific plugin slot with versioned provider contracts. Test ABI 1 compatibility and independent packages. Migrate Sona and compare release size and behavior.

### 0.47.0 · Windows, displays and documents

- [x] Support [window state, fullscreen, multiple windows, monitors, scaling, orientation and display changes](docs/windows.md). Desktop apps can add canvas windows. Android uses its activity window.
- [x] Add reusable [open, save and folder dialogs, standard directories and document handles](docs/documents.md). Handle cancellation, Android URI access and persisted grants. Exercise the APIs in [Sona](examples/sona) and [Tally](examples/tally).

### 0.48.0 · Networking parity and system integration

- [x] Complete macOS HTTP and WebSocket support and run the same transport, cancellation and error tests on every target.
- [x] Unify permission outcomes, appearance and accessibility preferences, locale and URL handling. Define fallbacks when hardware or platform policy limits an operation.

### 0.49.0 · Notifications, sharing and desktop integration

- [x] Add [notifications and sharing](docs/integration.md), [Android media controls](docs/media-session.md), clipboard HTML and desktop drops. Exercise cancellation and permission denial.
- [x] Provide [desktop menus, context menus and tray actions](docs/integration.md#desktop-menus). Document mobile alternatives and unsupported states.

### 0.50.0 · Cross-platform conformance and SDK stabilization

- [x] Run [shared release probes](docs/capabilities.md#conformance-checks) across all supported platforms. Track missing implementations separately from hardware limits and check the published matrix in CI.
- [x] Review [compatibility and remaining gaps](docs/capabilities.md#compatibility-in-0500), release packaging, startup and size. Measure Daybreak, Folio, Sona and Tally and enforce [release budgets](docs/performance.md#automated-release-checks) in CI.

### 0.51.0 · Platform hosts and independent packages

- [x] Move Android packaging and the four OS adapters into `platforms/`. Keep the common native runtime and plugin contracts shared. Build the examples through the CLI without any user-managed platform code.
- [x] Remove bundled package sources. Keep a registry snapshot for offline discovery, migrate package guides to the registry and verify existing 1.0.0 pins against immutable release archives. Test first use, offline reuse and corrupt downloads.

### 0.52.0 · Structured concurrency and messaging

- [x] Publish `moi-channels` as an independent Chez Scheme package. Support bounded and rendezvous channels, closing, timeouts, select, cancellation scopes, supervised tasks, pipelines and publish/subscribe.
- [x] Connect subscriptions to the app event loop without blocking UI or filling the four-worker queue with waiting receivers. Exercise cancellation, backpressure, shutdown and real application behavior in release builds.

### 0.53.0 · Low-latency sound effects

- [x] Publish `moi-sound` as an opt-in native plugin using SDL3 behind a backend-independent Scheme API. Support preloading, overlapping voices, volume, pitch, panning, looping, fades, sound groups and resource cleanup.
- [x] Demonstrate optional completion sounds in Daybreak. Verify mixing, foreground changes, cleanup, package isolation and release behavior across platforms. Leave spatial audio and more advanced mixing open to another backend.
- [x] Align the package and repository names for moi-mpv, moi-spectrum and moi-swatches. Upgrade Sona, Palette and editor support while keeping old versions installable.

### 0.54.0 · Downloadable examples

- [x] Generate project-specific instructions for coding assistants and provide offline guides through `moi docs`.
- [x] Port the remaining dependencies of Sona, Palette, Daybreak and Folio. Check Linux x64 and both Mac architectures.
- [x] Include every example in each of six release archives. Document each download at the top of the release and cover all archives with signed checksums.

### 0.55.0 · Language ergonomics and pattern matching

- [x] Merge application models into `defstruct` with bare required names, default pairs, checked named construction, positional construction and immutable updates.
- [x] Support typed brace patterns in bindings and views. Add nested patterns, guards and wildcards to `match` and event handlers. Keep source locations and single evaluation.
- [x] Simplify message callbacks and range limits. Improve assertion diagnostics and check native signatures.
- [x] Migrate projects, examples, documentation and starter guidance. Update the language server, formatter, VS Code and Zed. Verify release builds on every supported target.

### 0.56.0 · Readable event handlers and match clauses

- [x] Start event clauses with `on`, introduce optional guards with `when` and separate patterns from results with `=>`. Use the same guards and arrows in `match`.
- [x] Keep ordered dispatch, single evaluation, destructuring, multiple body expressions and effects. Diagnose malformed clauses at the source.
- [x] Migrate existing programs, examples, starter projects and guides. Teach the formatter, language server, VS Code and Zed the new structure.

### 0.57.0 · Scrolling, viewport insets and responsive content

- [x] Give scroll views and lazy columns themeable overlay indicators with automatic, always visible and hidden modes. Support both axes, nested panes, RTL, wheel routing, thumb dragging, cancellation, touch fading and reduced motion. Stop requesting frames when idle.
- [x] Add scrollable content padding so the final control can clear system UI without spacer rows. Keep clipping, hit testing, keyboard reveal and accessible bounds consistent.
- [x] Expose system bars, display cutouts, gesture regions and keyboard insets separately in logical units. Rebuild on changes, including changes that leave the safe rectangle unchanged. Document platform fallbacks and exercise edge-to-edge layouts.
- [x] Establish a reproducible synthetic dense table and sidebar workload for text performance. Update examples, editor help and guides alongside each milestone.

### 0.58.0 · Text rendering performance and measured virtualization

- [x] Measure cold and warm opens and scrolling, with frame percentiles, measurement and texture cache activity, rasterization, uploads, eviction causes and memory bounds. Compare alternatives on the same workload. Preserve shaping, mixed emoji, RTL and image performance.
- [x] Extend lazy columns with estimated and measured heights, indexed offsets, bounded mounting and stable anchors as width, content, typography and language change. Keep fixed extents efficient and one accessible row per logical item.
- [x] Exercise scrolling, filtering, resizing, focus and copying with wrapped records. Evaluate two-axis virtualization and pinned headers for a future optional table package.

### 0.59.0 · Advanced controls, overlays and motion consistency

- [x] Add direction-aware leading and trailing field content with shared focus styling. Keep selection, clear actions, caret, IME placement and accessibility aligned. Use it in search controls.
- [x] Coordinate stationary fading backdrops and interruptible panel entry and exit for dialogs, drawers and sheets. Isolate input, handle Back, restore focus and honor reduced motion.
- [x] Exercise page and tab changes at 100%, 125%, 150% and 175% scale, including reversal and the final settled frame. Keep related content together during motion.
- [x] Provide foreground screen-awake requests with independent owners and a normal application quit request. Document platform behavior and test lifecycle cleanup.

### 0.59.1 · Desktop title bars

- [x] Support app-drawn title bars with OS dragging, space for interactive controls, resizing and a system fallback. Preserve native window buttons on macOS.
- [x] Integrate the header into Sona, keep both rounded ends of the window controls visible at fractional scale and hide the header during fullscreen video.

### 0.60.0 · Distribution flavors and Android view providers

The [distribution guide](docs/distribution.md#distribution-flavors) and [native view contract](docs/native-views.md) describe the SDK-owned build and Android host. SDL owns its surface and event loop. Android owns the child views and their UI thread.

- [x] Resolve a named distribution and build mode before compiling. Reuse project pins and isolate outputs, assets, configuration, signing and editor lookups. Keep unflavored apps working. Select one graph per invocation so desktop builds need no Android tools.
- [x] Let selected plugins describe Android requirements as data. Use the SDK Gradle project for transitive Maven resolution, application-approved repository groups, reviewed artifact locks, manifest merging and offline packaging. Reject conflicting inputs and keep scripts out of plugins.
- [x] Mount keyed Android providers after SDL has a surface. Reuse tree layout, clipping and event wakeups. Separate inline placement from edge docking. Retain the C ABI for existing plugins and give Java views an activity-scoped host with bounded, generation-checked delivery.
- [x] Exercise [independent synthetic packages](tests/fixtures/distributions/README.md) in one shared app. Inspect both Android ABIs, APK and AAB contents, Windows isolation, inactive dependencies, lifecycle, insets, RTL, keyboard and stale callbacks. Document the [verified limits](docs/testing.md#distribution-and-native-view-checks). Store rules and commercial SDKs stay in independent packages.

### 0.61.0 · Unified testing and package cleanup

- [x] Ship [moi/test](scheme/moi/test.sls) for functions and [moi/test/screen](scheme/moi/test/screen.sls) for headless interaction tests. Share setup and assertions in one file. Cover table rows, cleanup, source locations, failure reporting and name filters.
- [x] Migrate the framework suites, example tests and generated starter. Document the workflow and teach the shared language server, VS Code and Zed about the test forms.
- [x] Remove the old SDK package source and superseded package names from the CLI and catalog. Document [migration](docs/libraries.md), keep retained pins intact and group releases under one page per package.

### 0.62.0 · Ecosystem modernization and file handling

- [x] Support user-selected [file handlers](docs/projects.md#open-files-from-the-operating-system) on desktop and Android. Preserve deep links and deliver file opens after resume.
- [x] Update [Sona](examples/sona) with immediate fullscreen controls, three tap zones, video display ownership, embedded search actions and accessible modal dialogs.
- [x] Add offset viewports, focus and accessibility queries to [screen tests](docs/testing.md#testing-an-app). Use production controls in tests and include Palette, Tally and package test starters.
- [x] Expose build versions for About screens, update both editor clients, migrate active packages to current view imports and detect retired application imports.

### 0.63.0 · Build isolation and runtime stability

- [x] Isolate release staging by application, serialize writers to shared destinations, verify compiled programs and publish complete artifacts atomically.
- [x] Bound suspended and overloaded event delivery. Add `async/flush` for pending writes on orderly shutdown, adopt it in [Folio](examples/folio) and document it in both editors.
- [x] Wake idle renderers when a plugin requests a redraw. Update [moi-mpv](https://github.com/moi-meta/moi-mpv/releases/tag/v3.1.1) and preserve callback polling for plugins that need it.
- [x] Stop [Sona](examples/sona) after a shuffled pass when repeat is off. Reconcile stale Windows file associations and protect the active Linux registration.
- [x] [Stress test](docs/testing.md#host-tests) competing releases, suspend and resume, dispatch floods, interrupted writes, subscription replacement, redraw bursts and file handler upgrades.

### 0.64.0 · Runtime correctness and scaling

- [x] Preserve each [shutdown write](docs/async.md#finishing-a-write-on-exit) result until its flush. Restrict new work to the requested job and its lane predecessors. Run every subscription cleanup and preserve the original error.
- [x] Give workers and subscriptions fair turns as space opens in a full dispatch queue. Stress sustained traffic, paused lanes and terminal result delivery.
- [x] Restore rejected [field edits](docs/ui.md) before paint, including selection and undo history. Cover identical models, composition and hidden fields.
- [x] Keep grid dimensions nonnegative through fractional resizes in both directions. Index large layouts and wide reactive computations while preserving paint order and first-read order.
- [x] Check [release scaling](docs/testing.md) and controlled fields on Windows and Android. Cover all example exports in the [editor tests](docs/editors.md) and document Sona’s remaining helpers.

### 0.65.0 · Android release size

- [x] Enable R8 code optimization and resource shrinking by default in the SDK’s [Android release builds](docs/distribution.md) for APKs and app bundles. Leave debug builds and live development unchanged.
- [x] Add targeted keep rules for JNI entry points, callbacks, classes loaded by name and resources looked up dynamically. Honor library consumer rules and document how plugins declare additional rules. Retain the mapping file for each release to decode crash reports.
- [x] Add [release regression tests](docs/testing.md) on ARM64 and x86_64 for apps with and without native plugins. Check cold start, pause and resume, native callbacks, resource loading and isolation between store flavors.
- [x] Compare matched ARM64 builds of a private Myket app. The APK fell from 13,903,162 to 9,551,588 bytes (31.3%). Compressed DEX saved 3,484,580 bytes and Android resources saved 773,624 bytes. Check offline reference content, demo banners, billing integration and simulated Pro restoration. Live transactions require a licensed test account.

### 0.66.0 · Persistent Android optimization settings

- [x] Support `androidOptimization` in [moi.json](docs/projects.md). Keep minification, resource shrinking, obfuscation and optimization enabled by default for Android releases.
- [x] Merge project, flavor and release settings by field. Validate booleans and catch misspellings before invoking Gradle. Preserve the one-build `--no-shrink` override.
- [x] Exercise APK and bundle output, mapping retention, cached rebuilds and store isolation in [regression tests](docs/testing.md). Check a private Myket app with real assets and a dedicated release certificate.

### 0.67.0 · Automatic UI identity

- [x] Generate stable private keys for static children by kind and occurrence during macro expansion. Preserve explicit IDs and require an item key in `ui/each`.
- [x] Show automatic keys in the live inspector. Update the [starter](tools/starter/), examples, [guides](docs/views.md) and shared help for VS Code and Zed.
- [x] Test repeated and nested controls, aliases, collisions, live reload, selection, captured presses and motion. [Benchmark](tests/identity-bench.ss) compilation, allocation and reconciliation against 0.66.0.

### 0.68.0 · Redefine a function in a running app

- [x] [Replace a function](docs/development.md#try-one-function) from VS Code, Zed or the REPL. Recompile project callers and explain when to reload or restart.
- [x] Switch compatible code between frames. Preserve the model, focus, scroll position and timers. Keep the last accepted definition on compilation or validation failure. Support undo and explicit save.
- [x] Change a reducer, a view and an imported helper on Windows and the Android x86_64 emulator. Verify the next event uses the new behavior in the same process without repeating the startup event.

### 0.69.0 · Inspect and rewind application state

- [x] Record a [bounded, opt-in history](docs/development.md#what-gets-recorded) of event tags and detached snapshots. Show changed fields and support explicit top-level field exclusions.
- [x] Pause delivery and display a selected model from the CLI, REPL or editor. Resume from the live head or branch with fresh queues. Document [timers, pending work and late results](docs/development.md#what-happens-to-effects).
- [x] Use recorded models without repeating effects. Explain why rewinding cannot undo file writes, database commits or network requests. [Test a Folio edit and an asynchronous save](tests/history.ss) without writing twice.

### 0.70.0 · Experiment with animations through the REPL

- [x] Select a live axis or named channel by component and key or by node ID. Inspect its value, target, velocity and curve, then change spring parameters, easing or duration from the [REPL](docs/development.md#tune-one-animation).
- [x] Pause, step, scrub, replay and retarget motion without restarting the app. Reset temporary overrides or copy the resulting [motion settings](docs/motion.md#tune-a-running-animation) into application source. Offer playback controls in both editors.
- [x] [Test Daybreak’s calendar transitions](tests/motion-lab.ss) headlessly. Tune the opening spring, reverse it midway, check continuity and reduced motion, then compare the copied curve with the live preview on a second tree.

### 0.71.0 · Author declarative language extensions

- [x] [Author a hygienic Chez macro](docs/extensions.md) with opt-in imports, a scoped binding and executable examples using the standard reader.
- [x] Resolve `moi-editor.json` from the pinned archive for hover, signatures, completion, formatting, diagnostics and local definitions in VS Code and Zed. Check inspector navigation through a renamed macro in a separate library.
- [x] Ship help in all 17 active packages. Use [field validation](https://github.com/moi-meta/moi-forms/releases/tag/v0.3.0) in Daybreak and the Report test app. Exercise channel bindings, hygiene, single evaluation, equivalent procedures and malformed forms in [integration tests](tests/integration/extensions.ss).

## Phase 1 · Finish the framework design

### 0.72.0 · SDK identity and package compatibility

The [0.71.0 registry](https://github.com/moi-meta/moi/blob/v0.71.0/registry/registry-v1.json) contains 53 releases across 17 packages. All specify an exclusive SDK upper bound of `1.0.0`. A probe of the [resolver](tools/cli/registry.ss) accepted 53 of 53 by SDK range at 0.71.0, accepted zero at 1.0.0 and raised a comparison error at `1.0.0-rc.1`. All ten current native manifests also exclude 1.0. Changing the catalog alone cannot fix those archives.

- [ ] Give the SDK one platform-independent version source. [SDK selection](tools/cli/project.ss) currently reads Android's Gradle file. Keep app versions, Android version codes, editor versions and native ABI revisions independent. Preserve selection of older installed SDKs.
- [ ] Apply SemVer precedence consistently to SDK selection, package ranges, installation, project pins and release tooling. Test numeric prerelease identifiers, stable versus prerelease ordering, build metadata, invalid versions and both ends of a range. Keep stable installs the default and require explicit selection of candidates.
- [ ] Fix the [plugin generator](tools/cli/libraries.ss) so it cannot produce an empty SDK range at 1.0. Check native manifests, advertised targets, exact transitive requirements, flavor pins and [legacy media dependencies](tools/cli/artifacts.ss) together. Explain which pin prevents an upgrade and how to resolve it.
- [ ] Rehearse the upgrade from `0.71.0` through `1.0.0-rc.1`, `1.0.0` and `1.0.1` in an isolated catalog with Scheme-only, native, dependent and Android flavor packages. Include a deliberately incompatible plugin. Test a fresh install, offline restore, failed update, rollback and reopening the original project with its pinned SDK.
- [ ] Preserve every published tag, ZIP and checksum. Use new package versions for revised manifests. Record which packages need migration in 0.80.0 and which SDK and ABI combinations need testing before widening their supported ranges.

### 0.73.0 · Unified declarative UI

The [named-property library](scheme/moi/ui.sls) exports 11 forms in 0.71.0, while [moi/view](scheme/moi/view.sls) exports 128 bindings. A scan of Daybreak, Folio, Sona and Electronics Toolbox found no direct `ui/` calls in their application code. They rely heavily on `view/`, tree operations and custom painting. Distinguish intentional artwork from boilerplate by migrating ordinary screens first.

- [ ] Make `moi/ui` the natural entry point for composing screens. Document how `moi/view` runs and modifies them, how `moi/view/tree` supports low-level inspection and tests, and when [canvas](docs/canvas.md) painting is appropriate. Keep one element tree and one event model.
- [ ] Extend named properties to stacks, scrolling, lazy lists, common controls, fields, overlays and reusable components. Make sizing, alignment, spacing, styling, focus, gestures, accessibility, motion and event callbacks consistent. Preserve automatic identity for static children and stable keys for dynamic collections.
- [ ] Compare equivalent screens expressed both ways. Test single evaluation, macro hygiene, useful source locations, duplicate properties, focus across reorders and fine-grained invalidation. Measure compile time, allocations and rendering cost.
- [ ] Migrate representative settings, task editing, search and library screens. Keep Sona's media surfaces, Daybreak's illustration and Electronics Toolbox's diagrams customizable. Publish before-and-after examples, update the starter and check hover, completion, formatting and diagnostics in both editors.

### 0.74.0 · Complete application controls

A developer should be able to build a data-entry screen without implementing basic interaction, validation and keyboard behavior repeatedly. Review [existing controls](docs/controls.md) and real app workarounds before adding new public names.

- [ ] Cover segmented controls, chips, list tiles, selectable lists, autocomplete, searchable comboboxes, anchored menus, popovers, expandable sections and accordions.
- [ ] Support number fields and steppers, dividers, badges, avatars, wrapping layouts and consistent empty, loading and error states. Prefer composition when existing elements already supply the behavior.
- [ ] Coordinate validation, submission, pending state, error messages, focus and scrolling to the first invalid field. Reuse the optional [forms package](https://github.com/moi-meta/moi-forms) for validation rules. Keep application policy in the app.
- [ ] Test a complete form on narrow and wide layouts with touch, keyboard and mouse. Check interrupted transitions, dismissal, disabled controls and focus restoration. Preserve overlay scrollbars without reserving layout space.
- [ ] Keep default styling distinctively moi and replaceable. Exercise custom themes, light and dark modes, high contrast, large type, reduced motion and reduced transparency.

### 0.75.0 · Text and internationalization

Grapheme handling, shaping and composition already exist. The remaining risk is disagreement between what users see, where the caret moves and what the platform input method edits.

- [ ] Exercise Persian and Arabic mixed with English, punctuation and numbers. Verify soft wrapping, bidirectional selection, caret hit testing, deletion, clipboard operations and undo across direction changes.
- [ ] Test Chinese, Japanese and Korean input methods on real hosts. Cover preedit, candidate placement, commit, cancellation, focus changes and software keyboard insets. Check touch selection handles, desktop shortcuts, emoji sequences, fallback fonts and system font scaling.
- [ ] Keep shaping, layout direction and editing in the framework. Expand [moi-i18n](https://github.com/moi-meta/moi-i18n) independently for locale fallback, plural rules and number and date formatting. Document supported locales and fallback behavior.
- [ ] Run reference strings through unit tests and native editing sessions. Verify that Folio and bilingual forms preserve text through editing, saving, reopening, resizing and switching locales.

### 0.76.0 · Accessibility and interaction

The current [accessibility bridges](docs/ui.md#accessibility) expose a flat reading order. Windows uses MSAA and Android exposes virtual nodes. The [native interface](native/accessibility/access.h) needs richer semantics for groups, text editing and assistive actions.

- [ ] Represent semantic groups, labels, descriptions, values, validation errors, selection, text ranges and announcements. Keep identities stable across lazy list reuse, modal changes and layout updates. Hide decorative and inactive content.
- [ ] Improve Windows UI Automation support and Android accessibility actions. Support direct field editing, selection, scrolling and value changes where the host permits them. Preserve password masking and ignore stale actions.
- [ ] Define keyboard traversal, visible focus, shortcuts, activation, dismissal and focus return for dialogs, menus, sheets and nested controls. Respect contrast, motion and text-size preferences.
- [ ] Pair automated platform checks with actual Narrator and TalkBack sessions. Complete a form, correct an error, navigate a long list and dismiss a modal with each reader. Repeat the desktop workflow using only the keyboard.

## Phase 2 · Production engineering

### 0.77.0 · Runtime resilience

Bounded queues, cancellation, transactional migrations and [navigation restoration](docs/navigation.md#restoration) give us a foundation. Test how they behave together when the OS interrupts an operation or storage fails.

- [ ] Exercise Android backgrounding, process reclamation, rotation, permission revocation and foreground redraw while idle. Restore the last committed state without replaying purchases, saves or network writes.
- [ ] Interrupt database transactions, migrations and preference writes. Simulate full storage, corrupt settings and unavailable documents. Preserve recoverable data, report the failure and offer a deliberate recovery path.
- [ ] Stress worker saturation, cancellation, blocked I/O, shutdown deadlines, late results after navigation and repeated subscription replacement. Check fairness, bounded memory, cleanup and duplicate delivery.
- [ ] Exercise renderer reset, GPU resource recreation, rapid resize and display changes. Track memory, threads, handles, textures and subscriptions during sustained use and repeated open/close cycles.
- [ ] Review [callback failure handling](docs/runtime.md#failures). Define where a failed operation can safely return an error to the model. Keep termination and diagnostics for unsafe partial frames. Test cleanup and preserve the original failure when cleanup also fails.

### 0.78.0 · Performance and build speed

Use [release workloads](docs/performance.md#release-workloads) and [build measurements](docs/build-speed.md#windows-and-android-build-times) to establish fresh baselines. The targets below are proposed engineering goals. Publish actual results and explain misses before adopting thresholds for CI.

| Workload | Proposed target |
| --- | --- |
| Unchanged incremental build with prepared tools | Under 500 ms |
| Small edit to a Windows build | Under 2 seconds |
| Small edit to an Android build | Under 5 seconds |
| Save to a visible live update | Under 300 ms |
| Simple scrolling at 60 Hz | 95th percentile frame time within 16.67 ms |
| High-refresh scrolling on 120 Hz reference hardware | 95th percentile approaching 8.33 ms |
| Idle screen | No unnecessary continuous rendering |

- [ ] Separate process launch, Chez initialization, renderer setup, first presentation and first usable interaction. Recheck Daybreak's Windows SDL GPU launch and Folio's search latency under matched conditions without competing GPU workloads.
- [x] [Sona's earlier A34 Library fix](docs/performance.md#sona-052-on-the-galaxy-a34) reduced opening p95 from 49.26 to 14.91 ms. Median title scrolling reached 7.96 ms. These are historical measurements.
- [ ] Remeasure opening and dismissal, artwork-heavy scrolling, flicks and active video decoding. Report median and tail latency, missed display deadlines where available, memory, allocations, GPU resources, package size and idle energy. Distinguish app frame cadence from displayed frames.
- [ ] Profile unchanged Android builds, Gradle work, native setup, Scheme compilation, cache reuse and packaging independently. Verify that changed dependencies invalidate cached outputs and offline rebuilds still work.
- [ ] Automate regression checks on repeatable workloads. Record CPU, device, refresh rate, renderer, profile, sample counts and cache state. Keep debug probes, translated emulator runs, hosted runners and physical release measurements separate.

### 0.79.0 · Developer experience and distribution

A developer new to Scheme should be able to install moi, correct a mistake, upgrade an app and ship it using the documentation alone.

- [ ] Improve compiler and macro errors with source spans, expected forms and suggested corrections. Make VS Code and Zed honor project SDK selection. Add safe rename, import assistance and missing-package suggestions through the shared server.
- [ ] Expand project templates and onboarding. Generate a searchable API reference from the same signatures, examples, limitations and package metadata used for hover. Check the published examples against their implementations.
- [ ] Explore `moi doctor --project .`, `moi upgrade --dry-run`, `moi api diff` and `moi release check`. These are proposed interfaces. Reuse existing CLI checks and preview file changes, dependency conflicts and rollback options before applying an upgrade.
- [ ] Check application identity, version codes, signing and certificate continuity, selected flavors, permissions, shrinker outputs, diagnostic symbols, assets, native libraries and notices. Explain what each [distribution artifact](docs/distribution.md) contains and how to install or update it.
- [ ] Reproduce a release from saved sources in a clean checkout with pinned dependencies. Verify the standalone workflow in [ongoing quality and compatibility](#ongoing-quality-and-compatibility).

### 0.80.0 · API stabilization and ecosystem migration

The [public API policy](README.md#versioning) makes an incompatible change a major release after 1.0. Resolve redundant interfaces and ambiguous behavior while changes are still practical.

- [ ] Classify the 47 non-private libraries present in 0.71.0 and subsequent additions as stable, experimental or compatibility-only. Explicitly decide the future of `moi/container`, `moi/container/tree` and `moi/ui/tree` alongside `moi/view` and `moi/view/tree`. Keep private libraries internal.
- [ ] Document deprecation windows, replacements and migration steps. Review [native plugin ABI](native/include/moi_plugin.h) versions 1 and 2, provider revisions, callback lifetimes and advertised target ranges. Retire only approved redundancies after proving a migration path.
- [ ] Generate a versioned API manifest covering exports, arities, macros and grammar, records and constructors, events and effects, CLI commands and flags, `moi.json` settings, package schemas, native contracts and platform guarantees. Compare it in CI and pair signature checks with behavioral regressions.
- [ ] Rehearse migration of every active package, including previews and transitive dependencies, against candidate and stable SDK versions. Verify all advertised targets, scope and flavor rules, legacy pins, rollback and offline builds. Prepare new immutable releases and registry entries for the candidate.
- [ ] Migrate the SDK examples, starter, Electronics Toolbox, documentation and both editors. Publish an upgrade guide from supported 0.x releases. Freeze the 1.0 feature set once the migration and API review pass.

## Phase 3 · Release candidates

### 1.0.0-rc.1 · Feature freeze

- [ ] Publish an opt-in SDK candidate, compatible package releases and a matching registry. Keep stable installations on the stable channel. Freeze public syntax, API and ABI contracts and accept only fixes and necessary compatibility corrections.
- [ ] Exercise clean SDK installation on Windows, Linux and both Mac architectures. Set up Android development from a clean host and install the resulting app on a device. Check both editors and follow the onboarding and upgrade guides from start to finish.
- [ ] Run the migration matrix against real published archives. Build representative applications from clean checkouts, verify release isolation and cold-start them without development tools. Use disposable fixtures by default and run example builds only on explicit request.

### 1.0.0-rc.2 · Production validation

- [ ] Complete sustained use, accessibility, input, performance and lifecycle sessions on Windows and physical ARM64 Android hardware. Retest reported failures with representative application data.
- [ ] Verify signing, distribution, updates over earlier installs, preservation of app data and diagnostics from the shipped artifacts. Repeat the compatibility and regression suites after each release-blocking fix.
- [ ] Record known limitations, target-specific evidence and unresolved issues. Issue additional candidates when a fix needs another validation cycle.

### 1.0.0 · Stable release

Ship when the following conditions hold. Adopt the [1.x versioning rules](README.md#versioning) and use the accepted API manifest as the baseline for future releases.

- [ ] **Public contract.** The application language, public APIs and native contracts are documented, reviewed and protected by compatibility tests. No fundamental syntax redesign is pending.
- [ ] **Ecosystem.** Every active package has a compatible release verified on its advertised targets. Existing applications have a documented, tested migration path. Previous SDKs can still restore their original pins.
- [ ] **Platforms.** Windows and Android pass the production workflows, including physical ARM64 testing. Linux and macOS have current preview evidence and explicit limitations or have independently met their promotion criteria.
- [ ] **Usability.** Primary workflows pass keyboard and screen reader checks. The onboarding guide, API reference, examples, migration instructions and both editor integrations agree with the release.
- [ ] **Reliability and performance.** No release-blocking correctness or stability defects remain. Reference hardware has documented release budgets and automated regression checks.
- [ ] **Distribution.** Clean builds produce independently runnable applications. Verify signing where applicable, the signed SDK tag, checksums, archive contents, notices and published downloads using the [release checklist](docs/testing.md#release-packages).

## Application validation

Use real applications to find gaps before freezing an API. Keep application-specific policy and assets in the app. A new framework primitive should solve the same problem in another context and have tests outside its original consumer.

| Application | Workflows to preserve and test |
| --- | --- |
| [Daybreak](examples/daybreak) | Task editing, validation, calendar animation, theme changes and startup |
| [Sona](examples/sona) | Large libraries, gestures, media playback, custom drawing, sheets and fullscreen transitions |
| [Folio](examples/folio) | Offline editing, typography, folders, search, SQLite migrations, navigation and recovery |
| Electronics Toolbox | Bilingual input, responsive forms, native Android views, store flavors, billing, ads and signed updates |

### Proposed inventory and invoicing application

An offline-first business application would exercise connected records, dense data and long keyboard workflows that the existing media and productivity examples cover less thoroughly. Build it incrementally as a validation project. Its product feature list can evolve independently of the SDK release.

- [ ] During 0.73–0.76, create and edit customers, products and invoices. Exercise line-item validation, searchable tables, large datasets, desktop shortcuts, responsive mobile layouts, Persian and English, and accessible navigation.
- [ ] During 0.77–0.78, model SQLite relationships and migrations. Interrupt writes, restore drafts, measure long lists and test import and export with realistic datasets. Try network synchronization with retries and conflicting edits while keeping local work available offline.
- [ ] During 0.79–0.80, test printing and PDF export through optional integrations. Package and upgrade the app from a clean checkout. Feed reusable findings into the framework or independent packages.

### Ongoing quality and compatibility

- [ ] Keep [package discovery, installation, upgrades, conflict rollback and removal](tests/integration/registry.ss) in CI. Extend coverage to the SDK version boundary, offline restoration and [package-defined forms](tests/integration/extensions.ss). Check the [MIT notice](LICENSE) and separate dependency notices in packaged apps.
- [ ] Expand visual and interaction regressions across themes, scaling, screen sizes, renderers, keyboard navigation, screen readers, input methods and mixed scripts. Test platform fallbacks and the absence of unused modules. Keep release workloads separate from development diagnostics.
- [ ] Carry forward the standalone release check from the earlier live tooling plan. On Windows and Android, select a control, edit behavior, rewind an event and tune a transition. Save the intended source changes, leave a temporary change unsaved and rebuild from a clean checkout. Verify that only saved behavior survives a cold start.
- [ ] Inspect releases for the correct runtime, boot images, assets, native libraries and notices. Exclude the development compiler, REPL, inspector, session data and recorded history. Keep example compilation and publication manual and explicitly requested.
- [ ] Validate Linux and macOS on native desktops before promoting each preview. Record hardware acceleration, performance, scaling, input methods, screen reader behavior, packaging and installation on each supported architecture. Document any remaining gaps in the [capability matrix](docs/capabilities.md).

## Work deferred beyond 1.0

Keep these investigations independent of the stable release. Revisit them when a real application demonstrates the need and the underlying platform or API is ready.

- [ ] Revisit a visual drag-and-drop designer and advanced live-edit persistence, including selective multi-file review and automatic animation rewrites. Existing [live editing](docs/development.md) and [motion previews](docs/motion.md) already let developers try changes and save source.
- [ ] Explore advanced data grids, spreadsheet controls, rich text editing and integrated cloud synchronization separately. Use the business application's findings to decide which parts belong in packages.
- [ ] Evaluate additional specialized native services and new first-party packages individually. Keep the default SDK usable without optional dependencies.

### Optional packages

- [ ] Prototype optional `moi-material`, `moi-glass`, `moi-cupertino` and `moi-fluent` styles with existing controls and accessibility fallbacks. Keep the default theme independent.
- [ ] Review remote image loading and disk caching for `moi-image`, recording and signal processing for `moi-audio`, and richer chart and Markdown rendering. Keep media downloads opt-in.
- [ ] Evaluate `moi-routing`, `moi-notifications`, `moi-pdf`, `moi-maps`, `moi-qr`, `moi-calendar`, `moi-editor` and `moi-crypto` against real applications, existing APIs and platform support. Prefer separate versioned packages.

### Other platform investigations

- [ ] Investigate iOS with a small compiled Chez and SDL3 application. Validate runtime and executable-memory requirements, signing, device deployment and distribution before committing to a port.
- [ ] Evaluate the web separately. Prototype the compilation, rendering and browser integration needed to run a shared Scheme view, then measure download size, startup and interaction latency.

## UI direction

Keep layout and behavior independent of appearance. The default should feel like moi, with the mint accent and pixel robot in the demo. Applications should be able to replace the entire theme and still use the same controls. Follow platform conventions for interaction, text input and accessibility.

The current glass surface uses a translucent tint and rim. Keep reduced-motion, reduced-transparency and low-cost rendering options available as effects evolve.

## Initial validation

[Chez lists Android AArch64 support](https://github.com/cisco/ChezScheme#readme). The prototype boots a matching runtime and compiled Scheme application, allocates memory and calls C inside the APK.

### 0 · Establish the build environment

- [x] Use Windows x64, Visual Studio 2022 and the Android NDK. The Windows Chez bootstrap and its Zuo tool successfully generated both target compilers.
- [x] Pin the Chez revision, SDL3 Android archive, JDK, Gradle wrapper, Android Gradle plugin, SDK, NDK and CMake in the build configuration. Choose a minimum Android API compatible with the dependencies and use it in both native builds.
- [x] Add a preflight check for Visual Studio and SDK components. Verify the Android ABI and page size in the emulator tests. Both test images ran Android 11 with 4 KB pages.

### 1 · Build two independently testable pieces

| Work | Deliverable | How to verify |
| --- | --- | --- |
| Android shell | Start from the [SDL3 Android template](https://wiki.libsdl.org/SDL3/README-android) with its AAR, Prefab, Gradle and CMake. Subclass `SDLActivity`. Create a window and renderer in C. | Install the APK, draw a solid color, background and resume, then close and reopen. |
| Chez runtime | Build host Chez. Generate target boot files and a cross-compiler from the same revision. Cross-compile the position-independent kernel and dependencies using [NDK Clang](https://developer.android.com/ndk/guides/other_build_systems). | Check the target architecture, link the kernel into a test shared library, and verify that no host libraries leaked into it. |

Use the [Chez cross-compilation instructions](https://github.com/cisco/ChezScheme/blob/main/BUILDING). Try `tarm64le` for the Chez machine type and `aarch64-linux-android<API>` for Clang. Check the [configure script](https://github.com/cisco/ChezScheme/blob/main/configure) for Android settings inferred from the host. Record the working flags, generated headers and artifact paths. Use the generated `xpatch` on the host to build an [application boot file](https://cisco.github.io/ChezScheme/csug/use.html) that sets `scheme-start`.

### 2 · Boot Chez inside the APK

- [x] Link the kernel into the SDL app's native library. Package matching `petite.boot` and `app.boot` as assets. Start with a precompiled app that needs no compiler on the device.
- [x] On SDL's main thread, initialize Chez and register both assets with `Sregister_boot_file_bytes`. Keep the buffers alive through `Sbuild_heap`. Register the C logging function in the heap initialization hook so Scheme can resolve it during startup. Invoke `Sscheme_start` through [Chez's embedding API](https://cisco.github.io/ChezScheme/csug/foreign.html).
- [x] Have Scheme compute a value, log it through the C function, force garbage collection and repeat. Log startup stages so asset, linking and heap failures are distinguishable.

**Pass when** three cold launches produce the expected values before and after collection. If this fails, isolate the boot files, ABI and executable-memory handling in the small test app. Check the kernel build flag `WRITE_XOR_EXECUTE_CODE` and [Android page-size compatibility](https://developer.android.com/guide/practices/page-sizes) before expanding the bindings.

### 3 · Put Scheme in control of the screen

- [x] Expose event polling, clear, text and present through a small C interface. Use scaled [SDL debug text](https://wiki.libsdl.org/SDL3/SDL_RenderDebugText) for the ASCII greeting. Keep the event loop, message and drawing decisions in Scheme.
- [x] Handle urgent lifecycle events in native callbacks. Suspend drawing in the background, recover on resume and handle renderer resets. Keep Scheme execution on the SDL main thread.
- [x] Provide one documented command that builds the debug APK from a clean checkout after setup. Run the greeting-change test above, then background and resume five times. Save the APK, device details, startup log and screenshots for both greetings.

## Completed prototype work

1. **Touch and haptics.** The demo counts taps in Scheme. Each tap increments once and requests one [Android haptic effect](https://developer.android.com/develop/ui/views/haptics/haptic-feedback) through a C function, [JNI](https://wiki.libsdl.org/SDL3/SDL_GetAndroidJNIEnv) and a Java method. The counter works even when haptics are disabled or unavailable.
2. **Device services.** The demo uses [SDL battery information](https://wiki.libsdl.org/SDL3/SDL_GetPowerInfo) and accelerometer readings, with an unavailable state for missing data. The [permission test](tests/integration/permissions.ss) covers grant, denial and closing the app mid-request. Scheme receives the result on its event loop.
3. **Reusable libraries.** The same greeting runs on Android and Windows. Each target provides a separate adapter for haptics and permissions.

## Source layout

| Directory | Responsibility |
| --- | --- |
| `tools/` | Check prerequisites, build Chez, compile Scheme and stage assets |
| [`platforms/`](platforms/) | Android packaging and the four OS hosts and adapters |
| `native/` | Shared runtime, SDL rendering, optional services and public plugin headers |
| `scheme/` | Portable event loop and Scheme interfaces to native functions |
| [Examples](examples/) | Runnable applications, including Daybreak, Sona and Relay |
| [Editors](editors/) | VS Code and Zed clients for the SDK language server |
| [Guides](docs/) | Application, platform and contributor documentation |
| `tests/` | Scheme tests, device smoke checks and expected log output |

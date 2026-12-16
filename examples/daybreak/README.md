# Daybreak

A local daily planner written in Chez Scheme with moi and SDL3. Tap the date to browse the calendar, or the moon to watch the landscape change. The first launch adds five examples to the current day. Open the sliders and choose **Remove examples** for an empty planner. Editing and saving an example keeps it as your own task.

The task editor validates titles with [moi-forms](https://github.com/moi-meta/moi-forms). Its host suite sends a button tap through [moi-test](https://github.com/moi-meta/moi-test), which is only installed for tests. The first build downloads the pinned form and sound libraries.

Daybreak 0.53.0 uses Android version code 57. Earlier Android builds inherited the SDK version code, including 56 on moi 0.52.0. Use the same application signing key to upgrade and keep your local task list.

## Completion sound

Open **Organize** and turn on **Completion sound**. Daybreak remembers the setting locally. Existing task lists load with sound off. Checking a task plays a short two-note chime. Reopening, starring or deleting a task stays quiet. Turning the option off releases the clip.

The [moi-sound](https://github.com/moi-meta/moi-sound) plugin preloads the [WAV](assets/sounds/complete.wav) when enabled. Each check starts an independent voice, so rapid checks can overlap. Task editing and haptics still work without an audio device. The [Chez generator](https://github.com/moi-meta/moi-sound/blob/v0.1.0/tests/tone.ss) reproduces the chime.

## Inspect a task

Run `moi dev examples/daybreak --target windows` and use `moi inspect --target windows --pick --editor code` from another terminal. Click the title of **Send the project brief**. The editor opens its `title` region in [agenda.moi](day/agenda.moi) without opening the task editor. Pick the category chip for a different drawing site. Use `--site call` on the same selection to find the `details` call in the row.

Choose **Starred first**, then pick the same task again. Its path still ends in `tasks / 2 / edit` on the sample list. To check a reload, insert a blank line above the marker, save and pick again. The [live picker](../../docs/development.md#pick-a-control) should follow the new line.

## Downloads

The [0.7.0 release](https://github.com/moi-meta/moi/releases/tag/v0.7.0) includes prebuilt Daybreak demos for [Windows x64](https://github.com/moi-meta/moi/releases/download/v0.7.0/Daybreak-windows-x64-release.zip), [Android ARM64](https://github.com/moi-meta/moi/releases/download/v0.7.0/Daybreak-arm64-v8a-release.apk) and [Android x86-64](https://github.com/moi-meta/moi/releases/download/v0.7.0/Daybreak-x86_64-release.apk). Extract the Windows ZIP before running `Daybreak.exe`. The APKs use a demo signing key.

## Run

For the current version, follow the [source setup guide](../../docs/projects.md#building-from-source) and run the commands for your target from the repository root. You can also use the installed `moi` command with the path to this example.

```powershell
./moi.ps1 test examples/daybreak
./moi.ps1 run examples/daybreak -Target windows
./moi.ps1 build examples/daybreak -Target arm64-v8a
./moi.ps1 build examples/daybreak -Target x86_64
```

Android builds use the debug signature and application ID `org.moi.daybreak`. On Windows, extract the complete `build/moi-windows-x64.zip` before running `moi.exe`. To package a desktop build without a console, run the following in that extracted folder from a Visual Studio Developer PowerShell.

```powershell
Rename-Item -LiteralPath moi.exe -NewName Daybreak.exe
editbin.exe /SUBSYSTEM:WINDOWS Daybreak.exe
```

## Compare renderers

For the default Android renderer, run `./moi.ps1 build examples/daybreak`. To request SDL GPU, use `./moi.ps1 build examples/daybreak -Renderer gpu`. Each build replaces the previous APK. If SDL GPU cannot start, moi [tries other renderers](../../docs/canvas.md#choosing-a-renderer). Check the `moi: renderer` line in Android Logcat to confirm which backend ran. See the [benchmark results](../../docs/renderer.md#measurements) for startup time, memory use and frame intervals.

For side-by-side testing, copy the example to two project directories. Give each copy a different `name` and `id` in [`moi.json`](moi.json), such as **Daybreak Base** (`org.moi.daybreak.base`) and **Daybreak GPU** (`org.moi.daybreak.gpu`). Set `"renderer": "gpu"` in the second copy. Run `./moi.ps1 run PATH -Serial DEVICE_ID` for each copy, substituting its directory and the serial from `./moi.ps1 doctor`. The two apps have independent task lists. Try opening and closing the calendar and task editor in both.

## Plan the day

- Choose **Add task**, enter a name, and optionally set the date, category, star and time. Times use a 24-hour input such as `17:30`. They are for scheduling and sorting only. The app sends no notifications.
- Press Enter to save. Tap the task title to edit or delete it. Escape, Back or a tap outside the sheet dismisses it. Delete and bulk removal offer **Undo** for five seconds.
- Tap a circle to complete a task. Completed entries move below open ones. Tap a star to prioritize. The sliders offer sort order, a starred filter and bulk actions. With **Only show starred** enabled, the tabs count starred tasks and the header still tracks the whole day.
- Drag or fling the list, use a trackpad or mouse wheel, or move one row with the arrow buttons. The calendar marks dates with tasks. **Jump to today** returns to the current date.

With a mouse or touchscreen, feedback follows the painted control while the surrounding space stays tappable. Hold a category in the editor to check that only its pill changes color. Use Tab or Shift+Tab to check the keyboard focus tint.

## How it works

The pure reducer in [day/model.moi](day/model.moi) uses `defmodel` for the planner, `plan-update` for immutable changes and `defevent` for messages. [main.moi](main.moi) schedules timers and feedback with `moi/effects` and persists the same `daybreak-v1` file format. The sky rests after a quiet interval and respects moi’s reduced-motion setting.

[The root view](day/view.moi) groups input handlers and animation channels with `view/with`. [The agenda](day/agenda.moi) uses a [virtualized column](../../docs/ui.md#scrolling-and-virtualized-lists) keyed by task ID. It keeps the scroll position while the editor is open, reveals saved tasks and returns to the top after filtering. The [memoized](../../docs/reactive.md#memoized-ui) task column keeps its measured text and visible rows when only the sheet or landscape changes. [The sky](day/sky.moi) draws the balloon in a `canvas/with` block that scopes translation, scale and rotation to that sprite.

The [sheets](day/sheets.moi) use [`view/presence`](../../docs/motion.md#sliding-a-panel) with a spring on entry and a short tween on exit. Closing a panel drops its controls from keyboard navigation immediately. The sky and sheet backdrop use the full viewport. The safe area keeps text and controls clear of the system bars and keyboard. To check a build on Android, switch between day and night, open the calendar from **Today** and from the task editor, then dismiss it. The status icons should stay readable, the backdrop should dim the whole scene evenly and the draft should survive a trip to the calendar.

[day/store.moi](day/store.moi) writes a versioned Scheme data file with one previous revision. The files are plain text in the app’s private files directory on Android and `%APPDATA%\moi\Daybreak` on Windows. The app has no sync service. Set `DAYBREAK_DATA` to an existing scratch directory for isolated Windows tests.

The landscape, balloon and launcher icons were drawn for Daybreak. The bundled Outfit and DM Serif Display fonts are distributed under the SIL Open Font License. See the [Outfit license](assets/fonts/outfit-OFL.txt) and [DM Serif Display license](assets/fonts/dm-serif-display-OFL.txt).

# Daybreak

A local daily planner written in Chez Scheme with moi and SDL3. Tap the date to browse the calendar, or the moon to watch the landscape change. The first launch adds five examples to the current day. Open the sliders and choose **Remove examples** for an empty planner. Editing and saving an example keeps it as your own task.

The task editor validates titles with [moi-forms](https://github.com/moi-meta/moi-forms). Its host suite sends a button tap through the [built-in screen harness](../../docs/testing.md#testing-an-app). The first build downloads the pinned form and sound libraries.

Daybreak 0.53.0 uses Android version code 57. Earlier Android builds inherited the SDK version code, including 56 on moi 0.52.0. Use the same application signing key to upgrade and keep your local task list.

## Completion sound

Open **Organize** and turn on **Completion sound**. Daybreak remembers the setting locally. Existing task lists load with sound off. Checking a task plays a short two-note chime. Reopening, starring or deleting a task stays quiet. Turning the option off releases the clip.

The [task editor](day/model.moi) uses `forms/validate-fields` from [moi-forms](https://github.com/moi-meta/moi-forms/tree/v0.3.0). It reports the first error in field order and accepts a blank time. Run `moi deps examples/daybreak` from the SDK checkout to restore [editor help](../../docs/extensions.md).

The [moi-sound](https://github.com/moi-meta/moi-sound) plugin preloads the [WAV](assets/sounds/complete.wav) when enabled. Each check starts an independent voice, so rapid checks can overlap. Task editing and haptics still work without an audio device. The [Chez generator](https://github.com/moi-meta/moi-sound/blob/v0.1.1/tests/tone.ss) reproduces the chime.

## Inspect a task

Run `moi dev examples/daybreak --target windows` and use `moi inspect --target windows --pick --editor code` from another terminal. Click the title of **Send the project brief**. The editor opens its `title` region in [agenda.moi](day/agenda.moi) without opening the task editor. Pick the category chip for a different drawing site. Use `--site call` on the same selection to find the `details` call in the row.

Choose **Starred first**, then pick the same task again. Its path still ends in `tasks / 2 / edit` on the sample list. To check a reload, insert a blank line above the marker, save and pick again. The [live picker](../../docs/development.md#pick-a-control) should follow the new line.

## Run

Use the [checkout launcher](../../docs/projects.md#building-from-source) from the SDK root. On Windows use `.\moi.cmd` in place of `./moi`. Choose the build command for your target.

```sh
./moi test examples/daybreak
./moi check examples/daybreak
./moi build examples/daybreak --release --target windows
./moi build examples/daybreak --release --target linux
./moi build examples/daybreak --release --target arm64-v8a
./moi build examples/daybreak --release --target x86_64
```

The CLI prints a path under `build/release/org.moi.daybreak/`. Extract the desktop archive before launching `daybreak.exe` or `daybreak`. Windows release builds already use the GUI subsystem. For an Android release, [configure signing](../../docs/distribution.md#signing). For development, `moi run examples/daybreak --serial DEVICE_ID` builds and launches the app with a development signature.

## Downloads

The [0.7.0 archives](https://github.com/moi-meta/moi/releases/tag/v0.7.0) preserve an earlier Daybreak demo. Build from the current [manifest](moi.json) to try completion sounds. The latest SDK demo downloads launch the mascot.

## Compare renderers

For the default Android renderer, run `moi build examples/daybreak --release`. To request SDL GPU, use `moi build examples/daybreak --release --renderer gpu`. Each build replaces the previous APK. If SDL GPU cannot start, moi [tries other renderers](../../docs/canvas.md#choosing-a-renderer). Check the `moi: renderer` line in Android Logcat to confirm which backend ran. See the [benchmark results](../../docs/renderer.md#measurements) for startup time, memory use and frame intervals.

For side-by-side testing, copy the example to two project directories. Give each copy a different `name` and `id` in [`moi.json`](moi.json), such as **Daybreak Base** (`org.moi.daybreak.base`) and **Daybreak GPU** (`org.moi.daybreak.gpu`). Set `"renderer": "gpu"` in the second copy. Run `moi run PATH --serial DEVICE_ID` for each copy, substituting its directory and the serial from `moi doctor`. The two apps have independent task lists. Try opening and closing the calendar and task editor in both.

## Plan the day

- Choose **Add task**, enter a name, and optionally set the date, category, star and time. Times use a 24-hour input such as `17:30`. They are for scheduling and sorting only. The app sends no notifications.
- Press Enter to save. Tap the task title to edit or delete it. Escape, Back or a tap outside the sheet dismisses it. Delete and bulk removal offer **Undo** for five seconds.
- Tap a circle to complete a task. Completed entries move below open ones. Tap a star to prioritize. The sliders offer sort order, a starred filter and bulk actions. With **Only show starred** enabled, the tabs count starred tasks and the header still tracks the whole day.
- Drag or fling the list, use a trackpad or mouse wheel, or move one row with the arrow buttons. The calendar marks dates with tasks. **Jump to today** returns to the current date.

With a mouse or touchscreen, feedback follows the painted control while the surrounding space stays tappable. Hold a category in the editor to check that only its pill changes color. Use Tab or Shift+Tab to check the keyboard focus tint.

## How it works

The pure reducer in [day/model.moi](day/model.moi) uses `defstruct` for the planner, `plan-update` for immutable changes and `defevent` for messages. [main.moi](main.moi) schedules timers and feedback with `moi/effects` and persists the same `daybreak-v1` file format. The sky rests after a quiet interval and respects moi’s reduced-motion setting.

[The root view](day/view.moi) groups input handlers and animation channels with `view/with`. [The agenda](day/agenda.moi) uses a [virtualized column](../../docs/ui.md#scrolling-and-virtualized-lists) keyed by task ID. It keeps the scroll position while the editor is open, reveals saved tasks and returns to the top after filtering. The [memoized](../../docs/reactive.md#memoized-ui) task column keeps its measured text and visible rows when only the sheet or landscape changes. [The sky](day/sky.moi) draws the balloon in a `canvas/with` block that scopes translation, scale and rotation to that sprite.

The [sheets](day/sheets.moi) use [`view/presence`](../../docs/motion.md#sliding-a-panel) with a spring on entry and a short tween on exit. Closing a panel drops its controls from keyboard navigation immediately. The sky and sheet backdrop use the full viewport. The safe area keeps text and controls clear of the system bars and keyboard. To check a build on Android, switch between day and night, open the calendar from **Today** and from the task editor, then dismiss it. The status icons should stay readable, the backdrop should dim the whole scene evenly and the draft should survive a trip to the calendar.

[day/store.moi](day/store.moi) writes a versioned Scheme data file with one previous revision. The files are plain text in the app’s private files directory on Android and `%APPDATA%\moi\Daybreak` on Windows. The app has no sync service. Set `DAYBREAK_DATA` to an existing scratch directory for isolated Windows tests.

The landscape, balloon and launcher icons were drawn for Daybreak. The bundled Outfit and DM Serif Display fonts are distributed under the SIL Open Font License. See the [Outfit license](assets/fonts/outfit-OFL.txt) and [DM Serif Display license](assets/fonts/dm-serif-display-OFL.txt).

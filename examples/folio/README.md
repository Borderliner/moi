# Folio

An offline notebook for Windows, Linux, macOS and Android. The library groups notes in Studio, Travel and Home. Search matches titles and bodies across all three folders. Open a note, edit its title or body and use the folder button to move it. Save commits the note and its return destination in one SQLite transaction.

Choose **فا** or **EN** in the header to change the interface language for the current session. [moi-i18n](https://github.com/moi-meta/moi-i18n) translates messages and mirrors toolbar and folder choices. Note text and stored folder identifiers stay unchanged.

From the repository root, restore the pinned translation package and try the model tests before launching the app.

```sh
moi deps examples/folio
moi test examples/folio
moi run examples/folio --target windows
moi build examples/folio --target arm64-v8a --release
```

Use [Android signing](../../docs/distribution.md#signing) for an installable release. To run a development build directly, use `moi run examples/folio --serial DEVICE_ID`.

- [The model](folio/model.moi) stores each tab’s filter, selection and draft in a [navigation stack](../../docs/navigation.md).
- [The view](folio/view.moi) uses a virtual list, clipped page transitions, in-place Library and Search tabs, an interactive Back gesture, a bottom sheet for folders and a discard dialog. The [memoized](../../docs/reactive.md#memoized-ui) list reuses visible cards while its filtered results stay equal. The editor supports mixed writing directions.
- [The entry point](main.moi) seeds three notes on first launch. It uses [worker-owned connections](../../docs/async.md#sqlite) to load, checkpoint and commit changes in order. It schedules a draft write after 350 ms of inactivity and on pause. If the process dies before a checkpoint, recent keystrokes may be lost. Closing the discard dialog preserves the draft.

Open `moi-folio://note/2` to visit the sample note from Yazd. On Windows, pass `--open moi-folio://note/2` to the built executable. On Android, use `adb shell am start -a android.intent.action.VIEW -d moi-folio://note/2 -p org.moi.folio`. Folio ignores unknown IDs and incoming links while a note is open.

Notes and draft snapshots stay in the application’s local `folio.db`. This example does not encrypt or sync them. For an isolated Windows test, set `FOLIO_STORE` to a fresh application directory name before launching.

Closing the window checkpoints the latest draft even during the 350 ms debounce. An in-flight save takes priority so the old draft cannot overwrite a committed note. Folio gives the worker two seconds to finish on normal shutdown.

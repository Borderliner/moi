# Examples

The [Native tiles integration example](../tests/fixtures/distributions/README.md) builds a shared app with two Android providers and a desktop fallback. It requires the unreleased SDK in this checkout.

For [0.55 record syntax](../docs/language.md#immutable-records), start with [Tasks](tasks/tasks/card.moi), then compare the guarded worker result in [Characters](characters/characters/model.moi) with the timer and media handlers in [Sona](sona/sona/app.moi). [Daybreak](daybreak/day/model.moi) combines named construction with positional restoration of saved tasks.

Use a source checkout for these paths. Run from the repository root with `./moi` on Unix or `.\moi.cmd` on Windows. The commands below show a Linux desktop run and a Windows desktop run of the same project.

```sh
./moi test examples/relay
./moi run examples/relay --target linux
```

```powershell
.\moi.cmd test examples/relay
.\moi.cmd run examples/relay --target windows
```

On a Mac use `./moi run examples/relay --target macos`. For a phone, use `moi run examples/relay --serial DEVICE_ID` with the [installed CLI](../README.md#installation). The first build of a project with package pins needs network access or a populated package cache.

## Start small

| Source | Look for |
| --- | --- |
| [Minimal](minimal.moi) and [Signals](signals.moi) | A counter driven by model updates and a second counter with a memoized reader |
| [Mascot](hello.moi) and [themes](themes.moi) | Animation, touch, device feedback and replacing a theme |
| [Form](form.moi) and [editor](editor.moi) | Focus order, validation, input methods and text selection |
| [Reading log](reading.moi) and [list](list.moi) | Controlled inputs and virtualization of 10,000 rows |
| [Studio](studio.moi) | Responsive panes, a drawer and modal layers |
| [Camera](camera.moi) | Permission requests, preview and capture on a supported device |

Pass a single file to `moi check` or `moi run`. For a distributable build, use a project with `moi.json`.

## Follow a complete project

| Project | Start with | Dependencies |
| --- | --- | --- |
| [Tasks](tasks/) | Compare two spellings of a task card and verify their event and layout parity | SDK libraries |
| [Characters](characters/) | Debounce edits and cancel a worker when its input changes | SDK libraries |
| [Tally](tally/) | Open a file, count words and save the report. Try a second window on desktop. | SDK libraries |
| [Relay](relay/) | Start and cancel two producers, then check the final prime count | `moi-channels` on all six targets |
| [Daybreak](daybreak/) | Follow task editing, animated sheets, persistence and sound | `moi-forms`, `moi-sound` and the `moi-test` host tests |
| [Sona](sona/) | Trace one track from indexing to playback and Android controls | `moi-mpv`, `moi-playback`, `moi-metadata` and `moi-icons`. Supply your own media. |
| [Palette](palette/) | Follow an accessible swatch down to the native HSV conversion | `moi-swatches` and `moi-spectrum` |
| [Folio](folio/) | Edit an offline note and switch between English and Persian | `moi-i18n` |

All examples support all six release targets. Hardware, permissions and native features can differ by OS. Check the [capability matrix](../docs/capabilities.md) and each project’s manifest. [Headless tests](../docs/testing.md) live under `tests/` in projects that provide them.

# Tally

Count the words in a UTF-8 text file or the files and folders directly inside a directory. **Save report** writes the two counts to a new text file. On desktop, **Pop out report** opens a second canvas that follows subsequent selections.

```console
moi check examples/tally
moi run examples/tally --target windows
moi build examples/tally --target x86_64 --release
```

[main.moi](main.moi) uses the [document picker](../../docs/documents.md) on the app thread, does the I/O in a worker and updates the [preview window](../../docs/windows.md) from the same model. It has no package dependencies.

Words are whitespace-separated and characters are Unicode code points. Text input is limited to 16 MiB. A folder count never opens the files inside it. Selections last for this session. Choose a new destination when saving, since confirming an existing file can replace it.

See [document handles and grants](../../docs/documents.md) for the picker lifecycle and [window events](../../docs/windows.md) for the desktop preview. To measure this workload, follow the [release testing guide](../../docs/testing.md).

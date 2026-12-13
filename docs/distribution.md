# Distributing a project

## Windows

`moi build Counter --release --target windows` produces a portable ZIP in the SDK checkout under `build/release/<id>/`. The command prints its path. Extract the whole ZIP and start the executable. It runs without a console. Standard input returns EOF and ordinary Scheme output is discarded. Use `moi:log-line` for diagnostic messages. Keep both DLLs, the boot images, notices and content next to it.

Set `executable`, `version` and `id` in [moi.json](projects.md). The executable defaults to the final segment of the ID. The ZIP filename includes the application version. New projects start at `0.1.0`. Old projects without a version use `0.1.0` for desktop filenames. Keep the matching PDB private alongside the archive for native debugging. The ZIP has no PDB, source tree, hot reload service or REPL. The executable is unsigned.

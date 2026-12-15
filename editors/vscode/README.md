# moi for VS Code

Install the [moi SDK](https://github.com/moi-meta/moi#installation) 0.31.0 or later and open a project with a `.moi` file. The extension starts `moi lsp`. Use **Go to Definition**, **Find All References**, **Format Document** and **moi: Show Macro Expansion**. Type `.` after a model value or `/` after an import prefix for completion.

To target a checkout, set the user setting `moi.server.path` to an absolute path to `moi.cmd` on Windows or `moi` on Linux and macOS and provide `MOI_SDK` in the editor environment. Reload the window after changing the setting. The extension runs in trusted workspaces.

[Editor guide](https://github.com/moi-meta/moi/blob/main/docs/editors.md) · [MIT license](https://github.com/moi-meta/moi/blob/main/LICENSE)

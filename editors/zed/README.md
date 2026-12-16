# moi for Zed

Install the [moi SDK](https://github.com/moi-meta/moi#installation) and Rust via rustup. Extract [moi-zed-0.33.0.zip](https://github.com/moi-meta/moi/releases/download/v0.53.0/moi-zed-0.33.0.zip) from SDK 0.53.0 or use the source checkout. In Zed, run **zed: install dev extension** and select the extension directory containing `extension.toml`. Zed builds the extension and pinned Scheme grammar. The first build needs internet access.

Run `moi deps` in the project directory so package sources are available for navigation. Open a trusted project and a `.moi` document. Try **Go to Definition**, **Find All References**, hover and document formatting. Use Go to Definition on an import such as `moi/canvas` to open the corresponding library. The extension also recognizes `.sls` dependencies. For a custom launcher, set `lsp.moi.binary.path` and `lsp.moi.binary.arguments` in Zed settings.

[Editor guide](https://github.com/moi-meta/moi/blob/main/docs/editors.md) · [MIT license](https://github.com/moi-meta/moi/blob/main/LICENSE)

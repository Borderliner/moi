# moi for Zed

Install the [moi SDK](https://github.com/Borderliner/moi#installation) 0.31.0 or later and Rust via rustup. In Zed, run **zed: install dev extension** and select this directory, the one containing `extension.toml`. Zed builds the extension and pinned Scheme grammar. The first build needs internet access.

Open a trusted project and a `.moi` document. Try **Go to Definition**, **Find All References**, hover and document formatting. The extension also recognizes `.sls` dependencies. For a custom launcher, set `lsp.moi.binary.path` and `lsp.moi.binary.arguments` in Zed settings.

[Editor guide](https://github.com/Borderliner/moi/blob/main/docs/editors.md) · [MIT license](https://github.com/Borderliner/moi/blob/main/LICENSE)

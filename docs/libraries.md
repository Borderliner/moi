# Reusable Scheme packages

Use packages to share pure Chez Scheme libraries between projects. A package is a ZIP of source libraries, a manifest and an optional `LICENSE`. The consuming project records the exact versions and hashes. You can keep archives alongside your project or host them at HTTPS URLs.

## Create a library

Put this in `Amounts/moi-package.json`.

```json
{ "name": "amounts", "version": "1.0.0" }
```

Create `Amounts/src/amounts.sls`.

```scheme
(library (amounts)
  (export add-tax)
  (import (chezscheme))
  (define (add-tax amount percentage)
    (+ amount (* amount (/ percentage 100)))))
```

Run `moi package Amounts --format library`. The command prints a path under `build/libraries/` and the archive’s SHA-256 digest. Copy the ZIP to `Counter/vendor/amounts-1.0.0.zip`. Keep the ZIP outside `assets/` so it does not ship with your app.

## Import it

Run `moi add Counter/vendor/amounts-1.0.0.zip --project Counter` from the parent directory. Inside a project, omit `--project`. Local paths are resolved from the current directory and saved relative to the project. An HTTPS URL needs `--sha256` with the digest from the publisher. Use `moi update path/to/new.zip` to replace an existing pin and `moi remove amounts` to remove it. Each command validates the resulting dependency set before replacing `moi.json`.

To make the same change by hand, add the following field to `Counter/moi.json`, replacing the placeholder with the 64 hexadecimal digits printed by the command.

```json
"dependencies": {
  "amounts": {
    "version": "1.0.0",
    "source": "vendor/amounts-1.0.0.zip",
    "sha256": "<digest>"
  }
}
```

Run `moi deps Counter` to check all pins without compiling. Use `(prefix (amounts) a:)` in your import list. `(a:add-tax 100 17)` now evaluates to `117`.

Only use trusted packages. The hash verifies the archive against the pin you supply. Scheme macros can execute during compilation. HTTPS archives are cached by digest under `moi-cache/libraries` in the SDK. Local files are resolved relative to `moi.json`. A changed archive, incorrect version, namespace collision or missing requirement fails before compilation. When editing by hand, update the version, source and digest together.

## Rules

- Use lowercase ASCII names starting with a letter, followed by letters, digits or hyphens. The package owns its namespace. For example, `(amounts tax)` lives at `src/amounts/tax.sls`. Use only `.sls` files under `src/`. The framework and standard Scheme namespaces are reserved.
- A library can declare `"requires": {"amounts": "1.0.0"}`. Pin every required package explicitly in the app. A single exact version of each must satisfy all requirements.
- Include at most 512 entries and 8 MiB uncompressed per archive. Application builds copy each package’s `LICENSE` into `NOTICES.txt`. Packages carry no native build instructions or assets.
- `check`, `test`, `build`, `run`, `dev` and project releases use the same pins. Restart live development after changing dependencies. The [integration test](../tests/libraries.ps1) shows a project with two packages.

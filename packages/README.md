# moi package directory

[Explore packages](https://moi-meta.github.io/moi-registry/) or inspect the [SDK snapshot](registry-v1.json). The following releases support Windows x64, Android arm64-v8a and Android x86_64. The first six packages have independent repositories, MIT licenses, signed release checksums and a minimum SDK version of 0.34.0.

If you set `MOI_REGISTRY` or pass `--registry`, use `https://moi-meta.github.io/moi-registry/registry-v1.json` for the public catalog. Existing projects keep working with their original download URLs and checksums. GitHub redirects the six original package downloads to `moi-meta`.

| Package | Use | Requires | Example |
| --- | --- | --- | --- |
| [moi-icons 0.1.0](https://github.com/moi-meta/moi-icons/tree/v0.1.0) | 32 tintable SVG masks and an animated pulse | Canvas | [Sona](../examples/sona) |
| [moi-forms 0.1.0](https://github.com/moi-meta/moi-forms/tree/v0.1.0) | Validation rules, submission and dirty checks | Scheme | [Daybreak](../examples/daybreak) |
| [moi-i18n 0.1.0](https://github.com/moi-meta/moi-i18n/tree/v0.1.0) | English and Persian messages, integer plurals and reading direction | Scheme | [Folio](../examples/folio) |
| [moi-test 0.1.0](https://github.com/moi-meta/moi-test/tree/v0.1.0) | Component input and RGBA comparisons | Host tests | [Button test](../tests/ecosystem/check.moi) |
| [moi-charts 0.1.0-preview.1](https://github.com/moi-meta/moi-charts/tree/v0.1.0-preview.1) | Animated bars and lines | Canvas | [Report](../tests/ecosystem/main.moi) |
| [moi-markdown 0.1.0-preview.1](https://github.com/moi-meta/moi-markdown/tree/v0.1.0-preview.1) | Headings, paragraphs, lists and fenced code | UI tree | [Report](../tests/ecosystem/main.moi) |
| [mpv 1.0.0](mpv/1.0.0) | Music, video, audio tracks and subtitles via libmpv | moi 0.23.0 or later in 0.x, native ABI 1 | [Sona](../examples/sona) |
| [spectrum 1.0.0](spectrum/1.0.0) | Convert HSV to packed RGB | moi 0.24.0 or later in 0.x, native ABI 1 | [Palette](../examples/palette) |
| [swatches 1.0.0](swatches/1.0.0) | Five-shade ramps and accessible color buttons | moi 0.24.0 or later in 0.x, spectrum 1.0.0 | [Palette](../examples/palette) |

## Use a package

With moi 0.25.0 or later, start in a project directory.

```sh
moi search color
moi info swatches
moi add swatches@1.0.0
moi deps . --target windows
```

Add `(swatches)` to your imports. The CLI also pins Spectrum, which the UI uses for color conversion. Within a running app, `(ramp 165)` returns a list of five RGB values. Pass one value to `(hex-color rgb)` or `(swatch-button key rgb selected? event)`. The button dispatches the event you supply.

Commit `moi.json` alongside your application. Build from the same SDK with local archives available or HTTPS and native archives cached. The bundled source packages work offline. To use mpv offline, build once for each required target to cache its runtime and headers.

## Public catalog

The new packages download on demand from GitHub Releases. A fresh SDK installation and default app need none of them. Commit the resulting pins. After the first download the CLI verifies its local cache on every build. Developers can install the two previews by their exact versions.

```sh
moi add moi-icons
moi add moi-test --dev
moi add moi-charts@0.1.0-preview.1
moi search --registry https://moi-meta.github.io/moi-registry/registry-v1.json
```

Set `MOI_REGISTRY` to the same URL for new releases between SDK versions. Builds use the project lock and do not query the website. The [registry repository](https://github.com/moi-meta/moi-registry) accepts independent submissions.

## Versions and changes

- `moi search` lists all compatible versions. Add a name or description fragment to filter. `--json` provides machine-readable results for search and info. `--target windows`, `--target arm64-v8a` or `--target x86_64` filters compatibility.
- `moi info name@version` and `moi add name@version` select an exact version, including an explicit prerelease. A bare name selects the highest compatible stable SemVer release. The CLI reports conflicts if different packages require different releases of one namespace.
- `moi update` upgrades compatible stable registry roots together, including test dependencies. Older `sdk:` pins without registry metadata qualify when the index lists the same bundled source, version and digest. It skips preview versions, standalone archive pins and packages absent from the chosen index. Existing registry digests must match. A conflict leaves the entire project file unchanged.
- `moi update name` explicitly selects the latest compatible stable version. Use `moi update name@version` for a specific version. An update may also change exact indirect requirements. Direct pins remain fixed until you change them. A digest change under an existing version is rejected.
- `moi remove name` drops that pin and any unused indirect pins. First remove imports and callers. Removing a dependency another package requires fails. To keep an indirect dependency independently, run `moi add name@version` before removing its parent.
- Package changes validate the entire graph and archives before replacing the project file. Failed edits leave the existing pins unchanged. `moi deps` and ordinary builds never select a new version or fetch an index.

## Distribution and terms

The [0.24.0 release](https://github.com/moi-meta/moi/releases/tag/v0.24.0) also provides independently downloadable ZIPs. Use the signed release checksums for those archives. The SDK pins use the [canonical source digest](../docs/libraries.md#migrating-media-projects), which differs from a ZIP digest.

Read the terms for [mpv](mpv/1.0.0/LICENSE), [Spectrum](spectrum/1.0.0/LICENSE) and [Swatches](swatches/1.0.0/LICENSE). Those three older packages retain their original terms. Media builds also carry third-party notices and terms. A registry listing makes no grant of rights.

See [Authoring](../docs/plugins.md) and [Contributing and running a registry](CONTRIBUTING.md).

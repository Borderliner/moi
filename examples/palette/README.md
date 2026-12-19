# Palette

Choose a hue in 15° steps, pick a shade, then copy its hex value. The app combines the [moi-spectrum native package](https://github.com/moi-meta/moi-spectrum/tree/v2.1.1) and the [moi-swatches UI package](https://github.com/moi-meta/moi-swatches/tree/v4.0.1). The app owns the selection and clipboard action.

```sh
moi run examples/palette --target windows
moi run examples/palette --target arm64-v8a --serial DEVICE_ID
```

See [main.moi](main.moi) for the selection model, clipboard handler and swatch layout. The [manifest](moi.json) pins `moi-swatches` directly. It brings in `moi-spectrum` for color conversion. Inspect the graph with `moi info moi-swatches` and restore the verified ZIPs with `moi deps examples/palette`. Both packages also support Linux x64 and macOS on Intel and Apple silicon. Run `moi test examples/palette` for hue wrapping and clipboard feedback.

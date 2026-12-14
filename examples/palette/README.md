# Palette

Choose a hue in 15° steps, pick a shade, then copy its hex value. The app combines the [Spectrum native package](../../packages/spectrum/1.0.0) and the [Swatches UI package](../../packages/swatches/1.0.0). The app owns the selection and clipboard action.

```sh
moi run examples/palette --target windows
moi run examples/palette --target arm64-v8a --serial DEVICE_ID
```

See [main.moi](main.moi) for the selection model, clipboard handler and swatch layout. The manifest pins both packages. No codec or network dependency is required.

# Palette

Choose a hue in 15° steps, pick a shade, then copy its hex value. The app combines the [Spectrum native package](https://github.com/moi-meta/spectrum/tree/v1.0.1) and the [Swatches UI package](https://github.com/moi-meta/swatches/tree/v2.0.0). The app owns the selection and clipboard action.

```sh
moi run examples/palette --target windows
moi run examples/palette --target arm64-v8a --serial DEVICE_ID
```

See [main.moi](main.moi) for the selection model, clipboard handler and swatch layout. The manifest pins both packages. The first build downloads both packages. Subsequent builds work offline with the verified cache.

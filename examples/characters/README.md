# Characters

Type or paste text to compare graphemes with Unicode code points. The opening example includes an e with a combining accent and a hand with a skin tone. Each pair forms a single grapheme. The preview lists up to 20 code points.

```powershell
./moi.ps1 test examples/characters
./moi.ps1 run examples/characters --target windows
./moi.ps1 build examples/characters --target arm64-v8a
```

The [model](characters/model.moi) uses [`extend-effects`](../../docs/runtime.md#composing-updates) to keep the edit timer and cancel the previous worker in one update. After 180 ms without edits, [`perform-when`](../../docs/async.md#conditional-work) starts the count. Clearing the field cancels both the timer and the work.

The [view](main.moi) keeps the last result mounted during [`container/slide`](../../docs/motion.md#sliding-a-panel). A long sequence scrolls with [`container/marquee`](../../docs/motion.md#scrolling-a-title). Reduced motion holds it at the start. The label keeps the full preview for assistive technology. Everything runs locally without a media or network library.

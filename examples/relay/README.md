# Relay

Count primes up to one million on two Chez threads. A bounded inbox lets the producers run eight batches ahead. Each message contributes one partial count to the model. The only code touching the model is the update function on the application thread.

```sh
moi test examples/relay
moi run examples/relay --target windows
moi build examples/relay --target arm64-v8a --release
```

The [project](moi.json) pins `moi-channels`. For a native desktop run, choose `windows`, `linux` or `macos` on the corresponding host. The [counting test](tests/count.moi) runs without a window.

Press **Count primes** to start. A complete run finds 78,498 primes. Try cancelling mid-run and starting again. The event source detaches, cancels and joins its two children, including a sender blocked on a full buffer. Each batch carries the run number so an already queued result cannot modify a later count.

See [moi-channels](https://github.com/moi-meta/moi-channels) for rendezvous, selection, pipelines and topic subscriptions.

Run `moi deps examples/relay` from the SDK checkout. The [channel package](https://github.com/moi-meta/moi-channels/tree/v0.1.1) describes its own scope, task and clause forms for [both editors](../../docs/extensions.md). Try Go to Definition on a received value in [the tests](tests/count.moi).

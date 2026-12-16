# Relay

Count primes up to one million on two Chez threads. A bounded inbox lets the producers run eight batches ahead. Each message contributes one partial count to the model. The only code touching the model is the update function on the application thread.

```sh
moi run examples/relay --target windows
```

Press **Count primes** to start. A complete run finds 78,498 primes. Try cancelling mid-run and starting again. The event source detaches, cancels and joins its two children, including a sender blocked on a full buffer. Each batch carries the run number so an already queued result cannot modify a later count.

See [moi-channels](https://github.com/moi-meta/moi-channels) for rendezvous, selection, pipelines and topic subscriptions.

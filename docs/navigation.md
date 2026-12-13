# Navigation

Keep navigation in the application model. Each visit has an identity, a symbolic route name, an optional argument and optional state. The same note can be open in two tabs without sharing a text selection or draft.

```scheme
(import (chezscheme) (prefix (moi navigation) nav:))

(define home (nav:start (nav:screen 'folders) (nav:screen 'search)))
(define reading (nav:push home (nav:screen 'note 42 "Draft")))
(define edited (nav:set-state reading "First revision"))
(define searching (nav:select-tab edited 'search))
(nav:state (nav:current (nav:back searching)))  ; "First revision"
```

The initial screens name the tabs. `nav:tab-names` lists them in declaration order. `nav:active-tab` returns the current name. `nav:screens` lists visits on the active tab, top first. Inspect a visit with `nav:id`, `nav:name`, `nav:argument` and `nav:state`.

- `nav:push` adds a visit. `nav:replace` replaces the top with a new visit. `nav:set-state` updates that visit without changing its ID.
- `nav:select-tab` switches stacks. `nav:reset-tab` unwinds the active stack to its oldest visit.
- `nav:back` pops once, returns from a secondary root to the first tab or leaves the model unchanged at the first root. `nav:can-go-back?` tells the host when to intercept Back.

## Restoration

`(nav:snapshot navigation)` returns a versioned list of tabs and visits. Use serializable values for arguments and state. Save that list to application storage on changes that must survive termination. Keep sensitive data out of snapshots.

`(nav:restore initial data accept?)` rebuilds the stacks with fresh IDs. It returns `initial` for malformed snapshots, a changed tab set or a visit rejected by `accept?`. Check each visit’s route, argument, state type and referenced records. Only read data from your application’s own storage. Do not feed incoming URLs to the Scheme reader.

## Link matching

`(nav:link-parts "folio" "folio://note/42")` returns `("note" "42")`. The matcher accepts a literal scheme followed by nonempty, slash-separated components containing ASCII letters, digits, dots, underscores, hyphens or tildes. It rejects dot segments, escapes, queries, fragments and URLs over 2,048 characters. Treat all links as untrusted. Match the exact path and validate the ID against application data before navigating.

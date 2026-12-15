# Navigation

Keep navigation in the application model. Each visit has an identity, a symbolic route name, an optional argument and optional state. The same note can be open in two tabs without sharing a text selection or draft.

```scheme
(import
  (chezscheme)
  (prefix (moi navigation) nav:))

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

## Screen host

Import `(moi navigation ui)` to compose a screen host, tab row or overlay. Render each visit from its argument and state. During a transition the host can render the previous visit beneath the active one. Keep rendering free of side effects. The outgoing layer is inert and excluded from snapshots. Pass the available width in logical coordinates to `host`. Keep the host at the root of your view so it receives Back.

```scheme
(import
  (chezscheme)
  (prefix (moi view) view/)
  (prefix (moi layout) l:)
  (prefix (moi navigation) nav:)
  (prefix (moi navigation ui) navigation-ui:))

(define (update model event)
  (case (car event)
    [(navigation) (nav:handle model event)]
    [(open) (nav:push model (nav:screen 'detail))]
    [else model]))

(define (render visit)
  (case (nav:name visit)
    [(home) (view/button 'open "Read" '(open))]
    [(detail) (view/label 'story "Swipe from the left edge to return")]))

(view/run-sized (nav:start (nav:screen 'home)) update
  (lambda (model area) (navigation-ui:host 'pages model (l:width area) render)))
```

Return `(navigation-ui:tabs key navigation label-procedure)` inside a screen to switch tabs. The procedure receives a tab symbol and returns its accessible label. Both the tab row and host send `navigation` events. Apply `nav:handle` to the navigation value in your update procedure. At the first root, Back is left to the platform.

The edge gesture starts within 18 logical units. It previews the previous screen without allowing interaction with it. Release after traveling one third of the width to return. Pass `'rtl` as the last argument to `host` to use the right edge. [Shared elements](motion.md#screen-entry-and-shared-elements) carry bounds between screens. Use `view/shared` on both controls.

## Modal layers

`(navigation-ui:dialog key base content dismiss-message)` centers the content. `navigation-ui:bottom-sheet` aligns it to the bottom. Set the panel size with `view/size` and wrap its controls in a themed surface. Use `#f` as content when closed so the base keeps its identity. While open, only the panel participates in keyboard and accessibility traversal. Tapping the dimmed background or pressing Back sends the dismiss message. Supply a visible close control as well.

### Platform delivery

Set `"linkScheme": "moi-notes"` in `moi.json` to register a custom URI scheme for an Android project. Use a lowercase name specific to your application. Build and install it again after changing the manifest setting. Projects without this setting do not register a URI filter.

Android starts the app or forwards an intent to the existing top activity. Windows accepts `moi.exe --open moi-notes://note/42` on launch. Protocol registration on Windows is up to your installer. Both deliver `(open-url "moi-notes://note/42")` on the application thread after `start`. The host queues up to eight links while starting or paused. Keep URLs to 2,048 printable ASCII characters without spaces.

```scheme
[(open-url)
 (let ([path (nav:link-parts "moi-notes" (cadr event))])
   (if (equal? path '("settings"))
       (nav:push model (nav:screen 'settings))
       model))]
```

On Windows run `pwsh -File tests/links.ps1`. Add `-Serial emulator-5584` for the Android cold and running cases.

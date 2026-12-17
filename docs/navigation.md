# Navigation

Keep navigation in the application model. Each visit has an identity, a symbolic route name, an optional argument and optional state. The same note can be open in two tabs without sharing a text selection or draft.

```scheme
(import
  moi/navigation)

(def home (navigation/start (navigation/screen 'folders) (navigation/screen 'search)))
(def reading (navigation/push home (navigation/screen 'note 42 "Draft")))
(def edited (navigation/set-state reading "First revision"))
(def searching (navigation/select-tab edited 'search))
(navigation/state (navigation/current (navigation/back searching)))  ; "First revision"
```

The initial screens name the tabs. `navigation/tab-names` lists them in declaration order. `navigation/active-tab` returns the current name. `navigation/screens` lists visits on the active tab, top first. Inspect a visit with `navigation/id`, `navigation/name`, `navigation/argument` and `navigation/state`.

- `navigation/push` adds a visit. `navigation/replace` replaces the top with a new visit. `navigation/set-state` updates that visit without changing its ID.
- `navigation/select-tab` switches stacks. `navigation/reset-tab` unwinds the active stack to its oldest visit.
- `navigation/back` pops once, returns from a secondary root to the first tab or leaves the model unchanged at the first root. `navigation/can-go-back?` tells the host when to intercept Back.

## Restoration

`(navigation/snapshot navigation)` returns a versioned list of tabs and visits. Use serializable values for arguments and state. Save that list to application storage on changes that must survive termination. Keep sensitive data out of snapshots.

`(navigation/restore initial data accept?)` rebuilds the stacks with fresh IDs. It returns `initial` for malformed snapshots, a changed tab set or a visit rejected by `accept?`. Check each visit’s route, argument, state type and referenced records. Only read data from your application’s own storage. Do not feed incoming URLs to the Scheme reader.

## Link matching

`(navigation/link-parts "folio" "folio://note/42")` returns `("note" "42")`. The matcher accepts a literal scheme followed by nonempty, slash-separated components containing ASCII letters, digits, dots, underscores, hyphens or tildes. It rejects dot segments, escapes, queries, fragments and URLs over 2,048 characters. Treat all links as untrusted. Match the exact path and validate the ID against application data before navigating.

## Screen host

Import `moi/navigation/ui:navigation-ui` to compose a screen host, tab row or overlay. Render each visit from its argument and state. Push and Back slide each page as a unit inside the host’s bounds. Tab selection switches in place. During a transition the host can render the previous visit beneath the active one. Keep rendering free of side effects. The outgoing layer is inert and excluded from snapshots. Pass the available width in logical coordinates to `host`. Keep the host at the root of your view so it receives Back.

```scheme
(import
  moi/view
  moi/layout
  moi/navigation
  moi/navigation/ui:navigation-ui)

(defevent update [model event]
  (on (navigation & _)
    => (navigation/handle model event))
  (on (open)
    => (navigation/push model (navigation/screen :detail)))
  (else => model))

(defn render [visit]
  (case (navigation/name visit)
    [(home) (view/button 'open "Read" '(open))]
    [(detail) (view/label 'story "Swipe from the left edge to return")]))

(view/run-sized (navigation/start (navigation/screen 'home)) update
  (fn [model area] (navigation-ui/host 'pages model (layout/width area) render)))
```

Return `(navigation-ui/tabs key navigation label-procedure)` inside a screen to switch tabs. The procedure receives a tab symbol and returns its accessible label. Both the tab row and host send `navigation` events. Apply `navigation/handle` to the navigation value in your update procedure. At the first root, Back is left to the platform.

The edge gesture starts within 18 logical units. It previews the previous screen without allowing interaction with it. Release after traveling one third of the width to return. Pass `'rtl` as the last argument to `host` to use the right edge. [Shared elements](motion.md#screen-entry-and-shared-elements) carry bounds between screens. Use `view/shared` on both controls.

## Modal layers

`(navigation-ui/dialog key base content dismiss-message)` centers the content. `navigation-ui/bottom-sheet` aligns it to the bottom. Set the panel size with `view/size` and wrap its controls in a themed surface. Use `#f` as content when closed so the base keeps its identity. While open, only the panel participates in keyboard and accessibility traversal. Tapping the dimmed background or pressing Back sends the dismiss message. Supply a visible close control as well.

Keep the host key stable through opening, closing and reversal. The backdrop fades without sliding. The panel and its controls move together from the physical edge or a short vertical offset for dialogs. A closing panel stops accepting input immediately. The underlying page stays inert until exit finishes, then its surviving focused control regains focus. Reduced motion settles immediately. Customize the theme’s `move` curve for timing.

Outside dismissal defaults to enabled for dialogs, sheets and drawers. Pass a final `#f` after the dismissal event (after the side for drawers) to turn it off. Use `(navigation-ui/dialog key base content dismiss-message #f)` to ignore outside taps while keeping Back and Escape available. The same option works through `controls/dialog`. Taps on empty space inside the panel never dismiss it.

### Platform delivery

To send a web link to another application, use [system/open-url!](system.md#open-a-web-link).

Set `"linkScheme": "moi-notes"` in `moi.json` to register a custom URI scheme for an Android project. Use a lowercase name specific to your application. Build and install it again after changing the manifest setting. Projects without this setting do not register a URI filter.

Android starts the app or forwards an intent to the existing top activity. On Windows, Linux and macOS, launch the executable with `--open moi-notes://note/42`. Desktop protocol registration is up to your installer. All targets deliver `(open-url "moi-notes://note/42")` on the application thread after `start`. The host queues up to eight links while starting or paused. Keep URLs to 2,048 printable ASCII characters without spaces.

```scheme
[(open-url)
 (let ([path (navigation/link-parts "moi-notes" (cadr event))])
   (if (equal? path '("settings"))
       (navigation/push model (navigation/screen 'settings))
       model))]
```

On Windows run `moi test --suite links`. Add `--serial emulator-5584` for the Android cold and running cases.

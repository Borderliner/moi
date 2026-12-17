;; Compatibility for applications and published libraries targeting moi 0.35–0.37.
(library (moi container)
  (export run run-sized run-viewport system-bars! autofocus on-submit on-back on-wheel
          scroll-view lazy-column estimated-height content-padding scroll-indicators scroll-to scroll-by scroll-position scroll-limit
          scroll-to! scroll-by! node-visible-bounds
          with for define-component memo
          switch radio slider slider-preview progress-bar choice node-range slider-track accessible-name node-accessible-name
          row column stack inset size label button text-button node-text-button? checkbox field canvas spacer
          field-content field-text-bounds focus-within?
          text-area input-mode validation-error direction selection selected-text
          node-input-mode node-error node-multiline? node-direction
          disabled inert selected paint gestures focus-visible? default-paint
          at paint-local interaction root-animation presence slide-in slide-out
          transition enter-from slide shared offset animate animated animation-time marquee advance! animating? reduced-motion? set-reduced-motion!
          reduce-motion? transparency?
          themed type-style surface node-theme node-type node-finish
          keyed typography corner-radius checkmark icon-button
          node-font-size node-font-weight node-text-color node-radius node-icon
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor input!
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter)
  (import (moi view)))

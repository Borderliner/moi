;; Compatibility for applications and published libraries targeting moi 0.35–0.37.
(library (moi container tree)
  (export with for define-component memo
          forget-components! component-cells
          text-area input-mode validation-error direction selection selected-text
          node-input-mode node-error node-multiline? node-direction
          field-hit field-move tree-editor hidden-source? backdrop inherit-actions constrain-like
          switch radio slider slider-preview progress-bar choice matrix tooltip active-tooltip placeholder node-range slider-track accessible-name node-accessible-name
          row column stack inset size label button text-button node-text-button? checkbox field canvas spacer
          field-content field-text-bounds focus-within?
          scroll-view lazy-column estimated-height content-padding scroll-indicators scroll-to scroll-by scroll-position scroll-limit
          scroll-to! scroll-by! node-visible-bounds
          tree-revision tree-dragging tracking-position?
          themed type-style surface node-theme node-type node-finish
          keyed typography corner-radius checkmark icon-button
          node-font-size node-font-weight node-text-color node-radius node-icon
          disabled inert selected paint gestures focus-visible? at interaction root-animation
          presence slide-in slide-out
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter node-children
          transition enter-from slide shared offset animate animated animation-time marquee make-frame-painter advance! animating? reduced-motion? set-reduced-motion!
          autofocus on-submit on-back on-wheel back-message input!)
  (import (moi view tree)))

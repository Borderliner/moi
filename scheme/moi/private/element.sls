(library (moi private element)
  (export make-element element? element-key element-kind element-options
          element-children element-dynamic? with clip-children)
  (import (chezscheme))

  ;; Elements are values. Modifiers return a new description so a shared
  ;; subtree can be used in several places without sharing interaction state.
  (define-record-type (element new-element element?)
    (fields key kind options children dynamic?))
  (define (make-element key kind options children)
    (new-element key kind options children
      (or (eq? kind 'memo) (exists element-dynamic? children))))

  (define (with el key value)
    (make-element (element-key el) (element-kind el)
      (cons (cons key value) (element-options el)) (element-children el)))

  ;; Navigation clips each visit to the host without introducing a scroll lane.
  (define (clip-children el) (with el 'clip-children #t)))

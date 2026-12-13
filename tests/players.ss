;; Load both implementations into one process. Compare observable values
;; rather than record identity, which belongs to each project's library.
(import (chezscheme) (prefix (sona model) s:) (prefix (mona model) m:)
        (prefix (sona playlist) s:) (prefix (mona playlist) m:))

(define paths '("Morning.flac" "Film.mkv" "Morning.flac" "Evening.mp3"))
(define (compare-queues a b)
  (assert (equal? (s:deck-id a) (m:deck-id b)))
  (assert (equal? (s:deck-status a) (m:deck-status b)))
  (assert (equal? (s:deck-playing-video a) (m:deck-playing-video b)))
  (assert (equal? (s:deck-likes a) (m:deck-likes b)))
  (assert (equal? (map s:title (s:collection a)) (map m:Track-title (m:collection b))))
  (assert (equal? (s:write-m3u (map s:source (s:local-music a)))
                  (m:write-m3u (map m:Track-source (m:local-music b))))))

(define a (s:toggle-like (s:add-sources (s:make-deck) paths)))
(define b (m:toggle-like (m:add-sources (m:make-deck) paths)))
(for-each
  (lambda (tab)
    (let ([x (s:deck-update a [filter tab])] [y (m:deck-update b [filter tab])])
      (compare-queues x y)
      (compare-queues (s:sequence-step x 1 #f) (m:sequence-step y 1))
      (compare-queues (s:sequence-step x -1 #f) (m:sequence-step y -1))))
  '(all liked music video))
(let ([x (s:learn-format (s:sequence-step a 1 #f) 127 #t)]
      [y (m:learn-format (m:sequence-step b 1) 127 #t)])
  (compare-queues x y)
  (assert (= (s:seek-offset x 'right) (m:seek-offset y 'right) 10))
  (assert (= (s:deck-light (s:adjust-video x 'left .2 'drag))
             (m:deck-light (m:adjust-video y 'left .2 'drag)))))
(display "PASS Sona and Mona agree on import, navigation, favorites, M3U and video controls\n")

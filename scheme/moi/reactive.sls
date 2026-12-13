(library (moi reactive)
  (export signal computed signal? computed? get peek set-value! update! batch watch!
          dependencies describe)
  (import (moi private reactive)))

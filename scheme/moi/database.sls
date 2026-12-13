(library (moi database)
  (export open-database database? close! with-database transaction execute! query
          sql-null last-insert-id schema-version database-error? database-error-code)
  (import (chezscheme) (moi private sqlite)))

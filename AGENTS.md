# Working on moi

## Atomic commits

- Commit each logical change independently. Include the tests and documentation needed for that change in the same commit.
- Separate unrelated fixes, refactors and formatting changes. Each commit should build and be independently reviewable and reversible.
- Stage only the intended changes. Review the staged diff, run the relevant checks and describe the change in the commit subject.
- Use the maintainer's configured Git identity and signing settings. Keep generated builds, SDKs and local credentials out of Git.

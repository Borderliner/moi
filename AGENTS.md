# Working on moi

## Atomic commits

- Commit each logical change independently. Include the tests and documentation needed for that change in the same commit.
- Separate unrelated fixes, refactors and formatting changes. Each commit should build and be independently reviewable and reversible.
- Stage only the intended changes. Review the staged diff, run the relevant checks and describe the change in the commit subject.
- Use the maintainer's configured Git identity and signing settings. Keep generated builds, SDKs and local credentials out of Git.

## Releases

- Follow [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html) and the [public API policy](README.md#versioning). The initial release is `0.1.0`.
- Choose the version from the combined changes since the last release. A commit alone does not trigger a release.
- For a release, match Android `versionName` to the SemVer string, increment the independent Android `versionCode`, and verify both APKs. Use a signed annotated Git tag named `v<version>` on the release commit.
- Never move a published release tag or replace artifacts for a released version. Issue a new version for changes.

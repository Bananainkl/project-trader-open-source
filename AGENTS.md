# Codex release contract

For every task that changes shipped behavior, Codex must complete the release workflow before reporting the task finished:

1. Bump the semantic version in `package.json` and `package-lock.json`.
2. Add a user-facing entry to `CHANGELOG.md` and replace `RELEASE_NOTES.md` with the notes for that version.
3. Run `npm ci` and `npm run build` plus an appropriate credential/path scan.
4. Commit all reviewed source and documentation changes. The local post-commit hook pushes the commit to GitHub automatically.
5. Create and push an annotated `v<version>` tag. `.github/workflows/release.yml` then creates the public GitHub Release from `RELEASE_NOTES.md`.
6. Verify the remote commit, public Release page, version, notes, and downloadable source archives. Attach any separately validated build artifact when the release includes one.

Do not publish a release if tests, secret scanning, licensing checks, or packaging verification fail. Never include credentials, private datasets, local paths, audit captures, or unreviewed generated output.

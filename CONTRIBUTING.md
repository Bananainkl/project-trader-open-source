# Development Workflow

Use `main` as the stable branch. Keep generated builds, local credentials, screenshots, and release archives out of commits.

## Local verification

```bash
npm ci
npm run build
```

For the macOS target, use the XcodeGen and `xcodebuild` commands documented in `README.md`.

## Submit a change

Create a topic branch and open a pull request:

```bash
git switch -c feature/short-description
git commit -m "Describe the change"
git push -u origin feature/short-description
```

Before committing, review `git status` and the staged diff. Never commit credentials, private market data, or generated artifacts.

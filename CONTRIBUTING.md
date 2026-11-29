# Contributing

## Workflow

`main` is protected. Nobody pushes to it directly — every change goes through a pull request, including the repo owner's.

1. Branch off `main`: `git checkout -b feat/short-name`
2. Commit and push the branch.
3. Open a pull request against `main`.
4. Answer every review comment. CodeRabbit and Devin Review both review each PR automatically.
5. Once the required checks pass and the owner has approved, the PR is merged. At this revision CodeRabbit is the only automated check — `flutter analyze` and `flutter test` are the gate until the CI workflow lands.

## Before you open the PR

```bash
flutter analyze
flutter test
```

Both must pass. `flutter analyze` is expected to report **no issues** — fix warnings rather than ignoring them. If a test fails for a reason you believe is unrelated, say so in the PR body instead of skipping it.

## Strings

User-facing text goes through the l10n setup described in `l10n.yaml`. Do not hardcode Bangla or English strings in widgets — a hardcoded string silently drops the other language.

## Review comments

Every comment gets one of two replies:

- what you changed to address it, or
- why it does not apply here.

Then resolve the thread. A PR with open threads is not ready to merge.

## Secrets

Never commit API keys, tokens or service-account files. If you need a new value, name it in the PR — never paste the value itself there, because everyone who can read the PR can read it. The owner provisions the real value in the build environment.

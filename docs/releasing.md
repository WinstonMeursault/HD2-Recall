# Releasing Recall

Only the personal repository owner dispatches **Actions → Release** on `main`. Merging a PR, pushing a commit or creating a tag never publishes an installer by itself. The app uses ad hoc signing. No Apple account or signing certificate belongs in this workflow.

## One-time repository setup

- Keep the Apache 2.0 license commit as the root of the history. Clone the existing remote before importing source files. Check with `git rev-parse --show-object-format`. The upstream repository is SHA-256 and cannot fetch SHA-1 objects. Use a first product commit such as `feat: launch Mac apps with arrow sequences`.
- Enable squash merges only, with the PR title as the default message. Enable private vulnerability reporting in **Settings → Code security**.
- Install a dedicated GitHub App on this repository alone. Give it **Contents → Read and write** and no other write permissions. Disable webhooks if unused. This app commits versions and publishes releases. Its private key is unrelated to Apple signing.
- Create a GitHub Environment named `release`. Restrict deployments to the selected **branch** `main`. Store the app client ID in the environment variable `RELEASE_APP_CLIENT_ID` and the PEM private key in the environment secret `RELEASE_APP_PRIVATE_KEY`. Keep credentials out of repository files and PR jobs. Dry runs need no private key.
- After CI has run, protect `main` with a branch ruleset requiring a PR, one approval, resolved review threads and the checks **Conventional Commits**, **Swift quality and tests** and **Conventional PR title**. Allow the repository admin and release App to bypass this ruleset for direct pushes. In a separate ruleset block force pushes and deletion for everyone.
- Restrict creation of `v*` tags to the release App and owner. Use a separate rule to block moving or deleting published version tags. Review write access carefully. GitHub collaborators with write access can manage releases outside the workflow. Prefer forks for external contributions.

## Publish

1. Select `main` and leave **Dry run** on. Inspect the proposed version and notes in the run summary. The pinned [Commitizen](https://commitizen-tools.github.io/commitizen/commands/bump/) CLI uses Git directly and works with the repository's SHA-256 history.
2. The first release uses **auto** and starts at **1.0.0 (1)**. Afterward **auto** uses the highest eligible change since the previous version tag. Documentation-only batches do not release. Use **patch**, **minor** or **major** for an intentional override.
3. Confirm the head of `main` still matches the reviewed revision and rerun the workflow with **Dry run** off. It validates commits and the build, prepares the version commit and tag locally, then builds the DMG from that commit. The build number increments once per subsequent release.
4. After verification, the workflow requests a short-lived token, pushes the commit and tag atomically, and publishes the DMG and its SHA-256 file. A concurrent update to `main` stops the push. Inspect the release assets and test a browser download on a clean Mac.

If building fails, fix the cause and run **auto** again. If the push succeeded but asset publication failed, keep `main` at that version commit and select **retry**. This uses the existing tag, rebuilds the same revision and finishes the unpublished release. It refuses to overwrite a public release. If the branch advanced, inspect the tagged revision before recovery and never force-push or move the tag.

## Local verification

Run `bash Tests/release.sh` in an environment with the pinned Commitizen dependency. This covers a SHA-256 history, dry run, first release, retry, no-op, version increments and invalid commits. For desktop packaging use `zsh Tools/release.zsh`. From the download directory verify the checksum with `shasum -a 256 -c Recall-1.0.0.dmg.sha256` for the first version.

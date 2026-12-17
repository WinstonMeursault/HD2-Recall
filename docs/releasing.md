# Releasing Recall

Open [Actions → Release](https://github.com/tropical-algae/Recall/actions/workflows/release.yml) as the repository owner. Choose **Run workflow** on `main`. Pushes, PRs and tags never publish a release on their own.

1. Keep **auto** and the preview checkbox selected. The Linux job checks commit messages and shows the proposed version and notes in the run summary. It skips packaging and publishing.
2. Check that `main` still points to the reviewed commit. Start a new run with the preview checkbox cleared. The macOS job prepares the version commit and tag locally, runs the Swift checks and builds the Universal DMG from that commit.
3. The workflow pushes the commit and tag together and publishes the DMG and its SHA-256 checksum. Check the [release assets](https://github.com/tropical-algae/Recall/releases) and verify the download with `shasum -a 256 -c Recall-1.0.0.dmg.sha256`, replacing the version as needed.

The first **auto** release is **1.0.0 (1)**. Later releases follow [Conventional Commits](../CONTRIBUTING.md#submit-a-change). Documentation-only changes skip automatic releases. Use **patch**, **minor** or **major** for an explicit bump after the first release.

## Permissions

Only the manual release job requests `contents: write` through GitHub’s built-in `GITHUB_TOKEN`. No extra credentials or environment setup is required. Builds use ad hoc signing.

Repository rules must allow the workflow to push to `main` and create `v*` tags. The token does not inherit the owner’s bypass permissions. Rules requiring a PR for every update can block publication. Keep force pushes and tag deletion disabled.

## Recovery

- If the build or atomic push fails, fix the cause, review the current `main` and run **auto** again.
- If the tag was pushed but the release is still unpublished, use **retry** with preview cleared while `main` still points to that tag. This rebuilds the same version. If the branch has advanced, inspect the tagged revision before recovery. Never move a published tag.

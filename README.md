# meta

Shared, cross-repository and cross-machine setup of [rokath](https://github.com/rokath)'s repositories, for example the universal rules for AI coding agents.

`meta` is always checked out **next to** the other repositories (`../meta`), on Linux, macOS and Windows alike.

> **This repository is public.** Private or machine-specific information (machine names, local paths, device lists, credentials) does not belong here; it is kept in a private repository.

| Folder | Content |
|--------|---------|
| [`ai/`](./ai/) | Universal agent rules, Claude Code hook, keybindings, templates for repositories |
| [`syncthing/`](./syncthing/) | Syncthing maintenance script and shared ignore list (German) |
| [`repos/`](./repos/) | Notes on the public repositories |
| [`scripts/`](./scripts/) | Helper scripts, for example `sync-repos.sh` |

## Sync All Repositories

```sh
bash scripts/sync-repos.sh            # default: the folder containing meta, e.g. ~/repos
bash scripts/sync-repos.sh ~/other/folder
```

For each repository the script fetches from the remote and fast-forwards only if there are no local changes and no unpushed commits. Everything else is only reported.

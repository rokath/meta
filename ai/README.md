# Agent Setup in Brief

How AI coding agents are set up in the maintainer's repositories. Binding rules: [AGENTS.md](./AGENTS.md).

`meta` is always checked out next to the other repositories, so every repository reaches it as `../meta`.

## Files

| File | Purpose |
| --- | --- |
| [AGENTS.md](./AGENTS.md) | Universal rules: start gate, session start, language, git, handoff, cross-platform, public/private |
| [claude/session-start.sh](./claude/session-start.sh) | Claude Code SessionStart hook: read-only checks (keybindings, git, meta up to date) |
| [claude/keybindings.json](./claude/keybindings.json) | Template for `~/.claude/keybindings.json`: Enter = newline, Ctrl+X then S (or Ctrl+Enter) = submit |
| [templates/](./templates/) | Files to copy into a repository that should use these rules |

## Using It in a Repository

Copy the files from [templates/](./templates/) into the repository root:

| File in the repository | Content |
| --- | --- |
| `AGENTS.md` | Pointer to `../meta/ai/AGENTS.md`, then the project rules |
| `CLAUDE.md` | Imports `../meta/ai/AGENTS.md` and `AGENTS.md` (Claude Code asks once to allow the import from outside the repository) |
| `.claude/settings.json` | Registers the shared SessionStart hook |
| `.claude/commands/handoff.md` | `/handoff` command; points to section 4 of the universal rules |
| `docs/Handoff.md` | State shared between sessions and PCs (repository-specific) |

Claude Code reads commands only from the project or `~/.claude/commands/`, therefore each repository carries the small `handoff.md` stub instead of a symlink (symlinks need special rights on Windows).

Other agents (Codex, Cursor, Copilot, …) ignore `.claude/`. They read `AGENTS.md`, follow the pointer and have to run the session start checks themselves.

## SessionStart Hook (Claude Code)

When Claude Code starts, resumes or clears a session, it runs `../meta/ai/claude/session-start.sh` before any prompt is typed. The script:

* shows a short status to the user, with ✅ for OK and ⚠️ for anything that needs attention (keybindings installed? branch behind `origin`? local changes? `meta` behind?),
* passes the results and `docs/Handoff.md` to the agent.
* runs `../pri/setup/session-start-check.sh` if it exists (the maintainer's private checks, for example whether the Syncthing settings of this machine are saved) and shows its lines.

It changes nothing. It needs `bash` and `git`; on Windows Claude Code runs it in Git Bash. Claude Code may ask once whether to trust the project's hooks. Review or disable it with `/hooks`.

## Keybindings (Claude Code, optional)

`~/.claude/keybindings.json` is per user and applies to **all repositories on that PC**. The agent offers to copy the template and copies it only after approval. It takes effect at the next start of Claude Code.

| Key | Action |
| --- | --- |
| Enter | insert a newline |
| Ctrl+X, then S | submit (use this if Ctrl+Enter does nothing) |
| Ctrl+Enter | submit, only if the terminal passes it on as a separate key |

Observed: in Git Bash on Windows, Ctrl+Enter does not submit, Ctrl+X then S does.

## Switching PCs

Type `handoff` (or `/handoff` in Claude Code). The agent commits pending work after approval, updates `docs/Handoff.md`, then commits and pushes. If nothing essential happened in the session, `docs/Handoff.md` stays unchanged.

# homeslice: Claude Code primary machine — task list

Goal: one command on the MacBook (`hs`) → land in a persistent tmux session on
the Mac mini (`homeslice`, Intel, macOS 15, over Tailscale) with Claude Code and
the same config as the laptop.

Background: `~/src/homeslice-remote-claude-code-setup.md` on the mini (July
plan: power, keys, Tailscale, break-glass). Most of that was done.

Legend: `[x]` done · `[ ]` todo · `[~]` in progress · **(you)** needs you at a
keyboard/browser.

## Already in place (verified 2026-12-19)

- [x] Key-based SSH laptop → mini (`ssh homeslice`), `hs` alias runs `tmux new -A -s main`
- [x] Power: sleep 0, autorestart 1, womp 1; FileVault off; auto-login as lritter
- [x] Tailscale up on both ends (direct connection)
- [x] Mini → GitHub SSH key works (`ssh -T git@github.com`)
- [x] Mini has brew (/usr/local), tmux 3.7b, claude 2.1.212, mosh, gh, node, rg, fzf, jq, uv, starship, direnv, nvim
- [x] Dotfiles symlinked on mini (~/.bash_profile, ~/.bashrc, ~/.config/tmux, ~/.claude/skills)
- [x] tmux.conf already picks the right bash per brew prefix and has `allow-passthrough on`
- [x] Ghostty terminfo installed on mini

## 1. Sync dotfiles (blocks most of the rest)

- [x] Commit + push laptop's uncommitted dotfiles changes (tmux, workmux, deleted skills); ignore skills/.trash + skills/synced
- [x] Mini: `git pull` (27 behind) + `git submodule update --init --recursive`
- [x] Mini: link `~/.config/workmux`, `~/.config/direnv`, `~/.config/yazi`
- [x] `.bashrc`: guard laptop-only leaf completion (it errored on the mini)

## 2. Tools on mini

> **Homebrew gotcha:** Intel + macOS 15 is a Tier 3 platform. Homebrew no longer
> builds Intel bottles, so most formulae compile from source. Go tools are quick
> (brew's go is installed). Rust tools pull in Rust + LLVM (hours), pandoc pulls
> in GHC, and `postgresql@14` is disabled outright. Prefer upstream release
> binaries in `~/.local/bin` for anything that would trigger a toolchain build.

- [x] brew: workmux, stripe, eza, parallel, tpm
- [x] `go install` → ~/go/bin: lazygit, glow, cloud-sql-proxy (brew's go-from-source upgrade failed; log `~/go-install.log`)
- [ ] Release binaries → `~/.local/bin`: fd, zoxide, yazi, duckdb, pandoc (skip whichever you don't need)
- [ ] firebase-cli via `npm i -g firebase-tools` (node is already there) instead of brew
- [x] Postgres: prod/staging are Cloud SQL POSTGRES_17; local dev/test run `postgres:17.7-bookworm` in Docker (colima is running on the mini). Natively the mini only needs the client: `brew install libpq` (18.x, same as laptop); bash_env adds the keg path for either brew prefix
- [ ] Install tmux plugins on mini (tpm `prefix + I`, or the submodules)
- [x] Link `~/.local/bin/wm-claude -> ~/src/dotfiles/workmux/bin/wm-claude` (workmux/bin is untracked on the laptop right now)
- [x] Move mini's claude to the native installer (now 2.1.353, same as laptop; brew cask removed) (it's on brew's /usr/local/bin/claude 2.1.212; laptop runs native 2.1.353, which updates itself)
- [ ] `uv tool install pyright` (the pyright-lsp plugin is enabled)

## 3. Auth on mini

- [x] **(you)** `claude auth login`
- [x] **(you)** `gh auth login`
- [x] **(you)** `gcloud auth login --no-launch-browser --force --update-adc` (no localhost redirect over SSH; open the URL on the laptop, paste the code back). `gcloud-reauth` / prefix C-g now does this automatically over SSH
- [x] Mini: `~/Local/bin -> ~/src/dotfiles/bin` (tmux gcloud chip + C-g call that path)

## 4. Claude Code config on mini

- [x] Port `~/.claude/settings.json` from laptop (per-machine copy; backup `settings.json.bak-pre-port-*` on mini). Changes from the laptop's version:
  - notify hook (terminal-notifier would pop up on the mini, not the laptop) → see §5
  - drop tldraw-offline SubagentStart hook (that path only exists on the laptop)
  - `additionalDirectories` path
  - `voice` (no mic over SSH): leave it on, it just won't do anything remotely
- [x] Add marketplaces + install all 13 enabled plugins (slack/stripe needed the newer Claude)
- [x] User-scope MCP: context7 connected. `notion` added but can't read the keychain over SSH; it isn't logged in on the laptop either (the claude.ai Notion connector is what gets used), so consider removing it on both
- [x] Copy `~/.claude/agents/`, `~/.claude/commands/` (tldraw-offline agent is laptop-only in practice)
- [x] Memory sync: private repo `lritter/claude-memory`, working tree = `~/.claude/projects`, tracks only `*/memory/**`
  - `claude/bin/memory-sync.sh`: `pull` on SessionStart, `push` on Stop (both detach); `now` to sync by hand
  - MEMORY.md merges with `merge=union`; duplicate index lines dropped after each sync
  - HTTPS + `gh auth git-credential`, so no 1Password prompts; log at `~/.cache/claude-memory-sync.log`
  - Tested: concurrent appends from both machines merge; dedupe works
- [ ] Later, maybe: private `lritter/claude-settings` repo symlinked on both (dotfiles is public and settings.json holds SupplyTrace internals; symlinks were tested and work)

- [x] Keychain: unlock is per security session. Fresh SSH sessions see it locked; the tmux server you unlocked it in stays unlocked (`no-timeout` set), and Claude there reads MCP tokens fine (verified 2026-12-19)
  - After a reboot, a new tmux server starts locked → solved by the step 7 LaunchAgent (tmux started in the auto-login desktop session, whose keychain is already unlocked). Fallback: `hs` runs `security unlock-keychain` when it starts a new tmux server

## 5. Making remote feel local

- [ ] PARKED: OSC 777 notifications mini → tmux → ssh → Ghostty. Ghostty `desktop-notifications = true` and macOS permission granted (2026-12-19), but test notifications still don't appear, even sent to a pane that isn't in front. Next test: write the OSC straight to the laptop's hs tty to split Ghostty from tmux/ssh. Meanwhile: Claude's own push notifications to the phone (`agentPushNotifEnabled`, currently false on both)
- [ ] Clipboard: confirm tmux copy → OSC 52 → laptop clipboard works over SSH
- [x] Images (Claude reads the *mini's* clipboard, so laptop screenshots don't paste; Claude Code doesn't document image paste over SSH. Ghostty 1.4 has OSC 5522, see anthropics/claude-code#42712). All in `dotfiles/screenshots/`, laptop install via `screenshots/setup.sh`:
  - screenshots save to `~/Screenshots` and sync automatically (`sync.sh` LaunchAgent, WatchPaths); `latest.png` → newest
  - clipboard images are opt-in only: copy, press the shortcut (`clipsave.sh`), Cmd+V. Saves to `~/Screenshots/clip-*.png`, syncs, puts the path on the clipboard. Tink = ok, Basso = no image, Funk = saved but sync failed
  - drag any `~/Screenshots` file into a remote Claude session: same path on both machines
  - retention 7 days: the mini prunes everything older; the laptop prunes old clip-*.png only; older files aren't re-sent
  - own key `~/.ssh/screenshots_sync` (no 1Password prompts); on the mini it may only run `receive.sh` (exact rsync shape; shell, `--log-file=`, `../` refused). Log: `~/Library/Logs/screenshots-receive.log`
  - `/shot [n] [instruction]` slash command (both machines) reads the newest image(s)
  - [x] **(you)** Shortcuts keyboard shortcut for `clipsave.sh` (verified 2026-12-19)
- [x] Claude push notifications to the phone: `agentPushNotifEnabled: true` on the mini
- [x] Voice input: accepted loss (no mic over SSH)

## Open decisions

- [ ] Security: mini has FileVault off + auto-login, and now holds GitHub, Claude and SupplyTrace gcloud logins. Options: accept; FileVault on (then every reboot needs an unlock, which breaks unattended recovery); or limit what the mini can reach (dev-only gcloud account/role, fine-grained GitHub token)

## 6. Repos + secrets on mini

supply-trace-be (`~/SupplyTrace/src/supply-trace-be`, up to date at 517cca45):
- [x] `.git/hooks/post-checkout` → `dev/hooks/post-checkout`; `pre-commit install` done
- [x] Copied (gitignored): `.local/git-hooks/new-worktree.sh`, `.envrc`, `CLAUDE.local.md`, `.claude/settings.local.json`
- [x] `.local/ai`: files changed in the last 30 days (1,607 files, 407 MB: plans, hub, adr-eval). Mini is the source of truth from now on; older plans stay on the laptop
- [x] Python 3.12.13 via `uv python install` (`python3.12` on PATH); main `.venv` with `.[dev,app,pipeline,cicd]`. pyarrow, apache_beam, fastapi, sqlalchemy, bigquery, supplytrace all import on Intel
- [x] Worktree test (2026-12-19): `git worktree add` → hook linked .envrc/.local/CLAUDE.local.md/settings.local.json, direnv allowed, venv + `pnpm install` OK (27s). Test worktree removed
- [ ] **(you)** `scp -r ~/SupplyTrace/src/supply-trace-be/.local/env homeslice:SupplyTrace/src/supply-trace-be/.local/` (test.env + local/.env; secrets, the agent doesn't read them)
- [ ] `pnpm approve-builds` in `supplytrace/trace-app`: pnpm skipped build scripts for @firebase/util, esbuild, protobufjs, sharp, unrs-resolver, workerd (check how the laptop's install handles these first)
- [ ] Beam GCP IO needs the `pipeline_gcp` extra (`apache-beam[gcp]`), which neither the main venv nor `new-worktree.sh` installs. Laptop's venv only has apitools from an old install (Beam 2.70, outside today's `>=2.73,<2.79`). Decide whether to add it on the mini / to the worktree script
- [ ] Check the SupplyTrace dev stack (`make dev-up`, colima/docker) runs on the Intel mini (needs the env files above)
- [ ] Clone the other active repos: supply-trace-fe, agent-skills, tabprint, kindledeck, cowork-skills

## 7. The one command

- [x] `hs` (dotfiles/bin, on PATH on both): attach/create tmux session (default `main`), reconnect on drop (ssh exit 255), give up after 5 quick failures, set tab title. Falls back to starting tmux from SSH + `security unlock-keychain` if no server is running. `ssh hs` alias still works
- [x] LaunchAgent `io.lritter.tmux-main` on the mini (`homeslice/setup-mini.sh`): starts tmux `main` at login in the desktop session, so its keychain is unlocked after reboots. Creation path only verifiable by rebooting
- [ ] Acceptance test: real power cycle → `hs` → `claude` works with no prompts

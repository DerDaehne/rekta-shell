# rekta-shell — guide for agents

**What this is:** a desktop shell for KDE Plasma 6 on Wayland, built with
Quickshell on KWin, that follows Rekta Design strictly. It runs as a session of
its own next to the regular Plasma session and is distributed as a Nix flake.

**Status:** early development.

**Also read `CLAUDE.local.md` if it exists** — it holds the maintainer's private
working notes. It is gitignored.

## Top design goal: strict Rekta fidelity (binding)

- Every visible surface and every motion traces back to a place in Rekta Design
  (its docs and tokens at the pinned commit). Colours, sizes, durations, curves
  and angles come from the generated token module, never as constants in code.
  The one exception is what Rekta itself keeps as literals: its fixed geometry
  (hairlines, the focus ring and the like) and the few numbers of its motion that
  its stylesheet, script or core library write out. These live only in
  `shell/Rekta/Geometry.qml`, each value naming the rule it comes from in Rekta.
- Where Rekta says nothing or contradicts itself, do not invent: report it to
  Rekta Design and wait. Phrase such reports for every platform — Rekta Design
  stays independent of languages, frameworks and tools; this shell is only one
  implementation of it.
- Deliberate deviations from Rekta only with an ADR.

## Second top goal: fast, fluid, small footprint (binding)

- rekta runs as fast and as fluidly as possible, with the smallest possible
  footprint, and loads the system as little as possible.
- Input is never held up: what the user types or presses shows in the next
  frame; motion, searches and model updates follow it, never block it.
- Work on the GUI thread per event stays small; no idle polling or redraws
  while nothing changes. A change must not raise idle CPU or memory: measure
  before and after.

## Never touch the running system (binding)

The maintainer's machine must stay usable at all times. The maintainer imports
the flake into a system configuration; agents never do.

- No `nixos-rebuild`, `home-manager switch` or `nix profile install`; no writes
  to the real `~/.config`, `~/.local` or `/etc`; no `systemctl` on session units;
  no changes to the running Plasma session.
- Build and check with `nix build` and `nix flake check`. Run the shell only in a
  nested KWin session with an isolated `HOME`, or in a VM built from the flake.
- Stop every process you started (nested KWin, quickshell, VMs) before finishing.
- Agents never open a window on the maintainer's desktop: the nested session
  and the VM run headless by default. `--window` only when the maintainer asks
  to watch.
- NixOS and home-manager modules are opt-in: every option defaults to off, so
  importing the flake changes nothing until a configuration enables it.

## Public repository — privacy (binding)

This repository is public. **Never** put into files, commits or commit messages:
names of people, email addresses, passwords, API keys/tokens, local paths,
hostnames, IP addresses, hardware or setup details (monitors, GPUs, devices), or
internal board content (ticket comments, note slugs, board columns). Ticket
numbers appear only as `(#<id>)`, in commit subjects and release notes. Device and user values are
module options, never defaults in code. Personal and internal information
belongs in `CLAUDE.local.md`.

- Before every commit run `scripts/scan-secrets.sh` (gitleaks; built-in checks
  for board references, German comments, local home paths and non-noreply
  identities; privacy scan against the local `.privacy-patterns`) and check the
  diff. CI runs the same checks without the private patterns.
- **Never read, copy or symlink `.privacy-patterns`** — not even to get the scan
  to run fully in a worktree: it finds the main checkout's copy on its own, and a
  hit is always reported as file/line/commit plus a pattern number, never the
  pattern text itself.
- Push to the public remote only `main`, only after "Review ok" and a clean scan, and the release tag
  `v<version>`, which only the coordinator of a release sets.

## Code style (binding)

People should understand intent and behaviour by reading the code.

- **Readable code over comments.** Express intent through clear names, small
  well-named functions or components, explicit types and straightforward control
  flow.
- **Shallow nesting:** at most 2 levels of nested blocks inside a function, 3
  only as a justified exception. Flatten with early returns and extracted
  functions.
- **Short functions:** a function fits on one normal screen (about 40 lines).
- **Comment only what the code cannot say:** a non-obvious _why_, a workaround
  (name the underlying cause), an invariant, or a deliberate simplification
  (`ponytail:` marker with its limit and upgrade path). One short line where
  possible.
- **No comments that** restate the code, narrate changes or reference tickets,
  ADRs, notes or other board content — history belongs in commit messages,
  knowledge in the planning kept outside the repository.
- **Tests document behaviour:** test names are sentences describing the
  behaviour.
- **English everywhere in the repository:** identifiers, comments, test names,
  commit messages and docs.
- **Lean means no unneeded features or abstractions — not dense code.**
- Reviewers treat violations as findings.

## Way of working (binding)

- Planning and knowledge live outside the repository; details in `CLAUDE.local.md`.
- The author of a change never reviews it. Findings go back to the author.
- A change is merged only after "Review ok". Only the maintainer accepts it.
- Git hygiene: no `git reset --hard`, `git clean` or `git checkout -- .`; do
  mutation probes with `git stash` or a throwaway clone.
- A decision changes? Record a new ADR that supersedes the old one; never
  rewrite the old ADR.

## Commands

```sh
nix flake check   # package, qmllint (warnings fail), token drift, QML tests, modules, nixfmt --check
nix develop       # qs, qmllint, qmlformat, node, gitleaks, jq, nixfmt, rekta-qmllint
nix build         # result/bin/rekta-shell, a wrapper around quickshell --path
nix fmt           # formats the Nix files
nix run .#nested -- [--window] [--outputs N] [--size WxH] [--background solid|rekta|sky] [--touch-edges] [--state FILE [--wait-ready] [--timeout S]] [--a11y] [--kwinrc FILE] [--tiling]   # own KWin, hot reload
nix run .#nested-shot -- <file.png>                         # screenshot of the whole nested desktop (all outputs); one at a time, ended after 20 s or 2 GiB
nix run .#vm -- [--window] [QEMU args]                      # throwaway NixOS VM with Plasma 6, started from the checkout root
nix run .#fedora-vm -- [--window] [--disk <file>] [--rpms <dir>] [QEMU args]   # Fedora 45 test VM for the RPM, from the checkout root
```

## Facts every change needs

- Rekta Design is a flake input pinned to one commit (source only).
- `shell/Rekta/` is the QML library (module `Rekta`). `Tokens.qml` is generated from the
  pinned Rekta Design and checked in, like `IconData.js` (the icons, drawn by `Icon.qml`):
  regenerate both with `nix run .#tokens`, never edit them; the `tokens-drift` check
  fails when one differs. The same holds for `plymouth/rekta*` and `sounds/rekta`.
- QML tests live in `tests/` (`nix build .#checks.x86_64-linux.qml-tests -L`).
- The shell sets Figtree with Rekta's `ss02` on every text. Qt's `font.features` replaces the whole set, so no text writes its
  own list: it takes `Typeface.features` (or `Typeface.tabular` for figures that stand in columns), and a text that sets
  `font.family` sets its features beside it; the `typeface-sets-ss02` check fails a file that does not.
- `rekta-qmllint -I shell <files>` in the dev shell lints exactly like the flake check
  (Qt, Quickshell, the shell's modules and plasma-workspace on the import path, warnings fail).

## Read before working on a topic

| Working on | Read |
| --- | --- |
| QML and QML tests: contact sheets, generator tests, garbage-collection pragma | `docs/agents/qml.md` |
| Stack, CMake build, flake, overlay, NixOS and home-manager modules, version string | `docs/agents/build.md` |
| C++ modules in `plugins/`: D-Bus, apps, picture, frame pacing | `docs/agents/modules.md` |
| Clipboard history, system stats, sounds | `docs/agents/services.md` |
| Session files, systemd drop-ins, KWin parts and effects in `kwin/` (their build: `docs/agents/build.md`), splash, tiling, lock screen | `docs/agents/session.md` |
| Running or testing in the nested session | `docs/agents/nested-session.md` |
| NixOS test VM, Fedora test VM | `docs/agents/vms.md` |
| Plymouth themes, boot splash | `docs/agents/plymouth.md` |
| RPM, CI, COPR, versions, tags, releases, `rekta-update` | `docs/agents/release.md` |

## Git

- One branch per ticket: `ticket/<id>-<short-slug>`, branched from the current
  `main`. Small commits in English, format
  `feat|fix|chore|docs|ci: <what> (#<ticket-id>)`, one ticket per commit.
- After "Review ok" the reviewer merges the ticket branch into `main` with
  `git merge --ff-only` (rebasing onto `main` first if needed) and deletes the
  branch.
- The commit identity comes from the repository configuration (noreply address)
  — never change it.

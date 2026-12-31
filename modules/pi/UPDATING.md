# Updating pi and its packages

pi itself and ketch come from nixpkgs. Everything else pi loads is packaged in
`pkgs/` and loaded from the store, so neither `pi update --extensions` nor `nh os switch .
--update` moves it: each one is bumped by hand, as below. Don't `pi install` or
`pi update` these either. `piSettings` replaces `packages` in `settings.json` on
every switch, so anything pi installs itself drops out of the list, though its files
stay behind in `~/.pi/agent/npm` or `~/.pi/agent/git`.

## What's where

| Package | Source | Pinned by | Other hashes | Carries |
|---|---|---|---|---|
| pi (`pi-coding-agent`) | nixpkgs | `flake.lock` | | |
| `pi-claude-bridge` | GitHub commit (no tags upstream) | `rev`, `hash` | `npmDepsHash` | one patch; `postPatch` drops dev and peer dependencies |
| `pi-quotas` | GitHub tag | `version`, `hash` | | one patch, which reads headers the bridge sends |
| `pine-of-glass` | GitHub tag | `version`, `hash` | | |
| `pi-autoresearch` | GitHub tag | `version`, `hash` | | |
| `rpiv-ask-user-question` | npm tarball | `version`, `hash` | `rpiv-config` tarball | |
| `pi-remote-control` | GitHub tag | `version`, `hash` | `cargoHash`, `npmDeps` hash, `ws` tarball | one patch |
| `agegr-pi-web` | npm tarball, plus the repo's lockfile | `version`, `hash` | lockfile hash, `npmDepsHash` | its own launcher, `pi-web.sh` |
| `ketch` | nixpkgs, wrapped in `pkgs/ketch` | `flake.lock` | | its skill, and a wrapper |
| `pier` | GitHub tag (`DArtagan/pier`, release-please) | `version`, `hash` | `npmDepsHash` | |
| `pi-roam` | npm, by the lockfile in `pkgs/pi-roam` | `package.json`, `package-lock.json` | `npmDepsHash` | |

pi and ketch move with the regular update flow in `CLAUDE.md`. After pi does, check the
extensions as in step 7 below: the bridge, pi-remote-control and agegr pi-web all
lean on pi internals.

## Bumping a package

### 1. Find the new version

```bash
gh release list -R tmustier/pine-of-glass -L 3          # GitHub releases
git ls-remote --tags --refs https://github.com/mipsel64/pi-remote-control | tail -3
npm view @juicesharp/rpiv-ask-user-question version     # npm releases
```

- **pi-claude-bridge** has no tags. Use the "Release x.y.z" commit, and check that
  its version matches `npm view pi-claude-bridge version`:
  ```bash
  gh api 'repos/elidickinson/pi-claude-bridge/commits?per_page=100' \
    --jq '.[] | select(.commit.message | test("^Release ")) | "\(.sha) \(.commit.message | split("\n")[0])"'
  ```
- **pi-quotas**' `rate-limit-headers.patch` is ours. It reads the
  `anthropic-ratelimit-unified-*` headers the bridge sends (`src/rate-limit.ts`
  there), so check a bridge bump against it if that file changes. If upstream adds its own way to
  read claude-bridge usage, switch to that and drop the patch. Otherwise rebase it
  (step 4), then run `npm install`, `npm run typecheck` and `npx vitest run` in the
  clone. Its tests are in `src/lib/rate-limit-headers.test.ts`.
- **pier** isn't a pi extension, so step 2's pi checks don't apply. Its releases are
  tags made by release-please (`gh release list -R DArtagan/pier -L 3`); read its
  `CHANGELOG.md`. It pins its own pi packages, so a pi bump there has passed pier's
  gate, not this repo's. `npmDepsHash` can come straight from the tag's lockfile:
  `prefetch-npm-deps package-lock.json` (from `nixpkgs#prefetch-npm-deps`).
- **pi-roam** moves with pier, never alone: `pier roam` is built for one version of it, and
  a server of another may refuse it (not tried). The version is the one in the pier tag's `package.json`
  (`@earendil-works/pi-roam`). Set it in `pkgs/pi-roam/package.json`, run `npm install
  --package-lock-only --ignore-scripts` there, then `prefetch-npm-deps package-lock.json`.
  It's an alpha: read pi's changelogs, and copy `~/.local/share/pi` first.
- **ketch** isn't bumped by hand. To get ahead of nixpkgs, build it from source
  again (git history has the `buildGoModule` for 0.19.0), with a `TODO` to return.

### 2. Read what changed

Read the changelog or the commits since our version, looking for:

- **A higher minimum pi version.** Look at `peerDependencies` (pine-of-glass
  declares `>=0.86.0`) and the changelog, and compare with pi's version:
  `nix eval --raw .#nixosConfigurations.thenixbeast.pkgs.pi-coding-agent.version`.
- **New runtime dependencies.** pi supplies `@earendil-works/pi-ai`,
  `pi-agent-core`, `pi-coding-agent`, `pi-tui` and `typebox`. Anything else an
  extension imports has to be in its store path (pi also aliases
  `@sinclair/typebox`). For the plain-copy packages (pine-of-glass, pi-quotas,
  pi-autoresearch, rpiv-ask-user-question), list the bare imports in a
  checkout of the new version:
  ```bash
  grep -rhoE "from ['\"][^.'\"][^'\"]*['\"]|import\(['\"][^.'\"][^'\"]*['\"]\)" --include=*.ts . | sort | uniq -c
  ```
  `node:` builtins are fine. For anything else, follow rpiv-ask-user-question, which
  unpacks `rpiv-config` into `$out/node_modules`. Its `version` covers both tarballs
  because the two are released together. If `npm view
  @juicesharp/rpiv-ask-user-question@<new> dependencies` stops matching, give
  `rpiv-config` its own version. Never put pi's own packages in `node_modules`: a
  second copy duplicates its classes and registries, and pi warns about it.
- **Files the install phase copies.** The plain-copy packages copy named paths.
  Check them against the new `package.json` `pi` manifest and `files` list.
- **Config or keybinding changes** that the README describes.
- **Whether our local patches were merged upstream**, in which case drop them.

### 3. Update the version and hashes

Set the new `version` (or `rev`). Then, for each hash that changes, set it to `""`,
build (step 6), and copy the `got:` value from the error. Do one hash at a time,
starting with `src`: later hashes (`npmDepsHash`, `cargoHash`, `vendorHash`, the
`npmDeps` hash) depend on it.

npm tarballs don't need the build round trip. Their `hash` is the registry's own
integrity value:

```bash
npm view @juicesharp/rpiv-config@2.13.0 dist.integrity
```

For pi-remote-control, the `ws` version comes from upstream's root
`package-lock.json` at the new tag. For agegr pi-web, the lockfile is fetched from
the repo at the same tag; its root dependencies should match the npm release's
`package.json`.

### 4. Bring the patches forward

If a patch no longer applies, rebase it in a clone of the new version and regenerate it:

```bash
git clone https://github.com/<owner>/<repo> && cd <repo> && git checkout <new rev>
git apply --3way /path/to/dotfiles/pkgs/<name>/<patch>   # fix any conflicts
git diff --no-ext-diff > /path/to/dotfiles/pkgs/<name>/<patch>
```

`--no-ext-diff` matters: `git diff` here uses difftastic. Keep each patch's comment
in `package.nix` current, and note when one has been sent upstream.

`fetchNpmDeps` fetches every entry in a lockfile, including ones npm won't install
(`--omit=dev` only applies at install), and fails on any entry without `integrity`.
Some upstream lockfiles have such entries, which come in two kinds:

- **Dev-only** (`"dev": true`), as in the bridge: delete them in `postPatch`, which
  `fetchNpmDeps` also runs. That needs no upkeep across versions. Delete
  `peerDependencies` too, if the package declares pi as one: npm would otherwise
  try to fetch pi to satisfy them, and pi supplies its own packages at load time.
- **Needed at runtime**, as agegr pi-web's were up to 0.10.0 (it runs its own pi):
  fill them in with a `lockfile-integrity.patch` in `patches`.

Check which kind with:

```bash
jq -r '.packages | to_entries[] | select(.value.resolved and (.value.integrity | not))
  | "\(.key) \(.value.version) dev=\(.value.dev // false)"' package-lock.json
```

The missing entries change with the lockfile, so regenerate `lockfile-integrity.patch`
rather than rebasing it. In a clone at the new version (for agegr, the repo at the
release tag), this fills each one from the registry, right after its `resolved` line:

```bash
filter='.'
while read -r key ver; do
  integ=$(npm view "${key##*node_modules/}@$ver" dist.integrity)
  filter+=" | .packages[\"$key\"] |= (to_entries | map(if .key == \"resolved\" then ., {key: \"integrity\", value: \"$integ\"} else . end) | from_entries)"
done < <(jq -r '.packages | to_entries[] | select(.value.resolved and (.value.integrity | not)) | "\(.key) \(.value.version)"' package-lock.json)
jq "$filter" package-lock.json > lock.tmp && mv lock.tmp package-lock.json
git diff --no-ext-diff --stat   # only insertions, one per entry
git diff --no-ext-diff package-lock.json > /path/to/dotfiles/pkgs/<name>/lockfile-integrity.patch
```

If no entries lack integrity, delete the patch instead.

### 5. Keep the docs in step

Update anything in `modules/pi/README.md` (or the comments in `package.nix`) that the
new version makes wrong: keys, commands, config files, pinned PRs, caveats.
`remote.nix` finds the prc extension in `packages` by the name
`pi-remote-control-extension`, so a `pname` change needs that match updated too.

### 6. Build

New files must be `git add`ed first, or the flake can't see them:

```bash
nix build --no-link --print-out-paths --impure --expr 'let f = builtins.getFlake (toString ./.); in f.nixosConfigurations.thenixbeast.pkgs.callPackage ./pkgs/<name>/package.nix { }'
```

### 7. Test

Load the new store path in a throwaway session, as in the README's "Testing an
extension without switching". Run it in tmux, read the screen with `tmux
capture-pane -p`, and check that it appears under `[Extensions]` with no load
errors. Then try what it does:

| Package | Smoke test |
|---|---|
| pi-claude-bridge | Load `<new store path>/lib/node_modules/pi-claude-bridge/src/index.ts` in place of the current bridge; a prompt gets an answer from `claude-bridge/claude-haiku-4-5`. |
| pi-quotas | The 5h/7d windows appear in the footer; `/quotas` answers. |
| pine-of-glass | The contextimate panel at startup; after one prompt, the cachemire/traceline turn line; `/cache` and `/pace` answer (`/pace` needs `pi-meantime.json` with `"enabled": true`, which works project-level in `<cwd>/.pi/`). |
| pi-autoresearch | In a scratch git repo with a script that prints `METRIC runtime_ms=N`, `/autoresearch <goal>` logs a baseline and kept experiments in the widget; `/autoresearch off` stops it. Its tools only appear in autoresearch mode. |
| rpiv-ask-user-question | Ask the model to use `ask_user_question`; the dialog opens and the chosen answer reaches the model. |
| pi-remote-control | After a switch: `systemctl --user restart pi-remote-control`, `/rc` in a TUI session, and the session shows at `http://<host>.forge.local:8787`. |
| agegr-pi-web | Before switching, run the new build alongside the service (below). Two new sessions in a row must both answer on a claude-bridge model: the bridge's registration patch is for the second. Its output must not warn that it "could not rotate pi-web's preview-mode secrets" (see `pi-web.sh`). |
| ketch | `ketch search --json --limit 3 "<query>"` returns results. |
| pier | Before switching, run the new build's `bin/pier daemon` with `PIER_SOCKET` and `PIER_STATE_DIR` in `/tmp` (under `systemd-run --user`, with the unit's `Environment=`, to check the unit too), then `PIER_SOCKET=… <new>/bin/pier` in a scratch folder: a prompt that runs bash gets an answer. After a switch: `systemctl --user restart pier` when idle, then `pier list --all`. |
| pi-roam | Before switching, run the new unit's `ExecStart` script with `HOME` a short scratch folder (`/tmp/x`) that holds the generated `.config`, on a host where nothing listens on 8799; then the new `pier roam` with the same `HOME`: a prompt that runs `env` shows only the listed variables, and `gh api user` answers. After a switch: `systemctl --user restart pi-roam` when idle, then `pier roam list --all`. |

Kill the tmux session afterwards. Say in the commit or PR what wasn't tested.

To test pi-web (or a new bridge inside it) without touching the running service or
your settings, give it a scratch agent dir and a spare port, in tmux:

```bash
mkdir /tmp/pi-agent-test
jq --arg b "<bridge store path>/lib/node_modules/pi-claude-bridge" '.packages = [$b]' \
  ~/.pi/agent/settings.json > /tmp/pi-agent-test/settings.json
cp ~/.pi/agent/claude-bridge.json /tmp/pi-agent-test/
PI_CODING_AGENT_DIR=/tmp/pi-agent-test PI_WEB_SKIP_VERSION_CHECK=1 \
  <pi-web store path>/bin/pi-web --hostname 127.0.0.1 --port 30199 --no-open
```

Its API only serves folders that hold sessions or have been validated, as the UI
does when a folder is picked; anything else gets `{"error":"Access denied"}`.
Avoid `POST /api/default-cwd`, which creates `~/pi-cwd/<date>`.

```bash
web() { curl -s -H 'Origin: http://127.0.0.1:30199' -H 'Content-Type: application/json' "$@"; }
web -X POST -d '{"cwd":"/tmp/x"}' http://127.0.0.1:30199/api/cwd/validate
web -X POST -d '{"cwd":"/tmp/x","type":"prompt","message":"Reply with exactly: ok","provider":"claude-bridge","modelId":"claude-haiku-4-5"}' \
  http://127.0.0.1:30199/api/agent/new
```

The reply lands in the newest `/tmp/pi-agent-test/sessions/*/*.jsonl`. Delete
`/tmp/pi-agent-test` afterwards.

### 8. Build the hosts and commit

```bash
nix build --no-link .#nixosConfigurations.thenixbeast.config.system.build.toplevel
nix build --no-link .#nixosConfigurations.steamdeck.config.system.build.toplevel
nix eval --raw .#homeConfigurations.will.activationPackage.drvPath   # the Mac
```

Commit with a message like `pi: bump pine-of-glass to 0.16.0`, then check `git show
--stat HEAD` (see "Git Gotchas" in `CLAUDE.md`). Switching (`nh os switch .`) is up
to the user.

## Adding a package

Follow the closest existing package:

- **Plain TypeScript, no runtime dependencies** (pi-quotas, pine-of-glass):
  `stdenvNoCC.mkDerivation` that copies `package.json` and the files its `pi`
  manifest names. Prefer a GitHub tag.
- **A few runtime dependencies** (rpiv-ask-user-question): the same, plus each
  dependency's npm tarball unpacked into `$out/node_modules`. Use the npm tarball for
  the package itself too when the source lives in a monorepo.
- **Many dependencies, or a lockfile** (pi-claude-bridge): `buildNpmPackage` with
  `npmInstallFlags = [ "--omit=dev" ]` and `dontNpmBuild = true`. Keep pi's packages
  out (they're usually dev or peer dependencies).

Then add `"${<name>}"` to `packages` in `default.nix` (`callPackage` it in the
`let`), add a README bullet, and add it to the pi line in `CLAUDE.md`'s module list.
Name any pinned PR or carried patch in a comment, as `CLAUDE.md` asks.

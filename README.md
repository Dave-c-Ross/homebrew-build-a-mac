# build-a-mac

Rebuild your Mac after a reimage from one YAML file. `build-a-mac` generates an
[oh-my-zsh](https://ohmyz.sh) custom file (aliases, env, functions), installs your
scripts into a directory on your `PATH`, and installs Homebrew formulae/casks.

## Install on a fresh Mac

`brew install build-a-mac` only works by name from a tap, so publish this
directory as a GitHub repo named `homebrew-build-a-mac`, then:

```sh
# 1. install oh-my-zsh first (https://ohmyz.sh) - build-a-mac needs ~/.oh-my-zsh/custom
brew tap OWNER/build-a-mac
brew install build-a-mac        # installs the tool (+ yq)

build-a-mac init                # first time only: creates ~/.config/build-a-mac/config.yaml
build-a-mac apply               # writes the oh-my-zsh file, scripts, installs brew packages
exec zsh
```

Homebrew sandboxes `brew install` and does not let formulae write to your home
directory, so `brew install` installs the tool and `build-a-mac apply` puts your
files in place. It is one extra command.

### Keeping your real config across reimages

Keep your config in your own (private) git repo, e.g. `~/dotfiles/build-a-mac/config.yaml`
with `scripts/*.sh` next to it, and point to it:

```sh
export BUILD_A_MAC_CONFIG=~/dotfiles/build-a-mac/config.yaml
build-a-mac apply
```

Put that `export` in your `~/.zshrc` (or symlink the repo to `~/.config/build-a-mac`).

## Config

See [`share/build-a-mac/config.example.yaml`](share/build-a-mac/config.example.yaml).

| Key | Becomes |
|---|---|
| `aliases: {name: command}` | `alias name='command'` in `$ZSH_CUSTOM/build-a-mac.zsh` |
| `env: {NAME: value}` | `export NAME='value'` |
| `functions: {name: body}` | zsh function (use for anything that must `cd` or change your shell) |
| `scripts: {name: {inline: ...}}` | executable `~/.local/share/build-a-mac/bin/name` |
| `scripts: {name: {file: path}}` | copy of that file (relative to the config dir, absolute, or `~/`) |
| `scripts.<name>.shell` | `zsh` (default), `bash` or `sh`, for `inline` only |
| `setup: {name: {inline\|file}}` | scripts **run** at the end of `apply` (`apply --no-setup` skips), see below |
| `brew: {formulae: [...], casks: [...]}` | installed if missing (`apply --no-brew` skips) |
| `occ: {prompt: true\|false}` | show the active cluster in the prompt (default `true`) |
| `clusters: {name: {server, namespace, prod}}` | metadata for `occ` (see below) |

Behavior:

- `apply` validates everything (names, YAML types, shell syntax) **before** writing
  anything; on error nothing is changed.
- `$ZSH_CUSTOM/build-a-mac.zsh` and `~/.local/share/build-a-mac/bin/` are fully
  managed: they are regenerated on every `apply`, so don't edit them by hand.
  Removing an entry from the YAML removes it on the next `apply`.
- Unknown keys are rejected to catch typos.
- `apply` refuses to run if `~/.oh-my-zsh/custom` doesn't exist (creating it would
  break the oh-my-zsh installer).
- Config values are written single-quoted, so `$HOME` inside an alias is expanded
  when you run the alias, not when it's generated.

Commands: `init`, `apply [--no-brew] [--no-setup]`, `doctor`, `version`, `help`.
Overrides: `BUILD_A_MAC_CONFIG`, `BUILD_A_MAC_DATA`, `ZSH_CUSTOM`.

## Setup scripts (`setup:`)

`scripts:` installs commands you call later; `setup:` entries are executed by
`build-a-mac apply` itself, which suits one-off machine setup (macOS defaults,
cloning repos, installing things that aren't in brew).

```yaml
setup:
  macos-defaults:
    inline: |
      defaults write com.apple.finder AppleShowAllFiles -bool true
      killall Finder
  install-tools:
    file: setup/install-tools.sh     # relative to the config dir; needs a #! line
```

```sh
build-a-mac apply               # first run: files, brew packages, then setup scripts
build-a-mac apply --no-setup    # later runs: skip them (--no-brew works alongside)
```

- **Order:** top to bottom as written in the YAML, after the files and brew packages
  are in place. A script that fails stops `apply` with its exit code (everything
  before it, including the generated files, is already applied).
- **Validated first:** names, file existence, the `#!` line and inline syntax are
  checked before anything is written or run.
- **Environment:** they run from the config directory, with your `scripts:` on `PATH`
  and `$BUILD_A_MAC_CONFIG_DIR` set. They keep your terminal's input, so `sudo` and
  `read` prompts work.
- **No state is kept:** `apply` runs them every time unless you pass `--no-setup`, so
  write them to be safe to run twice. Config is trusted code that runs as you: only
  use a config you wrote or reviewed.
- `shell:` (`zsh` default, `bash`, `sh`) applies to `inline` only.

## `occ`: pick an OpenShift cluster

`build-a-mac apply` also defines an `occ` shell function that switches `KUBECONFIG`
between the files `~/.kube/kubeconfig_<name>.yaml`. It is a function, not a script,
because a child process can't change your shell's environment. It affects the current
terminal only, so two terminals can point at two clusters.

```sh
occ            # interactive menu: ↑/↓ or j/k, Enter, 1-9 to jump, q/Esc to quit
               # (numbered list when there is no terminal, e.g. in scripts)
occ prod-eu    # direct; a unique prefix is enough (occ prod-e)
occ -          # back to the previous cluster
occ -l         # list, ● marks the active one
occ -c         # show active KUBECONFIG
occ -u         # unset KUBECONFIG
occ -h         # help
```

Tab completion works. It warns if a kubeconfig isn't `chmod 600` and shows
`oc`/`kubectl config current-context` after switching. Change the directory with
`OCC_KUBE_DIR`. Run `build-a-mac apply` after installing or upgrading to (re)generate it.

### Cluster settings (`clusters:`)

```yaml
clusters:
  dev:
    server: https://api.dev.example.com:6443   # https only
    namespace: my-project                      # selected after `occ login dev`
  prod-eu:
    server: https://api.prod-eu.example.com:6443
    prod: true                                 # red prompt + warning when selected
```

The name is the `<name>` in `kubeconfig_<name>.yaml`. All keys are optional.

- **Rebuild kubeconfigs after a reimage:** `occ login` lists the configured clusters
  and whether a kubeconfig exists. `occ login dev` runs
  `oc login --server=<server> --web` against `~/.kube/kubeconfig_dev.yaml` (created
  `600`), selects the namespace, then switches to it. Extra arguments replace `--web`:
  `occ login dev --token=...` (beware shell history). No credentials are stored in the YAML.
- **`prod: true`:** the prompt indicator turns red/bold and `occ` prints a warning on switch.

### Prompt indicator

With `occ: {prompt: true}` (the default), the first prompt of each shell gets
`⎈ <cluster>` appended on the right (`RPROMPT`), cyan, or bold red for `prod` clusters.
Nothing is shown when `KUBECONFIG` is unset. If your theme manages its own prompt
(e.g. powerlevel10k) set `prompt: false` and add `$(occ_prompt_info)` to your own prompt
(needs `setopt prompt_subst`). The name is derived from the `KUBECONFIG` file name,
so it always matches the shell's real state.

## Publishing

1. Create the GitHub repo `OWNER/homebrew-build-a-mac` with this directory's contents
   at its root (`Formula/`, `bin/`, `share/`).
2. Replace `OWNER` in [`Formula/build-a-mac.rb`](Formula/build-a-mac.rb), confirm the
   `license`, tag a release (`git tag v0.1.0 && git push --tags`).
3. Compute the checksum and put it in `sha256`:
   `curl -L https://github.com/OWNER/homebrew-build-a-mac/archive/refs/tags/v0.1.0.tar.gz | shasum -a 256`
4. For a new release, bump `VERSION` in `bin/build-a-mac`, update `url` and `sha256`.

Until you publish, try it from the repo directly: `./bin/build-a-mac help`
(needs `brew install yq`).

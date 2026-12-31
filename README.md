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
| `brew: {formulae: [...], casks: [...]}` | installed if missing (`apply --no-brew` skips) |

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

Commands: `init`, `apply [--no-brew]`, `doctor`, `version`, `help`.
Overrides: `BUILD_A_MAC_CONFIG`, `BUILD_A_MAC_DATA`, `ZSH_CUSTOM`.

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

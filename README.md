# Dotfiles

This repository contains portable, security-conscious dotfiles intended for use in:

- Development containers
- CI environments
- Remote Linux hosts
- The shared base layer on a Mac (installed by a separate macOS setup repo)

These dotfiles intentionally avoid:

- OS-specific behavior (macOS, Homebrew, iTerm, etc.). The only platform
  checks are guards that keep Linux-only commands and shared-host defaults off
  other systems; everything host-specific goes in the `*.local` files below.
- Hidden command behavior
- Secrets or credentials of any kind

If you are looking for convenience shortcuts or shell customization, this is not the place.

## Design Goals

- Consistency across development environments, CI, and remote hosts
- Predictability over convenience
- Safety when working with Docker, Kubernetes, and Terraform
- Minimal maintenance overhead

These dotfiles should "disappear" once installed.

## What Belongs Here

✅ Portable shell configuration  
✅ Read-only or shortening aliases  
✅ Context visibility helpers  
✅ Git defaults  
✅ Tool-agnostic environment variables

## What Does Not Belong Here

❌ Secrets, API keys, tokens, certificates  
❌ Context-switching shortcuts (prod/dev)  
❌ Destructive command aliases  
❌ Editor-specific configuration (.cursor, .claude, etc.)  
❌ Host-specific customization (macOS, Windows, WSL, Homebrew)

## Safe Alias Policy

This repository follows a strict safe alias policy.

### Allowed Aliases

Aliases may:

- Shorten commands (k → kubectl)
- Provide read-only views (kubectl get …)
- Reveal execution context

**Examples:**

```bash
alias k='kubectl'
alias kgp='kubectl get pods'
alias kctx='kubectl config current-context'
alias tfp='terraform plan'
alias dps='docker ps'
```

### Forbidden Aliases

Aliases must never:

- Run destructive commands
- Switch contexts or namespaces
- Hide flags or defaults
- Assume production access

**Forbidden examples:**

```bash
alias kdel='kubectl delete'
alias tfapply='terraform apply -auto-approve'
alias useprod='kubectl config use-context prod'
```

> **Warning:** If an alias makes it easier to damage infrastructure, it does not belong here.

## Repository Structure

```text
dotfiles/
├─ install.sh
├─ bash/
│  ├─ bashrc
│  ├─ aliases.sh
│  ├─ functions.sh
│  └─ env.sh
├─ zsh/
│  ├─ zshrc
│  ├─ aliases.sh
│  ├─ functions.sh
│  └─ env.sh
├─ git/
│  ├─ gitconfig
│  └─ gitignore_global
├─ terraform/
│  └─ terraformrc
├─ editor/
│  └─ editorconfig
├─ docs/
│  └─ SETUP_SSH_SIGNING.md
├─ .gitignore
├─ CHANGELOG.md
├─ LICENSE
└─ README.md
```

The `aliases.sh` file includes a header restating the safe alias policy.

## Shell Support

- **Shells:** bash and zsh
- **Platform:** Linux (containers, CI, remote hosts) and macOS
- **Interactive behavior only** (no login shell hacks)

The install script automatically detects your current shell and installs the appropriate configuration. Both bash and zsh configurations provide the same functionality and follow the same safe alias policy.

These dotfiles are not intended to replace your local shell configuration.

## Install

```bash
git clone https://github.com/dagint/dotfiles.git ~/.dotfiles
GIT_USER_NAME="Your Name" GIT_USER_EMAIL="you@example.com" ~/.dotfiles/install.sh
```

Development container tools that support dotfiles can point at the repository
directly:

```json
"dotfiles": {
  "repository": "https://github.com/dagint/dotfiles"
}
```

`install.sh`:

- Uses `$DOTFILES`, else `~/.dotfiles`, else the directory it lives in.
- Picks zsh or bash from `$SHELL` and symlinks `~/.zshrc` + `~/.zlogout`
  (or `~/.bashrc` + `~/.bash_logout`), `~/.gitignore_global`, `~/.terraformrc`
  and `~/.editorconfig` into the checkout.
- Writes `~/.gitconfig` as a **real file** (see below), never a symlink.
- Does **not** manage `~/.docker/config.json`.
- Is safe to re-run. An existing regular file is moved to `<file>.pre-dotfiles`
  once before it is replaced; on later runs the file is already a link (or the
  managed `~/.gitconfig`) and is left alone.
- Optionally sets `user.name` / `user.email` from `GIT_USER_NAME` /
  `GIT_USER_EMAIL`, written to `~/.gitconfig` (outside the repo).

It works with macOS `/bin/bash` 3.2 as well as bash on Linux.

## Machine-local configuration

Nothing that tools write, and nothing personal, lives in this public
checkout:

| File | Tracked? | Purpose |
| --- | --- | --- |
| `~/.gitconfig` | no (generated) | Includes `git/gitconfig`, then `~/.gitconfig.local`. `git config --global ...` (gh, credential helpers, identity) writes here. |
| `~/.gitconfig.local` | no | Hand-maintained identity, signing (OpenPGP or SSH), credential helpers, work-specific settings. |
| `~/.zshrc.local` / `~/.bashrc.local` | no | Sourced at the very end of the shell rc, so a host layer can override `PS1`, aliases, `PATH`, `TZ`, `umask`, locale, etc. |
| `~/.docker/config.json` | no | Owned by Docker / OrbStack. |

The generated `~/.gitconfig` looks like this; anything below the includes
overrides the shared defaults:

```ini
# managed-by: dagint/dotfiles install.sh
[include]
	path = /Users/you/.dotfiles/git/gitconfig
	path = ~/.gitconfig.local
[user]
	name = Your Name
	email = you@example.com
```

If you already had a `~/.gitconfig`, it is backed up to
`~/.gitconfig.pre-dotfiles` and its contents are kept below the includes.

`git config --global --get` does not follow includes; use
`git config --global --includes --get <key>` (or plain `git config --get`)
to see values that come from `~/.gitconfig.local`.

### Commit signing

The shared config sets **no** signing options: it does not set
`gpg.format`, `user.signingKey` or `commit.gpgsign`. Configure signing per
machine in `~/.gitconfig.local`, for example OpenPGP:

```ini
[user]
	signingKey = <KEY_ID>
[commit]
	gpgsign = true
```

See [docs/SETUP_SSH_SIGNING.md](docs/SETUP_SSH_SIGNING.md) for SSH and
YubiKey options.

### Docker

Older versions symlinked `~/.docker/config.json` into this repo, which let
`docker login` and OrbStack write credentials and contexts into the public
checkout. That file is no longer tracked. Re-running `install.sh` replaces
such a symlink with a private copy. If you want the old detach-key setting,
add it to your own `~/.docker/config.json`:

```json
{
  "detachKeys": "ctrl-@"
}
```

### Shell defaults that differ by platform

- `umask 0002` and `TZ=UTC` (unless `TZ` is already set) are applied on
  **Linux only**. Set `DOTFILES_SHARED_DEV=1` to opt in elsewhere or
  `DOTFILES_SHARED_DEV=0` to opt out on Linux.
- `free` and `ports` (`netstat -tulanp`) are aliased on Linux only; on macOS
  `ports` is `lsof -nP -iTCP -sTCP:LISTEN`.
- `git ls-files` is `glsf` (not `gls`, which is GNU `ls` from coreutils on
  macOS).

### Upgrading from the symlinked install

Older installs symlinked `~/.gitconfig` into the repo and ran
`git config --global` against it, so the checkout is usually dirty and
`git pull --ff-only` refuses to update. Once:

```bash
git -C ~/.dotfiles diff        # note any identity/signing/credential lines
# Keep Docker's settings/auth as a private file outside the repo, then reset.
# Each step runs only if the previous one succeeded.
{ [ ! -L ~/.docker/config.json ] || {
    cp ~/.docker/config.json ~/.docker/config.json.tmp &&
    chmod 600 ~/.docker/config.json.tmp &&
    mv -f ~/.docker/config.json.tmp ~/.docker/config.json; }; } &&
git -C ~/.dotfiles checkout -- git/gitconfig docker/config.json &&
git -C ~/.dotfiles pull --ff-only &&
~/.dotfiles/install.sh         # then re-add the noted lines to ~/.gitconfig.local
```

`install.sh` warns when the checkout has local changes.

## Secrets & Security

This repository must never contain secrets.

All credentials must be provided via:

- Environment variables
- External secret managers
- Per-project configuration

If a file might contain sensitive information, it should:

- Live outside this repo
- Be ignored by `.gitignore`

## Philosophy

These dotfiles are intentionally conservative.

- **Friction is a safety feature**
- **Explicit is better than convenient**
- **Production deserves respect**

If you miss something twice, consider adding it.  
If it could break prod, don't.

### Before Adding Anything New

Ask:

> Would this make it easier to do something dangerous accidentally?

If the answer is **yes** — or **maybe** — it doesn't belong here.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

Use freely.  
Modify carefully.

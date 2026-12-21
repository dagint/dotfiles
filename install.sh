#!/usr/bin/env bash
# Install dagint/dotfiles into $HOME.
#
# Safe to re-run. Existing regular files are backed up once (to
# <file>.pre-dotfiles) before being replaced by a symlink. Nothing installed
# here lets a tool write back into this repository: ~/.gitconfig is a small,
# real file that *includes* the shared config, and ~/.docker/config.json is
# left to Docker/OrbStack.
#
# Works with macOS /bin/bash 3.2 and with bash on Linux.
set -euo pipefail

# Determine dotfiles location
if [ -n "${DOTFILES:-}" ]; then
    DOTFILES_DIR="$DOTFILES"
elif [ -d "$HOME/.dotfiles" ]; then
    DOTFILES_DIR="$HOME/.dotfiles"
else
    # Assume script is in dotfiles directory
    DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [ ! -d "$DOTFILES_DIR" ]; then
    echo "Error: Dotfiles directory not found at $DOTFILES_DIR" >&2
    exit 1
fi
# Absolute path: it is used as symlink targets and as a git include path.
DOTFILES_DIR="$(cd "$DOTFILES_DIR" && pwd)"

GITCONFIG_MARKER="# managed-by: dagint/dotfiles install.sh"

echo "Installing dotfiles from $DOTFILES_DIR..."

# Move an existing regular file (or directory) out of the way, once.
backup_once() {
    local dst="$1" bak="$1.pre-dotfiles"
    if [ -e "$bak" ] || [ -L "$bak" ]; then
        bak="$1.pre-dotfiles.$(date +%Y%m%d%H%M%S)"
    fi
    mv "$dst" "$bak"
    echo "  backed up $dst -> $bak"
}

# Symlink $1 to $2. Replaces an existing symlink; backs up a real file first.
link_file() {
    local src="$1" dst="$2"
    if [ ! -e "$src" ]; then
        echo "Warning: $src not found, skipping $dst" >&2
        return 0
    fi
    if [ -L "$dst" ]; then
        if [ "$(readlink "$dst")" = "$src" ]; then
            return 0
        fi
        rm -f "$dst"
    elif [ -e "$dst" ]; then
        backup_once "$dst"
    fi
    ln -s "$src" "$dst"
    echo "  linked $dst -> $src"
}

# Absolute target of symlink $1 (relative targets resolve against its dir).
link_target() {
    local t
    t="$(readlink "$1")"
    case "$t" in
        /*) printf '%s
' "$t" ;;
        *) printf '%s/%s
' "$(dirname "$1")" "$t" ;;
    esac
}

# True if symlink $1 points at <a dotfiles checkout>/$2.
is_dotfiles_link() {
    case "$(link_target "$1")" in
        "$DOTFILES_DIR/$2"|*/.dotfiles/"$2"|*/dotfiles/"$2") return 0 ;;
        *) return 1 ;;
    esac
}

# ~/.gitconfig: a real file (so `git config --global` writes stay in $HOME)
# that includes the shared config first and ~/.gitconfig.local second.
install_gitconfig() {
    local dst="$HOME/.gitconfig" base="$DOTFILES_DIR/git/gitconfig"
    local tmp old=""

    if [ -f "$dst" ] && [ ! -L "$dst" ] && grep -qF "$GITCONFIG_MARKER" "$dst"; then
        # Already managed. Point the shared include at this checkout (handles
        # a moved repo) without touching anything else in the file.
        if ! git config --file "$dst" --get-all include.path | grep -qxF "$base"; then
            # Only rewrite an include that looks like a dotfiles checkout.
            if git config --file "$dst" --get-all include.path | grep -q '/\.\{0,1\}dotfiles/git/gitconfig$'; then
                git config --file "$dst" --replace-all include.path "$base" '/\.?dotfiles/git/gitconfig$'
                echo "  updated shared include in $dst"
            else
                echo "Warning: $dst has the dotfiles marker but no include of $base;" >&2
                echo "  add it with: git config --file ~/.gitconfig --add include.path \"$base\"" >&2
            fi
        fi
        return 0
    fi

    if [ -L "$dst" ] && is_dotfiles_link "$dst" git/gitconfig; then
        # Old install: ~/.gitconfig was a symlink into the repo. Drop the link;
        # the shared settings come back via the include below.
        rm -f "$dst"
        echo "  replaced symlink $dst with a generated file"
    elif [ -e "$dst" ]; then
        # Pre-existing personal ~/.gitconfig (file, or a link to some other
        # file): keep its settings (identity, credential helpers, signing)
        # below the managed header, and keep a copy of it.
        old="$dst.pre-dotfiles"
        if [ -e "$old" ] || [ -L "$old" ]; then
            old="$dst.pre-dotfiles.$(date +%Y%m%d%H%M%S)"
        fi
        cp -p "$dst" "$old"   # follows a symlink: copies its content
        echo "  backed up $dst -> $old (its settings are kept in the new file)"
    elif [ -L "$dst" ]; then
        rm -f "$dst"          # dangling link to something else
    fi

    if [ ! -e "$dst" ] && [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/git/config" ]; then
        echo "  note: ${XDG_CONFIG_HOME:-$HOME/.config}/git/config is still read, but 'git config --global' now writes to ~/.gitconfig"
    fi
    tmp="$(mktemp "$HOME/.gitconfig.XXXXXX")"   # same filesystem, mode 600
    {
        echo "$GITCONFIG_MARKER"
        echo "# Machine-local file, never tracked. The shared public defaults are"
        echo "# included first; settings below the includes (including everything"
        echo "# written by 'git config --global') override them."
        echo "# Keep identity, signing and credential settings here or in"
        echo "# ~/.gitconfig.local, never in the dotfiles repository."
    } > "$tmp"
    git config --file "$tmp" --add include.path "$base"
    # Literal ~ on purpose: git expands it when reading the include.
    # shellcheck disable=SC2088
    git config --file "$tmp" --add include.path "~/.gitconfig.local"
    if [ -n "$old" ]; then
        { echo ""; echo "# --- settings carried over from the previous ~/.gitconfig ---"; cat "$old"; } >> "$tmp"
    fi
    chmod 600 "$tmp"
    rm -f "$dst"              # if a symlink, replace the link, not its target
    mv "$tmp" "$dst"
    echo "  wrote $dst"
}

# Old installs symlinked ~/.docker/config.json into the repo, so `docker login`
# and OrbStack wrote credentials/contexts into this public checkout. Docker now
# owns that file; replace such a link with a private copy of what it held.
release_docker_config() {
    local dst="$HOME/.docker/config.json" target tmp
    [ -L "$dst" ] && is_dotfiles_link "$dst" docker/config.json || return 0
    target="$(link_target "$dst")"
    if [ -f "$target" ]; then
        tmp="$(mktemp "$dst.XXXXXX")"   # created mode 600
        cat "$target" >| "$tmp"
        mv -f "$tmp" "$dst"
        echo "  replaced symlink $dst with a private copy (review any \"credsStore\": \"\")"
    else
        rm -f "$dst"
        echo "  removed dangling symlink $dst (Docker/OrbStack will recreate it)"
    fi
}

# Detect current shell
CURRENT_SHELL="${SHELL##*/}"
if [ -z "$CURRENT_SHELL" ]; then
    # Fallback: check if zsh is available, otherwise default to bash
    if command -v zsh >/dev/null 2>&1; then
        CURRENT_SHELL="zsh"
    else
        CURRENT_SHELL="bash"
    fi
fi

echo "Detected shell: $CURRENT_SHELL"

# Install shell-specific configuration
if [ "$CURRENT_SHELL" = "zsh" ]; then
    link_file "$DOTFILES_DIR/zsh/zshrc" "$HOME/.zshrc"
    link_file "$DOTFILES_DIR/zsh/zlogout" "$HOME/.zlogout"
    echo "Installed zsh configuration (local overrides: ~/.zshrc.local)"
else
    link_file "$DOTFILES_DIR/bash/bashrc" "$HOME/.bashrc"
    link_file "$DOTFILES_DIR/bash/bash_logout" "$HOME/.bash_logout"
    echo "Installed bash configuration (local overrides: ~/.bashrc.local)"
fi

# Read-only (from the tools' point of view) shell-agnostic dotfiles
link_file "$DOTFILES_DIR/git/gitignore_global" "$HOME/.gitignore_global"
link_file "$DOTFILES_DIR/terraform/terraformrc" "$HOME/.terraformrc"
link_file "$DOTFILES_DIR/editor/editorconfig" "$HOME/.editorconfig"
mkdir -p "$HOME/.terraform.d/plugin-cache"

install_gitconfig
release_docker_config

# Identity goes into the real ~/.gitconfig (never the repo). Written with
# --global so `git config --global user.email` can read it back.
if [ -n "${GIT_USER_NAME:-}" ]; then
    git config --global user.name "$GIT_USER_NAME"
    echo "Set git user.name from GIT_USER_NAME"
fi
if [ -n "${GIT_USER_EMAIL:-}" ]; then
    git config --global user.email "$GIT_USER_EMAIL"
    echo "Set git user.email from GIT_USER_EMAIL"
fi

# Leftovers from the old symlink install would be committed by `git commit -a`
# and block `git pull --ff-only`.
if [ -d "$DOTFILES_DIR/.git" ] && [ -n "$(git -C "$DOTFILES_DIR" status --porcelain 2>/dev/null)" ]; then
    echo "" >&2
    echo "Warning: $DOTFILES_DIR has local changes. Older installs let git and docker" >&2
    echo "write into it. Review with: git -C \"$DOTFILES_DIR\" status / diff" >&2
    echo "Move anything personal to ~/.gitconfig.local, then discard it from the repo." >&2
fi

echo "Dotfiles installed successfully."
echo ""
if [ -z "$(git config --global --includes user.email 2>/dev/null || true)" ]; then
    echo "Note: git user.name/user.email are not set. Either re-run with"
    echo "  GIT_USER_NAME='Your Name' GIT_USER_EMAIL='you@example.com' ./install.sh"
    echo "or set them in ~/.gitconfig.local (or with git config --global)."
fi
if [ "$CURRENT_SHELL" = "zsh" ]; then
    echo "Note: reload your shell or run: source ~/.zshrc"
else
    echo "Note: reload your shell or run: source ~/.bashrc"
fi

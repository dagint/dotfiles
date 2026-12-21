# Prevent accidental use of production
export TF_IN_AUTOMATION=1
export AWS_PAGER=""

# Safe defaults
export DOCKER_BUILDKIT=1
export COMPOSE_DOCKER_CLI_BUILD=1

# Prevent noisy logs
export BASH_SILENCE_DEPRECATION_WARNING=1

# Language and locale
export LANG=en_US.UTF-8
export LC_ALL=en_US.UTF-8

# Linux hosts and containers: group-writable files for shared development and
# UTC timestamps. Not applied on macOS (a personal machine whose primary group
# is 'staff', and whose local timezone should win). Set DOTFILES_SHARED_DEV=1
# to opt in elsewhere, or DOTFILES_SHARED_DEV=0 to opt out on Linux.
if [ "${DOTFILES_SHARED_DEV:-}" = 1 ] || { [ "${DOTFILES_SHARED_DEV:-}" != 0 ] && [ "$(uname -s)" = Linux ]; }; then
    umask 0002
    export TZ="${TZ:-UTC}"
fi

# Less with colors and better defaults
export LESS='-R -X -F'

# Make less more friendly for non-text input files
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

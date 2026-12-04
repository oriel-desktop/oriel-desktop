#!/usr/bin/env bash
# Installs the oriel desktop from a release on GitHub: the packages made
# for this system (Arch, Debian or Fedora), downloaded and handed to its
# own package manager, which brings in what they depend on.
#
#   curl -fsSL https://raw.githubusercontent.com/oriel-desktop/oriel-desktop/main/install.sh | bash
#   curl -fsSL …/install.sh | bash -s -- --no-airplay
#   ./install.sh [--tag TAG] [--no-airplay] [--yes] [--dry-run]
#
# The packages are for x86_64 alone: Arch as it is now, Debian 13
# (trixie) and the Fedora release they were built on. A system derived
# from one of those (Manjaro, Ubuntu…) is tried as that one, with a word
# that it may not fit.

# All of it is one function, called on the last line: piped into bash,
# the script is then read whole before anything runs, and nothing run
# can read the rest of it as its input.
main() {
set -euo pipefail

local repo=oriel-desktop/oriel-desktop
local tag='' airplay=1 yes=0 dry=0

while [ $# -gt 0 ]; do
    case $1 in
        --tag) tag=${2:?--tag needs a tag}; shift ;;
        --tag=*) tag=${1#--tag=} ;;
        --no-airplay) airplay=0 ;;
        -y | --yes) yes=1 ;;
        -n | --dry-run) dry=1 ;;
        -h | --help) usage; return 0 ;;
        *) die "what is $1? (--help says what it takes)" ;;
    esac
    shift
done

command -v curl > /dev/null || die "curl is needed to download the packages"
[ "$(uname -m)" = x86_64 ] || die "the packages are for x86_64, and this is $(uname -m)"

# Which kind of package this system takes, from what it says it is or
# is like.
[ -r /etc/os-release ] || die "/etc/os-release is missing: which system this is cannot be told"
local ID='' ID_LIKE='' VERSION_ID='' PRETTY_NAME=''
# shellcheck source=/dev/null
. /etc/os-release
local family='' id
for id in ${ID:-} ${ID_LIKE:-}; do
    case $id in
        arch | debian | fedora) family=$id; break ;;
    esac
done
[ -n "$family" ] || die "${PRETTY_NAME:-this system} is neither Arch, Debian nor Fedora, which are what there are packages for"
[ "$ID" = "$family" ] || say "note: ${PRETTY_NAME:-this system} is taken for $family, whose packages may not fit it"

local suffix
case $family in
    arch) suffix='-x86_64\.pkg\.tar\.zst' ;;
    debian)
        suffix='_amd64\.deb'
        [ "$ID" != debian ] || [ "$VERSION_ID" = 13 ] \
            || say "note: the packages are built for Debian 13, and this is ${VERSION_ID:-unknown}"
        ;;
    fedora) suffix='\.fc[0-9]+\.x86_64\.rpm' ;;
esac

# The release: its assets' addresses, from GitHub's API without anything
# to read JSON with, one "browser_download_url" to a line.
local api release
if [ -n "$tag" ]; then
    api=https://api.github.com/repos/$repo/releases/tags/$tag
else
    api=https://api.github.com/repos/$repo/releases/latest
fi
release=$(curl -fsSL -H 'Accept: application/vnd.github+json' "$api") \
    || die "no release ${tag:-at all} found in $repo"
tag=$(printf '%s\n' "$release" | sed -n 's/^ *"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)
local urls=()
mapfile -t urls < <(printf '%s\n' "$release" \
    | sed -n 's/^ *"browser_download_url": *"\([^"]*\)".*/\1/p' \
    | grep -E "/oriel(-desk|-airplay)?[-_][^/]*$suffix\$" \
    | { [ "$airplay" = 1 ] && cat || grep -v '/oriel-airplay[-_]'; } || true)
[ ${#urls[@]} -gt 0 ] || die "$tag has no packages for $family"

if [ "$family" = fedora ]; then
    local built
    built=$(printf '%s\n' "${urls[0]}" | sed -n 's/.*\.fc\([0-9]*\)\.x86_64\.rpm$/\1/p')
    [ "$ID" != fedora ] || [ "$VERSION_ID" = "$built" ] \
        || say "note: the packages are built for Fedora $built, and this is ${VERSION_ID:-unknown}"
fi

local url
say "oriel $tag for ${PRETTY_NAME:-$family}:"
for url in "${urls[@]}"; do say "  ${url##*/}"; done

# A build installed by hand under /usr/local comes before the packages'
# /usr on PATH and among systemd's units, and would be what runs.
if [ -e /usr/local/bin/oriel ]; then
    say "note: /usr/local/bin/oriel is there (put by scripts/install.sh?): while it is, the session started is that one, not the package's"
fi

[ "$dry" = 0 ] || return 0

# Root for the package manager, through sudo unless already.
local as_root=()
if [ "$(id -u)" != 0 ]; then
    command -v sudo > /dev/null || die "the packages are installed as root: run this as root, or install sudo"
    as_root=(sudo)
fi

# What the package manager asks is answered at the terminal; piped into
# bash, this script's input is the pipe, so the terminal is opened for
# it, and with no terminal at all only --yes lets it go on.
local answer=/dev/stdin
if [ ! -t 0 ]; then
    if [ "$yes" = 0 ] && ! { : < /dev/tty; } 2> /dev/null; then
        die "there is no terminal to answer the package manager at: give --yes"
    fi
    answer=/dev/tty
    [ "$yes" = 0 ] || answer=/dev/null
fi

# A directory any user can read, since apt reads what it installs as its
# own user (_apt) rather than as root.
local dir
dir=$(mktemp -d)
# The path is put in now: the trap runs after main has returned, when
# its locals are gone.
# shellcheck disable=SC2064
trap "rm -rf '$dir'" EXIT
chmod 755 "$dir"
local files=()
for url in "${urls[@]}"; do
    say "downloading ${url##*/}"
    curl -fL --progress-bar -o "$dir/${url##*/}" "$url"
    chmod 644 "$dir/${url##*/}"
    files+=("$dir/${url##*/}")
done

local confirm=()
case $family in
    arch)
        # What they depend on comes from the repositories as they are
        # now; on a system not brought up to date (pacman -Syu) first,
        # older versions may be gone from the mirrors.
        [ "$yes" = 0 ] || confirm=(--noconfirm)
        "${as_root[@]}" pacman -U --needed "${confirm[@]}" "${files[@]}" < "$answer"
        ;;
    debian)
        [ "$yes" = 0 ] || confirm=(-y)
        "${as_root[@]}" apt-get update < "$answer"
        "${as_root[@]}" apt-get install "${confirm[@]}" "${files[@]}" < "$answer"
        ;;
    fedora)
        [ "$yes" = 0 ] || confirm=(-y)
        "${as_root[@]}" dnf install "${confirm[@]}" "${files[@]}" < "$answer"
        ;;
esac

say "oriel $tag is installed: choose Oriel at the login screen to start it"
}

say() { printf '%s\n' "$*" >&2; }
die() { say "install.sh: $*"; exit 1; }

usage() {
    cat <<'EOF'
install.sh [--tag TAG] [--no-airplay] [--yes] [--dry-run]

Installs the oriel desktop's packages for this system (Arch, Debian 13
or Fedora, x86_64) from a release of github.com/oriel-desktop/oriel-desktop.

  --tag TAG     that release (v0.1.0, say) rather than the latest
  --no-airplay  leave out oriel-airplay, casting to AirPlay receivers
  -y, --yes     let the package manager go on without asking
  -n, --dry-run say what would be downloaded and installed, and stop
EOF
}

main "$@"

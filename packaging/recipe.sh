#!/usr/bin/env bash
# What every kind of package does alike: which repositories a group of
# packages is built from, what version that is, how it is built, and
# where each package's files go. The Arch PKGBUILDs, Debian's rules and
# Fedora's specs only call this and say what each package depends on,
# so that a file added to a package is added here once.
#
#   recipe.sh repos GROUP              the repositories GROUP is built from
#   recipe.sh packages GROUP           the packages it makes
#   recipe.sh version GROUP REPOS      its version, as 0.1.0.rN.gHASH
#   recipe.sh export GROUP REPOS DEST  what is committed in each, put in DEST
#   recipe.sh fetch GROUP SRC          the crates it needs, downloaded
#   recipe.sh build GROUP SRC          its programs, built (offline)
#   recipe.sh stage PACKAGE SRC DEST   a package's files, put under DEST
#
# A group is what one build makes: oriel (the compositor with
# oriel-ctrl), oriel-desk (the interface with the services kept in its
# repository, the portal backend among them) and oriel-airplay. REPOS is a directory with
# the git repositories side by side, as they are kept; SRC is one with
# their sources side by side, checked out or exported.
#
# Environment:
#   CARGO_TARGET_DIR  where cargo builds (default: SRC/target, one for the
#                     whole group)
#   ORIEL_VERSION     the version, in place of one counted from git
#   LIBEXECDIR        where programs nobody runs by hand go (default:
#                     /usr/lib, as Arch has it; /usr/libexec elsewhere)

set -euo pipefail

repos() {
    case $1 in
        oriel) echo oriel oriel-ctrl ;;
        # oriel-ui speaks the compositor's wire format and protocols from
        # oriel's crates, and both sit beside oriel-desk.
        oriel-desk) echo oriel-desk oriel-ui oriel-ipc oriel ;;
        # It speaks Wayland through oriel's wire format and protocols too.
        oriel-airplay) echo oriel-airplay oriel ;;
        *) echo "no group $1" >&2; return 1 ;;
    esac
}

packages() {
    case $1 in
        oriel) echo oriel ;;
        oriel-desk) echo oriel-desk ;;
        oriel-airplay) echo oriel-airplay ;;
        *) echo "no group $1" >&2; return 1 ;;
    esac
}

# The repositories move on apart, so the version counts the commits of
# all of them, and names the last one of the first; a release says its
# own instead (ORIEL_VERSION, 0.1.0 for the tag v0.1.0).
version() {
    if [ -n "${ORIEL_VERSION:-}" ]; then
        echo "$ORIEL_VERSION"
        return
    fi
    local count=0 repo first=
    for repo in $(repos "$1"); do
        count=$((count + $(git -C "$2/$repo" rev-list --count HEAD)))
        first=${first:-$(git -C "$2/$repo" rev-parse --short HEAD)}
    done
    printf '0.1.0.r%s.g%s\n' "$count" "$first"
}

# Only what is committed goes along, as with the PKGBUILDs' git sources.
export_() {
    local repo
    for repo in $(repos "$1"); do
        mkdir -p "$3/$repo"
        git -C "$2/$repo" archive --format=tar HEAD | tar -x -C "$3/$repo"
    done
}

# Each repository is a cargo workspace of its own, built into one target
# directory.
fetch() {
    local repo
    for repo in $(repos "$1"); do
        (cd "$2/$repo" && cargo fetch --locked --target "$(rustc --print host-tuple)")
    done
}

build() {
    export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$2/target}
    case $1 in
        oriel)
            (cd "$2/oriel" && cargo build --frozen --release --bin oriel)
            (cd "$2/oriel-ctrl" && cargo build --frozen --release)
            ;;
        oriel-desk) (cd "$2/oriel-desk" && cargo build --frozen --release --workspace) ;;
        oriel-airplay) (cd "$2/oriel-airplay" && cargo build --frozen --release) ;;
    esac
}

# What stage() puts things with.
src= dest= release= libexecdir=

# A file put in place with @bindir@ and the like filled in.
filled() {
    sed -e "s|@bindir@|/usr/bin|; s|@datadir@|/usr/share|; s|@libexecdir@|$libexecdir|" "$1" \
        | install -Dm"$2" /dev/stdin "$dest$3"
}

# A unit of the user's systemd; given `wanted`, one that comes up with
# every oriel session without anyone enabling it.
unit() {
    filled "$1" 644 "/usr/lib/systemd/user/${1##*/}"
    if [ "${2:-}" = wanted ]; then
        install -d "$dest/usr/lib/systemd/user/oriel-session.target.wants"
        ln -sf "../${1##*/}" "$dest/usr/lib/systemd/user/oriel-session.target.wants/${1##*/}"
    fi
}

program() { install -Dm755 "$release/$1" "$dest/usr/bin/$1"; }
doc() { install -Dm644 "$2" "$dest/usr/share/doc/$1/${3:-${2##*/}}"; }
license() { install -Dm644 "$2" "$dest/usr/share/licenses/$1/LICENSE"; }

# One of the services kept in oriel-desk's repository, which go in its
# package: the program, its unit, what it says of itself.
service() {
    local desk=$src/oriel-desk file
    program "$1"
    unit "$desk/systemd/$1.service" wanted
    for file in README.md IPC.md; do
        [ ! -f "$desk/$2/$file" ] || doc oriel-desk "$desk/$2/$file" "$1/$file"
    done
}

stage() {
    src=$2 dest=$3
    release=${CARGO_TARGET_DIR:-$src/target}/release
    libexecdir=${LIBEXECDIR:-/usr/lib}
    case $1 in
        oriel)
            local oriel=$src/oriel
            program oriel
            install -Dm755 -t "$dest/usr/bin" \
                "$oriel/session/oriel-session" "$oriel/session/oriel-run" "$oriel/session/oriel-webapp"
            filled "$oriel/session/oriel.desktop" 644 /usr/share/wayland-sessions/oriel.desktop
            # The session as the user's systemd has it: the compositor, the
            # target bound to it, the slice applications are started in, and
            # X11 programs (which the session starts only where
            # xwayland-satellite is installed).
            unit "$oriel/session/oriel.service"
            unit "$oriel/session/oriel-session.target"
            unit "$oriel/session/app-oriel.slice"
            unit "$oriel/session/oriel-xwayland.service" wanted
            # When what starts by itself at login does.
            install -Dm644 -t "$dest/usr/lib/systemd/user/app-@autostart.service.d" \
                "$oriel/session/app-@autostart.service.d/oriel.conf"
            doc oriel "$oriel/README.md"
            doc oriel "$oriel/oriel.example.toml"
            doc oriel "$oriel/outputs.example.toml"
            license oriel "$oriel/LICENSE"
            # The compositor's socket from the command line.
            local ctrl=$src/oriel-ctrl
            program oriel-ctrl
            install -Dm644 "$ctrl/completions/oriel-ctrl.fish" \
                "$dest/usr/share/fish/vendor_completions.d/oriel-ctrl.fish"
            install -Dm644 "$ctrl/completions/oriel-ctrl.bash" \
                "$dest/usr/share/bash-completion/completions/oriel-ctrl"
            doc oriel "$ctrl/README.md" oriel-ctrl/README.md
            ;;
        oriel-desk)
            local desk=$src/oriel-desk bin
            for bin in oriel-desk oriel-desk-lock; do
                program "$bin"
                unit "$desk/systemd/$bin.service" wanted
            done
            # The settings: kept by a service, set in a window that is an
            # ordinary application.
            service oriel-config config
            program oriel-settings
            install -Dm644 "$desk/settings/oriel-settings.desktop" \
                "$dest/usr/share/applications/oriel-settings.desktop"
            doc oriel-desk "$desk/README.md"
            doc oriel-desk "$desk/settings/IPC.md" oriel-settings/IPC.md
            license oriel-desk "$desk/LICENSE"
            # The services it shows: notifications, Nearby Share, screen
            # recording, the input method and the on-screen keyboard.
            service oriel-notify notify
            service oriel-share share
            service oriel-record record
            service oriel-im im
            service oriel-osk osk
            # The portal backend, which the session bus starts as well
            # when one of its names is asked for first: in libexec, as
            # nobody runs it by hand, with what it starts beside it, where
            # it looks for them (oriel-screencast, and oriel-portal-ask,
            # which asks the user); and which backend answers which
            # portal.
            local portal=$desk/portal file
            install -Dm755 -t "$dest$libexecdir" \
                "$release/xdg-desktop-portal-oriel" "$release/oriel-screencast" \
                "$release/oriel-portal-ask"
            unit "$desk/systemd/xdg-desktop-portal-oriel.service" wanted
            install -Dm644 "$portal/oriel-portals.conf" \
                "$dest/usr/share/xdg-desktop-portal/oriel-portals.conf"
            install -Dm644 "$portal/oriel.portal" \
                "$dest/usr/share/xdg-desktop-portal/portals/oriel.portal"
            for file in "$portal"/dbus/*.service; do
                filled "$file" 644 "/usr/share/dbus-1/services/${file##*/}"
            done
            doc oriel-desk "$portal/README.md" xdg-desktop-portal-oriel/README.md
            doc oriel-desk "$portal/IPC.md" xdg-desktop-portal-oriel/IPC.md
            # The window that sends through Nearby Share, which file
            # managers offer.
            program oriel-share-ui
            install -Dm644 "$desk/share/ui/oriel-share-ui.desktop" \
                "$dest/usr/share/applications/oriel-share-ui.desktop"
            ;;
        oriel-airplay)
            local airplay=$src/oriel-airplay
            program oriel-airplay
            unit "$airplay/systemd/oriel-airplay.service" wanted
            doc oriel-airplay "$airplay/README.md"
            doc oriel-airplay "$airplay/IPC.md"
            license oriel-airplay "$airplay/LICENSE"
            ;;
        *) echo "no package $1" >&2; return 1 ;;
    esac
}

export RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:-stable}
command=$1
shift
case $command in
    repos | packages | version | fetch | build | stage) "$command" "$@" ;;
    export) export_ "$@" ;;
    *) echo "no command $command" >&2; exit 1 ;;
esac

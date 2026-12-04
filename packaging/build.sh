#!/usr/bin/env bash
# Builds the desktop's packages for one distribution, in a container of
# that distribution (containers/), so that they link to its own
# libraries; podman is all the machine it runs on needs. What goes in is
# what is committed in each repository, as with the PKGBUILDs.
#
#   packaging/build.sh DISTRO [GROUP...]
#
# DISTRO is arch, debian or fedora; GROUP is oriel (the compositor and
# oriel-ctrl), oriel-desk (the interface and the services kept in its
# repository, the portal backend among them) or oriel-airplay, all three
# when none is given.
#
# Environment:
#   ORIEL_REPOS  where the repositories are, side by side (default: the
#                directory packaging/ is in)
#   ORIEL_OUT    where the packages go (default: packaging/out/DISTRO)
#   ORIEL_CACHE  what is kept from one build to the next: the crates,
#                and cargo's target directory of each group, so that a
#                build after a small change is quick (default:
#                ~/.cache/oriel-packaging/DISTRO)
#   ORIEL_VERSION  the packages' version, as a release has it (0.1.0),
#                in place of one counted from the repositories' commits
#   ORIEL_FRESH  when 1, the image is made again from nothing, with the
#                distribution's updates and the newest stable Rust
#   ORIEL_PROXY  a proxy on this machine (socks5://127.0.0.1:1080, say)
#                for the distribution's packages, Rust and the crates;
#                the containers then share this machine's network, so
#                that 127.0.0.1 is this machine's, and it is not kept in
#                the image

set -euo pipefail

here=$(dirname "$(readlink -f "$0")")

# In the container, as the user who ran this outside, with the
# repositories at /repos, this directory at /packaging, the cache at
# /cache and the packages going to /out.

arch() {
    local work=/cache/work/$1
    rm -rf "$work"
    mkdir -p "$work"
    cp -L "/packaging/arch/$1/PKGBUILD" "/packaging/arch/$1/recipe.sh" "$work"
    # -d: the packages of the other groups, which some depend on, are
    # not installed here; what they need to be built with is.
    (cd "$work" && ORIEL_REPOS=/repos SRCDEST=/cache/srcdest PKGDEST=/out makepkg -fd --noconfirm)
}

debian() {
    local work=/cache/work/$1 version
    version=$(/packaging/recipe.sh version "$1" /repos)
    rm -rf "$work"
    mkdir -p "$work/tree/debian"
    /packaging/recipe.sh export "$1" /repos "$work/tree"
    cp "/packaging/debian/$1/control" /packaging/debian/rules /packaging/recipe.sh "$work/tree/debian/"
    # The licence of the group's first repository, which is that of all
    # of it.
    cp "$work/tree/$(/packaging/recipe.sh repos "$1" | cut -d' ' -f1)/LICENSE" "$work/tree/debian/copyright"
    # 0.1.0.r82.g3c0c2ee as Debian has it: 0.1.0+r82.g3c0c2ee-1.
    cat > "$work/tree/debian/changelog" <<EOF
$1 (${version/.r/+r}-1) unstable; urgency=medium

  * Built from git.

 -- oriel packaging <packaging@oriel.invalid>  $(date -R)
EOF
    (cd "$work/tree" && dpkg-buildpackage -b -us -uc)
    mv "$work"/*.deb /out/
}

fedora() {
    local work=/cache/work/$1 version
    version=$(/packaging/recipe.sh version "$1" /repos)
    rm -rf "$work"
    mkdir -p "$work/SOURCES" "$work/$1-src"
    /packaging/recipe.sh export "$1" /repos "$work/$1-src"
    cp /packaging/recipe.sh "$work/$1-src/"
    tar -C "$work" -cf "$work/SOURCES/$1-src.tar" "$1-src"
    # 0.1.0.r82.g3c0c2ee as RPM has it: 0.1.0^r82.g3c0c2ee, which comes
    # after 0.1.0 and before 0.1.1. The specs keep no %changelog to take
    # the build's date from.
    rpmbuild -bb --define "_topdir $work" --define "_rpmdir /out" \
        --define "source_date_epoch_from_changelog 0" \
        --define "oriel_version ${version/.r/^r}" "/packaging/fedora/$1.spec"
}

if [ "${1:-}" = --inside ]; then
    distro=$2
    shift 2
    export HOME=/cache/home CARGO_HOME=/cache/cargo
    mkdir -p "$HOME"
    # The repositories are the user's, mounted from outside.
    git config --global safe.directory '*'
    for group; do
        echo "== $group for $distro"
        CARGO_TARGET_DIR=/cache/target/$group "$distro" "$group"
    done
    exit
fi

# Outside: the image, then the container.

distro=${1:?usage: build.sh arch|debian|fedora [GROUP...]}
shift
case $distro in
    arch | debian | fedora) ;;
    *) echo "no distribution $distro: arch, debian or fedora" >&2; exit 1 ;;
esac
groups=("$@")
[ ${#groups[@]} -gt 0 ] || groups=(oriel oriel-desk oriel-airplay)
for group in "${groups[@]}"; do
    "$here/recipe.sh" repos "$group" > /dev/null
done

repos=$(readlink -f "${ORIEL_REPOS:-$here/..}")
out=${ORIEL_OUT:-$here/out/$distro}
cache=${ORIEL_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/oriel-packaging/$distro}
mkdir -p "$out" "$cache"

# Debian's image has no certificates until it installs them, which it
# does over https with the host's.
ca=
for file in /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem /etc/ssl/certs/ca-certificates.crt \
    /etc/pki/tls/certs/ca-bundle.crt; do
    [ -f "$file" ] && { ca=$file; break; }
done
[ -n "$ca" ] || { echo "no certificates of this machine's found to lend the image" >&2; exit 1; }

fresh=()
[ "${ORIEL_FRESH:-0}" = 1 ] && fresh=(--no-cache --pull=always)
# podman hands the proxy's variables on to what the image is built with
# by itself, and to the container when told.
network=()
if [ -n "${ORIEL_PROXY:-}" ]; then
    export http_proxy=$ORIEL_PROXY https_proxy=$ORIEL_PROXY
    network=(--network=host --env http_proxy --env https_proxy)
fi
version=()
[ -z "${ORIEL_VERSION:-}" ] || version=(--env "ORIEL_VERSION=$ORIEL_VERSION")
podman build "${fresh[@]}" "${network[@]:0:1}" -t "oriel-build-$distro" -v "$ca:/run/host-ca.crt:ro" \
    -f "$here/containers/$distro.Containerfile" "$here/containers"

# keep-id: the user inside is the one outside, so that makepkg is not
# root and what is written is theirs. SELinux labels are left alone
# rather than the repositories relabelled.
podman run --rm "${network[@]}" "${version[@]}" --userns=keep-id --security-opt label=disable \
    -v "$repos:/repos:ro" -v "$here:/packaging:ro" -v "$cache:/cache" -v "$out:/out" \
    "oriel-build-$distro" /packaging/build.sh --inside "$distro" "${groups[@]}"

echo "packages in $out"

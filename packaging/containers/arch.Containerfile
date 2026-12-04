# Where Arch packages are built: what every PKGBUILD's makedepends ask
# for, and Rust's stable toolchain through rustup (which stands in for
# cargo), kept where any user can run it. build.sh runs makepkg in it as
# the user who runs build.sh, since makepkg does not build as root.
FROM docker.io/library/archlinux:base-devel

RUN pacman -Syu --noconfirm --needed \
        git rustup clang pkgconf shaderc \
        libdrm libglvnd libinput libxkbcommon mesa seatd systemd-libs \
        pipewire ffmpeg librime \
    && pacman -Scc --noconfirm

ENV RUSTUP_HOME=/opt/rustup
RUN rustup toolchain install stable --profile minimal && rustup default stable

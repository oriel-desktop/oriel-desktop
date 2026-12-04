# Where Debian packages are built: what debian/control's Build-Depends
# ask for, and Rust's stable toolchain through rustup (Debian's own
# rustc is too old for what the crates need), kept where any user can
# run it. build.sh runs dpkg-buildpackage in it as the user who runs
# build.sh.
FROM docker.io/library/debian:trixie

# Debian's mirrors over https. The image has no certificates until
# ca-certificates is installed, so for that first step apt is lent the
# host's (podman build -v …:/run/host-ca.crt:ro, which build.sh passes).
RUN sed -i 's|http://deb.debian.org|https://deb.debian.org|' /etc/apt/sources.list.d/debian.sources \
    && apt-get -o Acquire::https::CaInfo=/run/host-ca.crt update \
    && apt-get -o Acquire::https::CaInfo=/run/host-ca.crt install -y --no-install-recommends ca-certificates \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential debhelper git rustup clang libclang-dev pkgconf glslc \
        libseat-dev libinput-dev libxkbcommon-dev libgbm-dev libegl-dev libgles-dev \
        libudev-dev libpipewire-0.3-dev librime-dev \
        libavcodec-dev libavdevice-dev libavfilter-dev libavformat-dev libavutil-dev \
        libswresample-dev libswscale-dev \
    && rm -rf /var/lib/apt/lists/*

ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH
RUN rustup toolchain install stable --profile minimal && rustup default stable

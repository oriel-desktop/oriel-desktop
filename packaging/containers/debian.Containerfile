# Where Debian packages are built: what debian/control's Build-Depends
# ask for, and Rust's stable toolchain through rustup (Debian's own
# rustc is too old for what the crates need), kept where any user can
# run it. build.sh runs dpkg-buildpackage in it as the user who runs
# build.sh.
FROM docker.io/library/debian:trixie

# Debian's own mirrors as the image has them; ca-certificates for what
# is fetched over https afterwards (rustup, the crates).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates build-essential debhelper git rustup clang libclang-dev pkgconf glslc \
        libseat-dev libinput-dev libxkbcommon-dev libgbm-dev libegl-dev libgles-dev \
        libudev-dev libpipewire-0.3-dev librime-dev \
        libavcodec-dev libavdevice-dev libavfilter-dev libavformat-dev libavutil-dev \
        libswresample-dev libswscale-dev \
    && rm -rf /var/lib/apt/lists/*

ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH
RUN rustup toolchain install stable --profile minimal && rustup default stable

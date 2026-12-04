# Where Fedora packages are built: what the specs' BuildRequires ask
# for, and Rust's stable toolchain through rustup, kept where any user
# can run it. build.sh runs rpmbuild in it as the user who runs build.sh.
FROM registry.fedoraproject.org/fedora:45

# FFmpeg is Fedora's ffmpeg-free, which RPM Fusion's ffmpeg replaces
# with the same libraries, so what is built here runs with either.
RUN dnf -y install \
        rpm-build git-core rustup gcc clang clang-devel pkgconf glslc \
        libseat-devel libinput-devel libxkbcommon-devel mesa-libgbm-devel libglvnd-devel \
        systemd-devel pipewire-devel librime-devel ffmpeg-free-devel \
    && dnf clean all

ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH
RUN rustup-init -y --profile minimal --default-toolchain stable --no-modify-path

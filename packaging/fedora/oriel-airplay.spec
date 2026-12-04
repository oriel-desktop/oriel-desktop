# oriel-airplay as a Fedora package: casting for the desktop, a service
# of the user's, driven over its socket. build.sh makes the source (what
# is committed in oriel-airplay and oriel, whose wire format and
# protocols it speaks, with ../recipe.sh beside them) and gives the
# version as oriel_version; recipe.sh does the work.

# Release builds carry no debugging information.
%global debug_package %{nil}
# With LTO, gcc compiles playfair's C into its own bitcode, which the
# linker rustc uses cannot read.
%global _lto_cflags %{nil}

Name:           oriel-airplay
Version:        %{oriel_version}
Release:        1%{?dist}
Summary:        Casting for the oriel desktop: mirrors a screen to AirPlay receivers
License:        GPL-3.0-or-later
URL:            https://github.com/oriel-desktop/oriel
Source0:        %{name}-src.tar
ExclusiveArch:  x86_64

BuildRequires:  gcc
BuildRequires:  clang
BuildRequires:  clang-devel
BuildRequires:  pkgconf
BuildRequires:  mesa-libgbm-devel
BuildRequires:  ffmpeg-free-devel

# The sound of the machine, and encoding on the GPU. Fedora's Mesa does
# not encode H.264, nor ffmpeg-free with libx264; RPM Fusion's
# mesa-va-drivers-freeworld and ffmpeg do.
Requires:       mesa-dri-drivers
Recommends:     pipewire-pulseaudio
Suggests:       libva-intel-media-driver

%description
Mirrors a screen to AirPlay receivers. A service of the user's that
comes up with every oriel session, driven over its socket.

%prep
%setup -q -n %{name}-src

%build
./recipe.sh fetch %{name} .
./recipe.sh build %{name} .

# Its files, and the directories no package installed here already has,
# listed for %%files.
%install
export LIBEXECDIR=%{_libexecdir}
./recipe.sh stage %{name} . staged
cp -a staged/. %{buildroot}/
(cd staged
 find . ! -type d | cut -c2-
 find . -mindepth 1 -type d | cut -c2- | while read -r dir; do
     rpm -qf "$dir" > /dev/null 2>&1 || echo "%%dir $dir"
 done) > %{name}.files

%files -f %{name}.files

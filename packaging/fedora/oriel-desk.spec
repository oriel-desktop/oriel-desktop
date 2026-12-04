# oriel-desk as a Fedora package: the desktop's interface with
# oriel-config, oriel-settings and its lock, and the services kept in
# its repository, oriel-notify, oriel-share, oriel-record, oriel-im,
# oriel-osk and xdg-desktop-portal-oriel.
# build.sh makes the source (what is committed in oriel-desk, oriel-ui,
# oriel-ipc and oriel, with ../recipe.sh beside them) and gives the
# version as oriel_version; recipe.sh does the work.

# Release builds carry no debugging information.
%global debug_package %{nil}
# With LTO, gcc compiles the bits of C in the crates into its own
# bitcode, which the linker rustc uses cannot read.
%global _lto_cflags %{nil}

Name:           oriel-desk
Version:        %{oriel_version}
Release:        1%{?dist}
Summary:        The interface of the oriel desktop, drawn with oriel-ui, and the services it shows
License:        MIT
URL:            https://github.com/oriel-desktop/oriel
Source0:        %{name}-src.tar
ExclusiveArch:  x86_64

# oriel-ui compiles its shaders with glslc; oriel-record's FFmpeg
# bindings and oriel-screencast's PipeWire ones are generated with clang
# and found with pkg-config; oriel-im links librime. ffmpeg-free has the same libraries as RPM Fusion's
# ffmpeg, so what is built here runs with either.
BuildRequires:  gcc
BuildRequires:  clang
BuildRequires:  clang-devel
BuildRequires:  pkgconf
BuildRequires:  glslc
BuildRequires:  mesa-libgbm-devel
BuildRequires:  libxkbcommon-devel
BuildRequires:  librime-devel
BuildRequires:  ffmpeg-free-devel
BuildRequires:  pipewire-devel

# What oriel-ui draws with, opened while it runs: Vulkan on the GPU.
Requires:       vulkan-loader
Requires:       mesa-vulkan-drivers
Requires:       fontconfig
# The password of the lock, checked by PAM (opened by dlopen).
Requires:       pam
# The services it shows and sets: the network, Bluetooth, the battery
# and the power profile (Fedora's own tuned-ppd answers as
# power-profiles-daemon does), the user's account (its password changed
# by passwd), sound, the name of the machine, and what is trashed or
# opened (gio).
Requires:       NetworkManager
Requires:       bluez
Requires:       upower
Requires:       (power-profiles-daemon or tuned-ppd)
Requires:       accountsservice
Requires:       passwd
Requires:       pipewire-pulseaudio
Requires:       systemd
Requires:       glib2
# The portal backend: the portal it answers for, GTK's backend, which
# answers what it leaves (and the keyring, Secret), the session bus that
# starts it, and PipeWire, through which oriel-screencast shows screens.
Requires:       xdg-desktop-portal
Requires:       xdg-desktop-portal-gtk
Requires:       gnome-keyring
Requires:       dbus
Requires:       pipewire
# It was a package of its own, made beside oriel.
Obsoletes:      xdg-desktop-portal-oriel < %{version}-%{release}
Provides:       xdg-desktop-portal-oriel = %{version}-%{release}
# oriel-record finds the GPU through Mesa. Fedora's Mesa does not encode
# H.264 or H.265; RPM Fusion's mesa-va-drivers-freeworld does.
Requires:       mesa-dri-drivers
# oriel-im: Rime's schemas, luna pinyin among them, and what every
# schema needs.
Requires:       brise
# Its icons, and text in every language, Chinese and emoji among them.
Requires:       adwaita-icon-theme
Requires:       google-noto-sans-fonts
Requires:       google-noto-sans-cjk-fonts
Requires:       google-noto-color-emoji-fonts
# Casting, which the quick settings show when it is there; the chime of
# notifications and the sound loudness makes as it changes (pw-play);
# files to and from paired Bluetooth devices.
Recommends:     oriel-airplay
Recommends:     pipewire-utils
Recommends:     sound-theme-freedesktop
Recommends:     bluez-obexd
Suggests:       libva-intel-media-driver

%description
The wallpaper and the files on the desktop, the dock, the quick
settings, notifications and the bar; oriel-config, which keeps every
program's settings, and the settings window, oriel-settings; the lock,
oriel-desk-lock; and the services it shows: notifications
(oriel-notify), Nearby Share with Android devices (oriel-share and its
window oriel-share-ui), screen recording on the GPU (oriel-record), the
input method (oriel-im, librime behind input-method-v2), the
on-screen keyboard (oriel-osk) and the portal backend
(xdg-desktop-portal-oriel: global shortcuts, screenshots, screen casting
and remote desktop, wallpapers, the portal's appearance settings and
org.freedesktop.ScreenSaver, and which portal backend answers what). All
come up with every oriel session.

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

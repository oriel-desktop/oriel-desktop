# The compositor as a Fedora package: oriel itself with the session and
# oriel-ctrl.
# build.sh makes the source (what is committed in each repository, with
# ../recipe.sh beside them) and gives the version as oriel_version;
# recipe.sh does the work.

# Release builds carry no debugging information.
%global debug_package %{nil}
# With LTO, gcc compiles the bits of C in the crates (libseat's log
# handler) into its own bitcode, which the linker rustc uses cannot read.
%global _lto_cflags %{nil}

Name:           oriel
Version:        %{oriel_version}
Release:        1%{?dist}
Summary:        A stacking Wayland compositor
License:        MIT
URL:            https://github.com/oriel-desktop/oriel
Source0:        %{name}-src.tar
ExclusiveArch:  x86_64

BuildRequires:  gcc
BuildRequires:  pkgconf
BuildRequires:  libseat-devel
BuildRequires:  libinput-devel
BuildRequires:  libxkbcommon-devel
BuildRequires:  mesa-libgbm-devel
BuildRequires:  libglvnd-devel
BuildRequires:  systemd-devel

# What the session starts beside the compositor: the interface (with
# the portal backend) and X11 programs.
Requires:       oriel-desk
Requires:       xwayland-satellite
# What draws with GLES, and the text it draws itself.
Requires:       mesa-dri-drivers
Requires:       google-noto-sans-fonts
# What the session runs: the journal (systemd-cat), the user's systemd
# and session bus, the lock of the display it chooses (flock), and the
# scale X11 programs are told (xrdb, wayland-info); and what oriel-run
# does: applications as services (systemd-run), and what opens a file
# (gio); and what oriel-webapp waits with (curl, flock).
Requires:       systemd
Requires:       dbus
Requires:       util-linux
Requires:       xrdb
Requires:       wayland-utils
Requires:       glib2
Requires:       curl
Suggests:       chromium

%description
oriel is a stacking Wayland compositor written from scratch, with the
session that starts the oriel desktop: its systemd user units and the
entry the display manager offers at login; and oriel-ctrl, its own
socket from the command line.

%prep
%setup -q -n %{name}-src

%build
./recipe.sh fetch %{name} .
./recipe.sh build %{name} .

# Each package's files, and the directories no package installed here
# already has, listed for %%files.
%install
export LIBEXECDIR=%{_libexecdir}
for package in oriel; do
    ./recipe.sh stage $package . staged/$package
    cp -a staged/$package/. %{buildroot}/
    (cd staged/$package
     find . ! -type d | cut -c2-
     find . -mindepth 1 -type d | cut -c2- | while read -r dir; do
         rpm -qf "$dir" > /dev/null 2>&1 || echo "%%dir $dir"
     done) > $package.files
done

%files -f oriel.files

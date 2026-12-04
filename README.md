# Oriel

Oriel is a Wayland desktop for Linux, written in Rust from the compositor up: a stacking compositor of its own (no wlroots, smithay or libwayland), an interface with a dock, quick settings, notifications, a lock screen and a settings window, and the services behind them.

![The desktop, with the file manager and the settings window](docs/screenshots/desktop.webp)

| | |
|---|---|
| ![The overview](docs/screenshots/overview.webp) | ![The applications](docs/screenshots/applications.webp) |
| The overview, every window of a screen side by side | The applications, from the dock |
| ![The date and the notifications](docs/screenshots/notifications.webp) | ![Quick settings in dark mode](docs/screenshots/quick-settings-dark.webp) |
| The date and the notifications | Quick settings, in dark mode |

This repository ties it together: the projects are submodules, and `packaging/` builds them into packages for Arch, Debian and Fedora, which every release carries.

## Install

On x86_64 Arch Linux, Debian 13 (trixie) or Fedora:

```sh
curl -fsSL https://raw.githubusercontent.com/oriel-desktop/oriel-desktop/main/install.sh | bash
```

It picks the packages for your system from the latest [release](https://github.com/oriel-desktop/oriel-desktop/releases) and hands them to `pacman`, `apt-get` or `dnf`, which bring in what they depend on. Options go after `bash -s --`:

| Option | |
|---|---|
| `--tag v0.1.0` | that release instead of the latest |
| `--no-airplay` | leave out casting to AirPlay receivers |
| `--yes` | install without being asked |
| `--dry-run` | only say what would be installed |

You can also download the packages from the release page and install them yourself. Then log out and choose **Oriel** at the login screen.

It needs a GPU with Vulkan, as the interface draws on it. Debian has no xwayland-satellite, so X11 programs are not shown there.

## Projects

| | |
|---|---|
| [oriel](https://github.com/oriel-desktop/oriel) | the compositor, its session and its units |
| [oriel-desk](https://github.com/oriel-desktop/oriel-desk) | the interface, the lock screen, the settings window, and the services: settings, notifications, Nearby Share, screen recording, the input method, the on-screen keyboard and the portal backend |
| [oriel-ui](https://github.com/oriel-desktop/oriel-ui) | the UI library the interface is drawn with |
| [oriel-ipc](https://github.com/oriel-desktop/oriel-ipc) | the sockets the services talk over |
| [oriel-ctrl](https://github.com/oriel-desktop/oriel-ctrl) | the compositor's socket from the command line |
| [oriel-airplay](https://github.com/oriel-desktop/oriel-airplay) | mirroring a screen to AirPlay receivers |

## Building the packages

```sh
git clone --recurse-submodules https://github.com/oriel-desktop/oriel-desktop.git
cd oriel-desktop
packaging/build.sh fedora        # or arch, debian
```

Each distribution's packages are built in a container of it, so podman is all the machine needs; they land in `packaging/out/`. A tag `v*` pushed here has GitHub build all three and publish them as a release.

## License

Each project has its own license: MIT, except oriel-airplay, which is GPL-3.0-or-later.

The wallpaper in the screenshots is GNOME's "Glass Chip", from [gnome-backgrounds](https://gitlab.gnome.org/GNOME/gnome-backgrounds), under CC BY-SA 3.0.

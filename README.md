## GTK_UNIT_SCALE

This fork introduces a new environment variable `GTK_UNIT_SCALE` that allows you to scale all dimension units in GTK applications. This complements GTK's existing text scaling functionality by adjusting the physical dimensions of widgets while leaving text sizes unaffected (assuming proper CSS styling).

Vanilla GTK:
![Vanilla GTK](gtk-vanilla.png)

`GTK_UNIT_SCALE=0.8`:
![GTK with `GTK_UNIT_SCALE=0.8`](gtk-unit-scale.png)

### Usage

Set the `GTK_UNIT_SCALE` environment variable to a floating-point value between 0.8 and 1.0 (1.0 has no effect). Values below 0.75 may cause visual glitches.

```bash
export GTK_UNIT_SCALE=0.9
... launch GTK apps ...
```

To apply the change system-wide, set the variable in `/etc/environment`:
```bash
GTK_UNIT_SCALE=0.9
```

### Benefits

- Increases information density for better usability
- Provides more compact widgets without affecting text size
- Offers an alternative to fractional scaling; at this point it is just downsampling which significantly decreases the rendering quality
- It should be useful on all screens, but it particularly shines on mid-DPI screens (like the Macbook Air below)
- It is theme independent; you can still enjoy the nice work of [Vince](https://github.com/vinceliuice) :)

### Testing

This patch has been successfully tested on:
- 15-inch MacBook Air (224 PPI) - can't live without it, a significant quality of life improvement
- 27-inch 4K display (163 PPI) - not necessary but a noticeable improvement

### Implementation

The patch is available for:
- [GTK4](https://github.com/let-def/gtk-unit-scale/blob/packaging/gtk4_unit_scale.patch)
- [GTK3](https://github.com/let-def/gtk-unit-scale/blob/packaging/gtk3_unit_scale.patch)
- [GNOME Shell](https://github.com/let-def/gtk-unit-scale/blob/packaging/gnome-shell_unit_scale.patch)

You probably want to apply all of them.

### GNOME Shell

GNOME Shell does not draw its UI with GTK: it uses St, which has its own CSS engine. [gnome-shell_unit_scale.patch](gnome-shell_unit_scale.patch) applies the same scaling to St's `px` lengths (padding, margins, sizes, borders, spacing, icon sizes, shadows, ...). Font sizes are left untouched, including those given in `px`.

The shell reads `ST_UNIT_SCALE`, or falls back to `GTK_UNIT_SCALE` when it is unset, so a single variable can drive GTK and the shell:

```bash
GTK_UNIT_SCALE=0.9  # GTK apps and GNOME Shell
ST_UNIT_SCALE=1.0   # optional: keep the shell unscaled
```

The variable must be in the environment of the shell itself (`/etc/environment`, or `~/.config/environment.d/*.conf` for a single user); log out and back in to apply it. Setting it in `/etc/environment` also affects the GDM login screen.

Limitations:
- sizes hardcoded in the shell's JavaScript (or in extensions' code) are not scaled, only those coming from CSS;
- `em`-based lengths follow the font size, so they are not scaled either (same as GTK).

### Note

This patch is provided without guarantees and is maintained based on personal usage. It has worked well on recent Arch and Fedora systems. Consider this a temporary solution until a better (upstream?) solution becomes available.

## Installation

The [packaging](https://github.com/let-def/gtk-unit-scale/tree/packaging) branch provides a Makefile and templates for easily building packages.

The simplest way to build the packages:

``` sh
git clone --single-branch --branch=packaging https://github.com/let-def/gtk-unit-scale
cd gtk-unit-scale

# For Archlinux
make archlinux-gtk3 archlinux-gtk4
make archlinux-gnome-shell

# For Fedora
make fedora-gtk3
# Manually install the generated packages
make fedora-gtk4
# Manually install the generated packages
make fedora-gnome-shell
# Manually install the generated packages

# Back to the official packages
make fedora-revert
```

On Fedora, build dependencies are installed on the host, which can conflict with already patched packages: for instance gnome-shell needs `gtk3-devel`, which cannot be installed from the repositories alongside a patched `gtk3`. The `fedora-mock-gtk3`, `fedora-mock-gtk4` and `fedora-mock-gnome-shell` targets instead build in a clean chroot with [mock](https://rpm-software-management.github.io/mock/) (requires `sudo usermod -aG mock $USER`), and leave the packages in `fedora-mock-<package>/RPMS/`.

Locally built packages have no vendor, so dnf refuses by default to swap them with Fedora's: install them with `sudo dnf install --allow-vendor-change <packages>`.

Distribution updates replace the patched packages: rebuild them after each GTK or gnome-shell update.

The package spec files for Fedora and Arch are patched automatically:
- [Fedora](https://github.com/let-def/gtk-unit-scale/blob/packaging/spec-patch.sh)
- [Arch](https://github.com/let-def/gtk-unit-scale/blob/packaging/pkgbuild-patch.awk)

## Flatpak

Flatpak apps use the GTK from their runtime, not the system one. To build
patched libraries for your installed GNOME runtimes and enable them:

```
./flatpak.sh build
GTK_UNIT_SCALE=0.9 ./flatpak.sh enable --all
```

Restart the apps afterwards. Run `./flatpak.sh disable --all` to undo.
Rebuild after runtime updates, and run `enable` again when an app moves
to a new GNOME version.

To enable it for a single app, find its ID and pass it to `enable`:

```
flatpak list --app --columns=name,application,runtime | grep org.gnome.Platform
./flatpak.sh enable APP_ID
```

Only apps using `org.gnome.Platform` are supported.

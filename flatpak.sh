#!/usr/bin/env bash
# Build GTK3/GTK4 with the unit-scale patches for Flatpak apps.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DATA=${XDG_DATA_HOME:-$HOME/.local/share}/gtk-unit-scale
OVERRIDES=${FLATPAK_USER_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/flatpak}/overrides
SCALE=${GTK_UNIT_SCALE:-0.9}

die()  { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }

usage() {
  cat <<EOF
Usage:
  ./flatpak.sh build [VERSION...]       Build for GNOME runtimes (default: all in use)
  ./flatpak.sh enable --all | APP_ID... Use the patched GTK in these apps
  ./flatpak.sh disable --all | APP_ID...  Go back to the stock GTK

Set the scale when enabling: GTK_UNIT_SCALE=0.85 ./flatpak.sh enable --all

Find an APP_ID (only apps on org.gnome.Platform are supported):
  flatpak list --app --columns=name,application,runtime | grep org.gnome.Platform

EOF
}

# --- Runs inside the SDK sandbox ---

build_gtk() { # name, pkg-config module, meson options...
  local name=$1 version
  version=$(pkg-config --modversion "$2")
  shift 2
  echo "==> Building $name $version"
  git clone --depth 1 --branch "$version" \
    https://gitlab.gnome.org/GNOME/gtk.git "$name"
  patch -d "$name" -p1 < "$WORK/${name}_unit_scale.patch"
  meson setup "$name/build" "$name" --prefix=/usr \
    --libdir="lib/$MULTIARCH" --buildtype=release "$@"
  ninja -C "$name/build"
  DESTDIR="$WORK/out" ninja -C "$name/build" install
}

sandbox_build() {
  WORK=$1
  MULTIARCH=$(gcc -print-multiarch)
  cd "$WORK"

  build_gtk gtk3 gtk+-3.0 -Dintrospection=false -Ddemos=false \
    -Dexamples=false -Dtests=false
  build_gtk gtk4 gtk4 -Dintrospection=disabled -Dbuild-demos=false \
    -Dbuild-examples=false -Dbuild-tests=false -Dbuild-testsuite=false

  mkdir lib
  cp -a "out/usr/lib/$MULTIARCH"/lib{gtk-3,gdk-3,gtk-4}.so.* lib/
  if LD_LIBRARY_PATH="$WORK/lib" ldd lib/*.so.* | grep "not found"; then
    die "the built libraries have missing dependencies"
  fi
}

# --- Runs on the host ---

all_apps() { flatpak list --app --columns=application | sort -u; }

# Prints ARCH/VERSION, or nothing if the app doesn't use the GNOME runtime
app_target() {
  local runtime
  runtime=$(flatpak info --show-runtime "$1") || return 0
  case $runtime in
    org.gnome.Platform/*) echo "${runtime#org.gnome.Platform/}" ;;
  esac
}

cmd_build() {
  local targets=() target app sdk work v
  if (($#)); then
    for v in "$@"; do targets+=("$(flatpak --default-arch)/$v"); done
  else
    mapfile -t targets < <(
      for app in $(all_apps); do app_target "$app"; done | sort -u)
  fi
  ((${#targets[@]})) || die "no apps using the GNOME runtime were found"

  for target in "${targets[@]}"; do
    sdk=org.gnome.Sdk/$target
    work=$DATA/work/$target
    flatpak info "$sdk" >/dev/null 2>&1 || flatpak install flathub "$sdk"

    rm -rf "$work"
    mkdir -p "$work"
    cp "$REPO"/gtk{3,4}_unit_scale.patch "$work/"
    cp "${BASH_SOURCE[0]}" "$work/build.sh"
    flatpak run --share=network --filesystem="$work" --command=bash \
      "$sdk" "$work/build.sh" __sandbox_build "$work" ||
      die "build failed for GNOME $target (files kept in $work)"

    mkdir -p "$DATA/lib/$target"
    rm -rf "$DATA/lib/$target"
    mv "$work/lib" "$DATA/lib/$target"
    rm -rf "$work"
    echo "==> Built for GNOME $target"
  done
}

cmd_enable() {
  local app target lib current
  for app in "$@"; do
    target=$(app_target "$app")
    if [[ -z $target ]]; then
      warn "$app: not using the GNOME runtime, skipped"
      continue
    fi
    lib=$DATA/lib/$target
    if [[ ! -d $lib ]]; then
      warn "$app: no build for GNOME $target, skipped"
      continue
    fi
    current=$(flatpak info --show-permissions "$app" |
      sed -n 's/^LD_LIBRARY_PATH=//p')
    if [[ -n $current && $current != "$DATA"/* ]]; then
      warn "$app: already sets LD_LIBRARY_PATH, skipped"
      continue
    fi
    remove_override "$app"
    flatpak override --user --filesystem="$lib:ro" \
      --env=LD_LIBRARY_PATH="$lib" --env=GTK_UNIT_SCALE="$SCALE" "$app"
    echo "$app: enabled (scale $SCALE)"
  done
}

# Removes only our settings, keeping the user's other overrides
remove_override() {
  local file=$OVERRIDES/$1
  [[ -f $file ]] || return 0
  sed -i \
    -e "\|^LD_LIBRARY_PATH=$DATA/|d" \
    -e '/^GTK_UNIT_SCALE=/d' \
    -e "/^filesystems=/s|$DATA/lib/[^;]*;||g" \
    -e '/^filesystems=$/d' "$file"
}

cmd_disable() {
  local app
  for app in "$@"; do
    remove_override "$app"
    echo "$app: disabled"
  done
}

command=${1:-}
(($#)) && shift

case $command in
  __sandbox_build) sandbox_build "$1" ;;
  build|enable|disable)
    command -v flatpak >/dev/null || die "flatpak is not installed"
    if [[ $command != build ]]; then
      (($#)) || { usage; exit 1; }
      if [[ $1 == --all ]]; then
        mapfile -t apps < <(all_apps)
        set -- "${apps[@]}"
      fi
    fi
    "cmd_$command" "$@"
    ;;
  *) usage; [[ $command == -h || $command == --help ]] ;;
esac

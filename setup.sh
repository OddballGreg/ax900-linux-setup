#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

readonly upstream=https://github.com/shenmintao/aic8800d80.git
readonly revision=7eb188daea212545b2e037eb16234359d591f925

case "${1:-}" in
  --help|-h)
    printf '%s\n' 'Usage: bash setup.sh --mcu1' \
      'Install the pinned AIC8800D80 driver for a confirmed MCU1 dongle on Ubuntu 24.04 or a pacman-based system.'
    exit 0 ;;
  --mcu1)
    if (( $# != 1 )); then
      printf '%s\n' 'Usage: bash setup.sh --mcu1' >&2
      exit 2
    fi ;;
  *) printf '%s\n' 'Confirm your hardware first; see README.md and run with --mcu1.' >&2; exit 2 ;;
esac

if (( EUID == 0 )); then
  printf '%s\n' 'Run as your normal user. setup.sh uses sudo for installation.' >&2
  exit 1
fi

# shellcheck disable=SC1091
. /etc/os-release
prefer_pacman=false
headers=
case " ${ID:-} ${ID_LIKE:-} " in
  *' biglinux '*|*' manjaro '*|*' arch '*) prefer_pacman=true ;;
esac
if [[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 24.04 ]]; then
  :
elif command -v pacman >/dev/null && { $prefer_pacman ||
     { ! command -v apt-get >/dev/null && ! command -v dnf >/dev/null &&
       ! command -v yum >/dev/null; }; }; then
  kernel=$(uname -r)
  pkgbase="/usr/lib/modules/$kernel/pkgbase"
  if [[ ! -r $pkgbase ]] || ! read -r kernel_package < "$pkgbase" ||
     [[ ! $kernel_package =~ ^[a-zA-Z0-9][a-zA-Z0-9@._+-]*$ ]]; then
    printf 'Cannot identify a kernel package for %s. If the kernel was upgraded, reboot and retry.\n' "$kernel" >&2
    exit 1
  fi
  headers="${kernel_package}-headers"
  if ! pacman -Si "$headers" >/dev/null; then
    printf 'Cannot find %s in the configured pacman repositories for kernel %s.\n' "$headers" "$kernel" >&2
    exit 1
  fi
  printf 'Running kernel: %s; headers candidate: %s\n' "$kernel" "$headers"
else
  {
    printf 'Unsupported package-manager setup on %s (kernel %s).\n' "${PRETTY_NAME:-this system}" "$(uname -r)"
    printf 'Distribution identifiers: ID=%s, ID_LIKE=%s\n' "${ID:-unset}" "${ID_LIKE:-unset}"
    printf 'The installer expects Ubuntu 24.04 or a pacman-based system.\n'
    if ! command -v pacman >/dev/null; then
      printf 'Pacman check failed: pacman was not found on PATH.\n'
    fi
    for manager in apt-get dnf yum; do
      if $prefer_pacman; then break; fi
      if command -v "$manager" >/dev/null; then
        printf 'Pacman check failed: %s was found on PATH. The upstream installer checks for it before pacman.\n' "$manager"
      fi
    done
    printf 'Nothing was changed. You can rerun this check and share the output above.\n'
  } >&2
  exit 1
fi

if ! command -v git >/dev/null; then
  printf '%s\n' 'Install Git with your package manager first. Nothing was changed.' >&2
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
git init -q --template= "$work"
git -C "$work" fetch -q --depth=1 "$upstream" "$revision"
git -C "$work" -c core.autocrlf=false -c core.hooksPath=/dev/null checkout -q --detach FETCH_HEAD
fetched=$(git -C "$work" rev-parse HEAD)
if [[ $fetched != "$revision" ]]; then
  printf '%s\n' "The fetched revision doesn't match the pinned commit. Nothing was installed." >&2
  exit 1
fi

printf 'Fetched and verified %s at %s\n' "$upstream" "$revision"
if $prefer_pacman && [[ -n ${headers:-} ]]; then
  if ! git -C "$work" -c core.autocrlf=false -c core.eol=lf apply <<'PATCH'
diff --git a/install.sh b/install.sh
--- a/install.sh
+++ b/install.sh
@@ -184,4 +184,12 @@
-    if command -v apt-get &> /dev/null; then
+    if ! command -v pacman &> /dev/null; then
+        print_error "Pacman was not found on the installer PATH."
+        exit 1
+    fi
+    DETECTED_PKG_MANAGER="pacman"
+    print_success "Detected: Arch Linux (pacman)"
+    return 0
+
+    if command -v apt-get &> /dev/null; then
         pkg_manager="apt"
         distro_name="Debian/Ubuntu"
     elif command -v dnf &> /dev/null; then
PATCH
  then
    printf 'Could not apply the pacman preference. Nothing was installed.\n' >&2
    exit 1
  fi
  printf 'Adjusted the fetched installer to prefer pacman on this system.\n'
  printf 'Review the local change with: git -C %q diff -- install.sh\n' "$work"
fi

printf '%s\n' 'The upstream installer will run with sudo. It can install packages, firmware, a DKMS module, and udev and usb_modeswitch rules, and update the initramfs.'
printf 'You can read it now at %s/install.sh\n' "$work"
printf '%s\n' 'Unplug the dongle, then type install to continue. Anything else cancels.'
read -r -p '> ' answer || answer=
if [[ $answer != install ]]; then
  printf '%s\n' 'Cancelled. Nothing was installed.' >&2
  exit 1
fi

if ! sudo -- env DEBIAN_FRONTEND=noninteractive bash "$work/install.sh"; then
  printf '%s\n' 'The upstream installer stopped. Read its last message above, then see Troubleshooting in README.md.' >&2
  exit 1
fi
printf '%s\n' 'Check the upstream installer summary.' \
  'If Secure Boot is on, import the signing key before you reboot. See README.md.' \
  'Then reboot and reconnect the dongle.' \
  'The matching uninstall.sh is in /usr/src/aic8800-1.0.0. See README.md before using it.'

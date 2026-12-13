# AX900 Wi-Fi and Bluetooth on Ubuntu 24.04 and pacman-based Linux (AIC8800D80, MCU1)

`setup.sh` is a short wrapper you can read in a minute. It fetches commit [`7eb188d`](https://github.com/shenmintao/aic8800d80/tree/7eb188daea212545b2e037eb16234359d591f925) of the upstream [AIC8800D80 Linux driver](https://github.com/shenmintao/aic8800d80) (the tip of its `legacy-mcu1` branch when this was written), checks the hash, and asks you to type `install`. Only then does it run the upstream installer with sudo. Nothing is installed before that prompt.

As root, the upstream installer installs packages, firmware, a DKMS module, and udev and `usb_modeswitch` rules. It also updates the initramfs. DKMS rebuilds the driver from that source on every kernel update. Review the [pinned source](https://github.com/shenmintao/aic8800d80/tree/7eb188daea212545b2e037eb16234359d591f925), starting with [`install.sh`](https://github.com/shenmintao/aic8800d80/blob/7eb188daea212545b2e037eb16234359d591f925/install.sh).

## Status

**Test build.** The BigLinux hardware test on a physical machine is still pending.

Tested on Ubuntu 24.04.5 with kernel `7.0.0-43-generic` and Secure Boot off. The dongle scanned Wi-Fi on 2.4 and 5 GHz and found Bluetooth devices in a live test. The wrapper installed the DKMS driver, and reconnecting the dongle brought up both interfaces automatically. Wi-Fi association, Bluetooth pairing, reboot and Secure Boot on were not tested.

On BigLinux in QEMU, DKMS built the driver for `7.3.4-3-MANJARO`, and the module was still installed after reboot. USB passthrough was inconclusive, so automatic mode switching, Wi-Fi scanning and Bluetooth discovery remain unverified on BigLinux.

The pacman path is experimental. The wrapper reads the running kernel's package name from `pkgbase` and checks whether its `-headers` package is available before requesting sudo. Package availability does not guarantee a version match. The upstream installer test-builds against the running kernel. If matching headers are unavailable, boot a kernel with matching headers before retrying. The wrapper does not refresh pacman's database or upgrade the system.

On BigLinux, Manjaro and Arch-based systems, the wrapper adjusts the fetched installer to use `pacman` even if another package manager is present. This adjustment happens locally after the pinned upstream commit is verified and before the install prompt.

## Is this your dongle?

The tested dongle was labeled **AX900+BT5.4 Wireless USB Adapter**, with `TA-2024/1544` on the box.

| State | `lsusb` ID |
|---|---|
| Storage mode (shows up as a small drive) | `a69c:5721` |
| Switched, no firmware loaded | `a69c:8d80` |
| Working, firmware loaded | `a69c:8d81` |

Its driver log showed `chip_id=7, chip_mcu_id = 1, product_id=0x8820`.

Neither the retail name nor the USB IDs tell you the MCU revision, and `setup.sh` is only for MCU revision 1. Upstream recommends its `main` branch when the revision is unknown. To find out:

1. Install the upstream [`main` branch](https://github.com/shenmintao/aic8800d80/tree/main) as its README describes, and plug in the dongle. This runs the upstream installer with sudo from a branch that isn't pinned, so review it the same way.
2. Run `sudo dmesg | grep chip_mcu_id`. If it prints nothing and `lsusb` shows `a69c:5721`, follow the first Troubleshooting step, then run the command again.
3. If it shows `chip_mcu_id = 1`, unplug the dongle and run `setup.sh` below. It replaces the `main` install. If it shows another value, stay on `main`. If it still prints nothing, follow the upstream README's troubleshooting and don't use `setup.sh`.

## Before you install

- You need Git, administrator access and an Internet connection that doesn't depend on the dongle.
- The upstream installer replaces an earlier install of this same driver. Remove AIC8800 drivers from other projects first. `dkms status` lists DKMS drivers.
- If Secure Boot is enabled on a pacman-based system, follow your distribution's module-signing instructions. On Ubuntu, if `mokutil --sb-state` says Secure Boot is enabled, the upstream installer shows a warning and asks `Continue installation? (y/N)`. Answer `y`. The driver loads only after you enroll the DKMS signing key:
  1. After the install, run `sudo mokutil --test-key /var/lib/shim-signed/mok/MOK.der`. If it says the key is already enrolled, skip the next two steps.
  2. Run `sudo mokutil --import /var/lib/shim-signed/mok/MOK.der` and set a one-time password.
  3. At the next reboot, choose **Enroll MOK** in the blue MOK manager screen and type that password.

## Install

From a copy of this repository, unplug the dongle and run:

```sh
bash setup.sh --mcu1
```

`--mcu1` confirms you checked the MCU revision above. When the upstream installer finishes, enroll the signing key if Secure Boot is on (see Before you install). Then reboot and reconnect the dongle.

## Check it worked

- `lsusb` shows `a69c:8d81`.
- `dkms status` shows `aic8800/1.0.0` installed for the kernel that `uname -r` prints.
- `nmcli device` shows a `wifi` device.
- `bluetoothctl list` shows a controller.

After each kernel update, check `dkms status` again. If the driver isn't installed for the new kernel, boot the previous kernel from the GRUB **Advanced options** menu. To show that menu, hold Shift or press Esc while the computer starts.

## Troubleshooting

If `lsusb` still shows `a69c:5721`, eject the dongle's small drive in Files if it shows up there, run `sudo usb_modeswitch -v 0xa69c -p 0x5721 -K`, then check `lsusb` again.

If you use a USB-C converter and the dongle doesn't appear at all, insert the dongle and converter together.

If `lsusb` shows `a69c:8d81` but `nmcli device` shows no `wifi` device and Secure Boot is on, the key probably isn't enrolled. Check with `sudo mokutil --test-key /var/lib/shim-signed/mok/MOK.der`.

If the upstream installer stops with an error, keep its output and run `dkms status`. To undo a partial install, follow Removal.

## Removal

The upstream installer keeps a copy of the pinned source, including `uninstall.sh`, in `/usr/src/aic8800-1.0.0`. The uninstaller deletes that directory, so copy the script somewhere else first and preview what it will do:

```sh
u=$(mktemp)
cp /usr/src/aic8800-1.0.0/uninstall.sh "$u"
bash "$u" --dry-run
sudo bash "$u"
```

If that directory is missing, use `uninstall.sh` from the [pinned commit](https://github.com/shenmintao/aic8800d80/blob/7eb188daea212545b2e037eb16234359d591f925/uninstall.sh).

The uninstaller moves the firmware to `/var/backups` and leaves packages such as `dkms` installed. If the upstream installer found different AIC8800 firmware already installed, it moved it to `/var/backups/aic8800-firmware-install-*`. The uninstaller doesn't restore it.

## License and support

This independent wrapper is MIT licensed and is not affiliated with the upstream project. It downloads the upstream driver, which is licensed separately under GPL-2.0-only. Report wrapper problems here and driver bugs to the [upstream project](https://github.com/shenmintao/aic8800d80/issues).

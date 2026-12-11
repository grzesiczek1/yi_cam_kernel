# Kernel build for the Yi cameras (Allwinner V831)

Linux 4.9.118 kernel compatible with the stock kernel of the Yi cameras based on the V831 SoC (sun8iw19p1).

## Requirements

- **x86_64** Linux (Debian/Ubuntu; tested on Debian 13). The prebuilt toolchain does not run on ARM.
- About 1.5 GB of free space (sources, toolchain and build tree).
- Internet access to GitHub for `setup.sh` (kernel and Wi-Fi sources, toolchain), unless the archives are in `download/`.

## Usage

```
bash setup.sh            # packages (sudo apt), sources in src/, toolchain in toolchain-sunxi-musl/
bash build.sh <model>    # config + build -> kernel/out/<variant>/
```

The model selects the variant:

| Variant | Models | Flash |
|---|---|---|
| `v2` | h52ga, y21ga, y211ga, y291ga | 8 MB flash |
| `v1a` | y20ga, y25ga, y30qa | 16 MB flash |
| `v1b` | y501gc | 32 MB flash |

The variant name is accepted instead of the model (`bash build.sh v1a`).

The scripts can be run from any directory. `setup.sh --no-apt` skips the package installation.

Folders (all relative to this one, absolute paths also accepted):

| Variable | Default | Content |
|---|---|---|
| `WORK` | `src/` | `linux-4.9/` (kernel sources), `wifi/` (Wi-Fi driver sources) and `build-<variant>/` (build trees) |
| `TOOLCHAIN` | `toolchain-sunxi-musl/toolchain` | cross compiler |
| `DOWNLOAD` | `download/` | optional local archives, used instead of git |

To use other folders set the variables for both scripts, e.g. `WORK=/data/aw bash setup.sh` and `WORK=/data/aw bash build.sh y21ga`.

Offline setup: put in `download/` the archives `linux-4.9.tgz` (with `linux-4.9/` at the top, including `.git`, since the patches are applied with `git apply`), `toolchain-sunxi-musl.tgz` (with `toolchain-sunxi-musl/` at the top) and the Wi-Fi sources `rtl8189fs-jwrdegoede.tgz` and `atbm_60xx-openipc.tgz` (with `rtl8189fs-jwrdegoede/` and `atbm_60xx-openipc/` at the top). From an existing setup:

```
tar czf download/linux-4.9.tgz -C src linux-4.9
tar czf download/toolchain-sunxi-musl.tgz toolchain-sunxi-musl
tar czf download/rtl8189fs-jwrdegoede.tgz -C src/wifi rtl8189fs-jwrdegoede
tar czf download/atbm_60xx-openipc.tgz -C src/wifi atbm_60xx-openipc
```

Other build modes:

```
bash build.sh y20ga config        # .config only (saved to kernel/config/v1a.config)
bash build.sh y20ga kernel        # build only
bash build.sh y21ga all debug     # early console on UART0 -> kernel/out/v2-debug/
bash build.sh y291ga all ipv6     # IPv6 (ipv6.ko) -> kernel/out/v2-ipv6/
```

`debug` and `ipv6` can be used together (`kernel/out/v2-debug-ipv6/`).

The `.config` is `sun8iw19p1smp_defconfig` + `kernel/config/camera.fragment` + `kernel/config/<variant>.fragment` (+ `debug.fragment`, `ipv6.fragment`); each build has its own build tree (`src/build-<variant>[-debug][-ipv6]`). Only the base build saves its `.config` to `kernel/config/<variant>.config`.

With `ipv6`, IPv6 is built as a module, `ipv6.ko`, to load on the camera with `insmod` before the network is configured; the kernel itself grows too (the `v2` boot partition has about 20 KB left: `build.sh` warns if the `uImage` does not fit). IPv6 changes kernel structures (`struct net`, `struct sock`) while vermagic stays the same: on an `ipv6` kernel use only the modules of the same build (`kernel/out/<variant>-ipv6/modules/`, Wi-Fi included), never those of a build without `ipv6` or the stock ones, and vice versa.

## Output

In `kernel/out/<variant>/`: `uImage` (goes to mtd1 `boot`), `kernel_<model>` (the same uImage, named for the SD update), `zImage`, `Image`, `System.map` and all the built `.ko` modules.

In `kernel/out/<variant>/modules/`: the stock modules of the cameras that can be rebuilt from the sources, with the names they have on the camera (list in `kernel/config/<variant>.modules`)

Wi-Fi modules, also in `kernel/out/<variant>/modules/`:

| Module | Variant | Source |
|---|---|---|
| `8188fu.ko` | v1b | kernel tree (patch 0006), same version as the stock one |
| `8189fs.ko` | v1a, v2 | [jwrdegoede/rtl8189ES_linux](https://github.com/jwrdegoede/rtl8189ES_linux) v5.7.9 |
| `atbm603x_wifi_usb.ko` | v2 | [openipc/atbm_60xx](https://github.com/openipc/atbm_60xx) |

`8189fs` and `atbm603x_wifi_usb` are built by `wifi.sh`, called by `build.sh` (`WIFI=no bash build.sh <model>` skips them). The AltoBeam firmware is `firmware_usb.h`, taken from the stock `atbm603x_wifi_usb.ko` of the y291ga (Mar 12 2021, the newest; also used for the y211ga).

The warning `WARNING: still enabled -> CONFIG_CRYPTO_MANAGER` is expected (another crypto option selects it) and does not affect the result. The `Image` contains the absolute paths of the sources (BUG/WARN messages): with a different `WORK` some bytes change, the behaviour does not.

The version string is `Linux version 4.9.118 (roleo@debian) ... #20 PREEMPT Tue Dec 1 09:16:35 UTC 2026`; change it in `env.sh` (`KBUILD_BUILD_*`).

## Installing on the camera from the SD card

At every boot U-Boot looks for `/kernel_<model>` in the root of the SD card: if the image is valid and differs from the installed one, it writes it to mtd1 and reboots. The file is the `uImage` itself:

Example:
```
cp kernel/out/v2/kernel_y21ga /path/to/sd/
```

U-Boot silently ignores the file unless:
- the image name contains `Linux` (`build.sh` sets `ARM OpenWrt Linux-4.9.118`);
- the file fits in the `boot` partition (0x1d0000 = 1,900,544 bytes on the 8 MB cameras, 0x240000 on the 16 MB ones, 0x2a0000 on the y501gc);
- its data CRC differs from `kernel_ver` in the U-Boot environment (otherwise it prints "version same"). The CRC depends only on the zImage, so re-wrapping the same zImage does not trigger an update.

**Before installing**, save the original kernel (`/dev/mtd1`, or `/dev/mtdblock1`) and create the restore file. The dump is as long as the partition, while U-Boot wants the exact image length, so cut it using the size in the header:

```
size=$(( $(od -An -tu4 --endian=big -j12 -N4 mtd1.bin) + 64 ))
head -c $size mtd1.bin > kernel_<model>
mkimage -l kernel_<model>
```

## Contents

| File | Purpose |
|---|---|
| `env.sh` | paths, toolchain, version string, pinned revisions of sources and toolchain |
| `setup.sh` | prepares the machine |
| `clean.sh` | removes the build trees (`src/build*`) and the outputs (`kernel/out`); sources and toolchain are kept |
| `build.sh` | maps the model to the variant, applies the patches, creates the `.config`, builds, creates the `uImage` |
| `wifi.sh` | unpacks (`download/`) or clones (pinned commits) the Wi-Fi sources and builds the modules `8189fs` and `atbm603x_wifi_usb` |
| `firmware_usb.h` | AltoBeam firmware for `atbm603x_wifi_usb`, from the stock module of the y291ga |
| `kernel/config/camera.fragment` | differences from the defconfig common to all the variants (= `v2`) |
| `kernel/config/v2.fragment`, `v1a.fragment`, `v1b.fragment` | per-variant changes, applied after `camera.fragment` |
| `kernel/config/<variant>.modules` | stock modules to put in `out/<variant>/modules/`: name on the camera, built `.ko` and, optionally, the models the line applies to (the first matching line wins) |
| `kernel/config/debug.fragment` | additions for `debug` builds |
| `kernel/config/ipv6.fragment` | additions for `ipv6` builds (`CONFIG_IPV6=m`) |
| `kernel/patches/0001-...` | MMC request watchdog |
| `kernel/patches/0002-...` | SPI-NOR chip IDs used in the Yi cameras (`MTD_SPI_NOR_XM25QH256B_4K`) |
| `kernel/patches/0003-...` | sunxi GPT location on sun8iw19 (0x5c000 on 8 MB flashes, 0x7c000 on 16/32 MB) |
| `kernel/patches/0004-...` | audio codec changes of the stock kernels: ADC settle delay ("wait adc hw ready"), `DACDRC`/`ADCDRC`/`DACHPF`/`ADCHPF` controls |
| `kernel/patches/0005-...` | RTC `settime` sequence |
| `kernel/patches/0006-...` | build rules for `sp2305_mipi`, `sensor_power` and `rtl8188fu` (sources present but not built) |
| `kernel/patches/0007-...`, `0008-...`, `0009-...` | `sc2232_mipi`/`sp2305_mipi`, `sunxi_gpadc` and `sunxi_gmac` as in the stock modules |
| `kernel/patches/0010-...` | `gc2053_mipi_y291ga.ko`: the gc2053 driver as the `cam_sensor.ko` of the y291ga (1936x1096 window, wdr 2, mirror/flip controls) |
| `kernel/patches/0011-...` | `pid_list.ko` (`/dev/pid_list`: tells whether a process with a given name is running) |
| `kernel/patches/0012-...` | `ssp_ms41909.ko` (`/dev/ssp`: pan/tilt stepper motors) |
| `kernel/patches/0013-...` | `cpld_periph.ko` (`/dev/cpld_periph`: LEDs, IR-cut filter, IR LED, speaker, Wi-Fi power, reset button): `cpld_periph.ko` for the y291ga, `cpld_periph_y21ga.ko` for the y21ga and y211ga (white LED on another GPIO) |
| `kernel/patches/0014-...` | `sp2305_mipi_y211ga.ko`: the sp2305 driver as the `cam_sensor.ko` of the y211ga (frame length extended with the exposure, black level from gain/sensor tables, 1971x2029 timing, gain up to 23x) |
| `kernel/patches/0015-...` | with `ipv6` (`CONFIG_IPV6=m`): `exthdrs_core`, `ip6_checksum` and `ip6_icmp` built into the kernel as in mainline (the vendor tree puts them in `ipv6.ko` and the kernel does not link); no change without IPv6 |
| `kernel/config/<variant>.config` | resulting `.config` (regenerated by `build.sh <model> config`/`all`) |

Sources: [lindenis-v833-lichee-linux-4.9](https://github.com/lindenis-org/lindenis-v833-lichee-linux-4.9). Toolchain: OpenWrt/Linaro GCC 6.4.1 from [lindenis-v833-prebuilt](https://github.com/lindenis-org/lindenis-v833-prebuilt).

## Compatibility

Tested on the following models (variant `v2`):
- y20ga
- y21ga
- y211ga
- y291ga

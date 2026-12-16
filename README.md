# Kernel build for the Yi cameras (Allwinner V831)

Linux 4.9.118 kernel compatible with the stock kernel of the Yi cameras based on the V831 SoC (sun8iw19p1).

## Requirements

- **x86_64** Linux (Debian/Ubuntu; tested on Debian 13). The prebuilt toolchain does not run on ARM.
- About 1.5 GB of free space (sources, toolchain and build tree).
- Internet access to GitHub for `setup.sh` (kernel and Wi-Fi sources, toolchain), unless the archives are in `download/`.

## Usage

```
bash setup.sh            # packages (sudo apt), sources in src/, toolchain in toolchain-sunxi-musl/
bash build.sh <model>    # config + build -> kernel/out/<variant>/<model>/
```

The model selects the variant:

| Variant | Models | Flash |
|---|---|---|
| `v2` | h30ga, h51ga, h52ga, h60ga, r30gb, r40ga, y21ga, y211ba, y211ga, y213ga, y28ga, y29ga, y291ga, y623 | 8 MB flash |
| `v2m` | r35gb r37gb | 8 MB flash; `v2` with mac80211 built in and the SPI NOR ids of their stock kernels |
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
bash build.sh y21ga all debug     # early console on UART0 -> kernel/out/v2-debug/y21ga/
bash build.sh y291ga all ipv6     # IPv6 (ipv6.ko) -> kernel/out/v2-ipv6/y291ga/
```

`debug` and `ipv6` can be used together (`kernel/out/v2-debug-ipv6/<model>/`).

The `.config` is `sun8iw19p1smp_defconfig` + `kernel/config/camera.fragment` + `kernel/config/<variant>.fragment` (`v2m`: `v2.fragment`, then `v2m.fragment`) (+ `debug.fragment`, `ipv6.fragment`); each build has its own build tree (`src/build-<variant>[-debug][-ipv6]`). Only the base build saves its `.config` to `kernel/config/<variant>.config`.

With `ipv6`, IPv6 is built as a module, `ipv6.ko`, to load on the camera with `insmod` before the network is configured; the kernel itself grows too (the `v2` boot partition has about 20 KB left: `build.sh` warns if the `uImage` does not fit). IPv6 changes kernel structures (`struct net`, `struct sock`) while vermagic stays the same: on an `ipv6` kernel use only the modules of the same build (`kernel/out/<variant>-ipv6/<model>/modules/`, Wi-Fi included), never those of a build without `ipv6` or the stock ones, and vice versa.

## Output

Models of the same variant share the kernel and the built modules: they go in `kernel/out/<variant>/`, replaced at each build. What changes between models goes in `kernel/out/<variant>/<model>/` (`generic` when `build.sh` is given only the variant, e.g. `bash build.sh v2`); a build replaces only the folder of its model, so the folders of several models of the same variant stay side by side.

In `kernel/out/<variant>/`: `uImage` (goes to mtd1 `boot`), `zImage`, `Image`, `System.map` and all the `.ko` modules built, with their build names (e.g. `cpld_periph_y623.ko`, `gc3003_mipi_r37gb.ko`). The modules are not to be copied to a camera as they are: the ones for a camera are in its `modules/`.

In `kernel/out/<variant>/<model>/`: `kernel_<model>` (the `uImage`, named for the SD update of that model).

In `kernel/out/<variant>/<model>/modules/`: the stock modules of the cameras that can be rebuilt from the sources, with the names they have on the camera (list in `kernel/config/<variant>.modules`)

Wi-Fi modules, also in `kernel/out/<variant>/<model>/modules/`:

| Module | Variant | Source |
|---|---|---|
| `8188fu.ko` | v1b, v2 (r30gb and r40ga only) | kernel tree (patch 0006), same version as the stock one |
| `8189fs.ko` | v1a, v2 | [jwrdegoede/rtl8189ES_linux](https://github.com/jwrdegoede/rtl8189ES_linux) v5.7.9 |
| `atbm603x_wifi_usb.ko` | v2 | [openipc/atbm_60xx](https://github.com/openipc/atbm_60xx) |
| `experimental/ssv6155.ko` + `ssv6x5x-sw.bin` | v2m | [fack188/ssv6x5x](https://github.com/fack188/ssv6x5x), experimental (see below) |

`8189fs` and `atbm603x_wifi_usb` are built by `wifi.sh`, called by `build.sh`.

`v2m` (r35gb, r37gb): the Wi-Fi of the r35gb and r37gb is `ssv6155.ko` (iComm SSV6155, USB). The stock one (`/backup/ko/ssv6155.ko`) needs mac80211 in the kernel, which `v2m` has (its exports are the same as those of the stock kernel), and it is the one to use. `modules/experimental/ssv6155.ko` is built from the only public source of the driver, iComm ssv6x5x SMAC 1807 (2018), while the stock one is SMAC 19Q3 (2021): 437 of its 561 functions, without the later additions (hardware scan, flow control, HCI trigger, RF table updates, EDCCA); most keys of the stock `ssv6155-wifi.cfg` are ignored (one "Unsupported command" line each; `wifi.sh` removes the `WARN_ON` that followed it). It has the module parameters of the stock one (`stacfgpath`, `cfgfirmwarepath`, `ssv_initmac`, ...), but loads its firmware from a file, `ssv6x5x-sw.bin`, by default from `/home/base/firmware/ssv6155_jixian/` (the stock module has it built in). Not tried on a camera: test it by hand, with a way back that does not need the Wi-Fi. The `v2m` boot partition is 0x1f0000 bytes (the `uImage` leaves about 12 KB).

The warning `WARNING: still enabled -> CONFIG_CRYPTO_MANAGER` is expected (another crypto option selects it) and does not affect the result. The `Image` contains the absolute paths of the sources (BUG/WARN messages): with a different `WORK` some bytes change, the behaviour does not.

The version string is `Linux version 4.9.118 (roleo@debian) ... #20 PREEMPT Tue Dec 1 09:16:35 UTC 2026`; change it in `env.sh` (`KBUILD_BUILD_*`).

## Installing on the camera from the SD card

At every boot U-Boot looks for `/kernel_<model>` in the root of the SD card: if the image is valid and differs from the installed one, it writes it to mtd1 and reboots. The file is the `uImage` itself:

Example:
```
cp kernel/out/v2/y21ga/kernel_y21ga /path/to/sd/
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
| `wifi.sh` | unpacks (`download/`) or clones (pinned commits) the Wi-Fi sources and builds the modules `8189fs` and `atbm603x_wifi_usb` (v2, v1a), `experimental/ssv6155` (v2m) |
| `firmware_usb.h` | AltoBeam firmware for `atbm603x_wifi_usb` |
| `kernel/config/camera.fragment` | differences from the defconfig common to all the variants (= `v2`) |
| `kernel/config/v2.fragment`, `v1a.fragment`, `v1b.fragment` | per-variant changes, applied after `camera.fragment` |
| `kernel/config/v2m.fragment` | r35gb, r37gb: mac80211 and the ciphers it selects built in, the SPI NOR ids of patch 0024; applied after `v2.fragment` |
| `kernel/config/<variant>.modules` (`v2m`: `v2.modules`) | stock modules to put in `out/<variant>/<model>/modules/`: name on the camera, built `.ko` and, optionally, the models the line applies to (the first matching line wins) |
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
| `kernel/patches/0016-...` | `gc2053_mipi_h30ga.ko`: the gc2053 driver as the `cam_sensor.ko` of the h30ga (the y291ga build without the frame length update, 1125 lines, no WDR) |
| `kernel/patches/0017-...` | `ssp_ms41909_h30ga.ko`: the pan/tilt motor driver of the h30ga (pan always on the AB motor, ranges 4100 x 1250 steps); `hw` parameter mode 0664 as in all the stock modules |
| `kernel/patches/0018-...` | `ssp_ms41909_h52ga.ko`: the older pan/tilt motor driver of the h52ga and h51ga (run time in ms, speeds from the step ratio, speed 10 set by ioctl 5) |
| `kernel/patches/0019-...` | `cpld_periph_h52ga.ko`, `cpld_periph_h51ga.ko`: the older peripheral drivers of the h52ga and h51ga (white LED on GPIO 255; the h51ga one without the white LED level) |
| `kernel/patches/0020-...` | One module name per camera where a camera has the same code as another: `gc2053_mipi_h51ga.ko`, `gc2053_mipi_h52ga.ko`, `ssp_ms41909_h51ga.ko`, `cpld_periph_h30ga.ko`, `cpld_periph_y211ga.ko` (the cpld ones with the build date of their stock module) |
| `kernel/patches/0021-...` | The h60ga modules: `sc3335_mipi_h60ga.ko` (new driver for its SmartSens SC3335 sensor, 2304x1296 at 20 fps), `ssp_ms41909_h60ga.ko` (the h52ga motor driver with the end of the run checked before each step), `cpld_periph_h60ga.ko` (ioctl 48 reads GPIO 166) |
| `kernel/patches/0022-...` | The r30gb modules: `sc2231_mipi_r30gb.ko` (new driver for its SmartSens SC2231 sensor, 1920x1080 at 20 fps), `ssp_ms41909_r30gb.ko` (the h52ga motor driver with the hw[8] motor choice and the y21ga ranges), `cpld_periph_r30gb.ko` (h51ga version with active-high LEDs, Wi-Fi enable on GPIO 197) |
| `kernel/patches/0023-...` | The r35gb modules: `gc2053_mipi_r35gb.ko` and `ssp_ms41909_r35gb.ko` (the y291ga code), `cpld_periph_r35gb.ko` (y21ga version with the LEDs and GPIOs of the r30gb) |
| `kernel/patches/0024-...` | SPI NOR ids of the r35gb/r37gb stock kernels (nm25q64, xm25qh64c_fy, XT25F64F, JY25VQ64), behind `CONFIG_MTD_SPI_NOR_YI_V2M_IDS` (set by `v2m.fragment` only) |
| `kernel/patches/0025-...` | The r37gb modules: `gc3003_mipi_r37gb.ko` (new GC3003 driver, built from the stock module), `ssp_ms41909_r37gb.ko` (the y291ga code), `cpld_periph_r37gb.ko` (the r35gb version with ioctl 48 on GPIO 166) |
| `kernel/patches/0026-...` | The r40ga modules: `f37_mipi_r40ga.ko` (new SOI F37 driver, built from the stock module), `ssp_ms41909_r40ga.ko` (the y291ga code with a 1250-step tilt range and the 2:1 ratio by default), `cpld_periph_r40ga.ko` (y21ga version with active-high LEDs on GPIO 255, Wi-Fi enable on GPIO 195, white LED on GPIO 237) |
| `kernel/patches/0027-...` | The y211ba modules, with the code of others under their own names: `sp2305_mipi_y211ba.ko` (the y211ga sensor driver), `ssp_ms41909_y211ba.ko` (the y291ga code), `cpld_periph_y211ba.ko` (the y21ga version with the y211ba build date) |
| `kernel/patches/0028-...` | The y213ga modules, as for the y211ba: `sp2305_mipi_y213ga.ko` (the y211ga sensor driver), `ssp_ms41909_y213ga.ko` (the y291ga code), `cpld_periph_y213ga.ko` (the y21ga version with the y213ga build date) |
| `kernel/patches/0029-...` | The y28ga, y29ga and y623 modules: `sp2305_mipi_y28ga.ko` (the y21ga sensor driver), `sp2305_mipi_y29ga.ko` (the y211ga one), `gc3003_mipi_y623.ko` (the r37gb GC3003 driver, debug line numbers of the y623), `ssp_ms41909_y28ga.ko` (the r30gb code), `ssp_ms41909_y29ga.ko` (the y291ga code), `cpld_periph_y28ga.ko` (h52ga version with ioctl 48 and the y21ga IR-cut direction), `cpld_periph_y29ga.ko` (y21ga version), `cpld_periph_y623.ko` (y21ga version with ioctl 48). The y623 has no `ssp_ms41909.ko` |
| `kernel/patches/0030-...` | The base versions under a name per camera too, the same code: `cpld_periph_y291ga.ko`, `ssp_ms41909_y21ga/_y211ga/_y291ga.ko`, `sp2305_mipi_y21ga.ko`; for the v1 cameras `gc2053_mipi_`, `sc2232_mipi_`, `sp2305_mipi_` + `y20ga`, `y25ga`, `y30qa`, `y501gc` |
| `kernel/patches/0031-...` | `sun8i_npu_bsp.ko` (`/dev/npu`): driver of the V831 NPU (NNA, NVDLA nv_small), a port to the 4.9 kernel of the mainline driver of k0tletki/y623-mainline. Used by `avd` of the firmware for the person/animal/vehicle detection: it loads it from `yi-hack/lib/modules/npu`. Listed in `v2.modules` only |
| `kernel/config/<variant>.config` | resulting `.config` (regenerated by `build.sh <model> config`/`all`) |

Sources: [lindenis-v833-lichee-linux-4.9](https://github.com/lindenis-org/lindenis-v833-lichee-linux-4.9). Toolchain: OpenWrt/Linaro GCC 6.4.1 from [lindenis-v833-prebuilt](https://github.com/lindenis-org/lindenis-v833-prebuilt).

## Compatibility

Tested on the following models (variant `v2`):
- y20ga
- y21ga
- y211ga
- y291ga

#!/bin/bash
# Wi-Fi modules of the Yi cameras from public sources (the lindenis tree has an older rtl8189fs
# and no AltoBeam driver). Called by build.sh after the kernel step; can be run on its own.
# Usage: wifi.sh fetch                      unpack download/<name>.tgz, else clone the pinned
#                                           sources, into $WORK/wifi
#        wifi.sh <variant>                  build into out/<variant>/modules (fetches if needed)
#   8189fs.ko            (v1a, v2)  jwrdegoede/rtl8189ES_linux v5.7.9 (stock: v5.7.8)
#   atbm603x_wifi_usb.ko (v2)       openipc/atbm_60xx with firmware_usb.h of this folder: the
#       firmware of the stock module of the y291ga (Mar 12 2021, the newest: also for the
#       y211ga, whose stock driver and firmware are older)
#   8188fu.ko (v1b) is in the kernel tree (patch 0006): nothing to do here.
set -eo pipefail
. "$(dirname "$0")/env.sh"

R8189_URL=https://github.com/jwrdegoede/rtl8189ES_linux
R8189_REV=13bbdbc750bfaa37ff47dff063edcc857fad0584      # branch rtl8189fs, v5.7.9_35795.20191128
ATBM_URL=https://github.com/openipc/atbm_60xx
ATBM_REV=960ef312b5253b2e51902698e50a604a0e170011       # DRIVER_VER 20811
WSRC="$WORK/wifi"
R8189="rtl8189fs-jwrdegoede"
ATBM="atbm_60xx-openipc"
R8189_SRC="$WSRC/$R8189"
ATBM_SRC="$WSRC/$ATBM"

fetch_one() {   # <url> <rev> <dir> <archive name>: download/<archive name>.tgz if present, else git
    if [ -f "$DOWNLOAD/$4.tgz" ]; then
        tar zxvf "$DOWNLOAD/$4.tgz" -C "$WSRC"
    else
        if [ -d "$3/.git" ] && [ "$(git -C "$3" rev-parse HEAD)" = "$2" ]; then return; fi
        rm -rf "$3"; git init -q "$3"
        git -C "$3" remote add origin "$1"
        git -C "$3" fetch -q --depth 1 origin "$2"
        git -C "$3" checkout -q FETCH_HEAD
        echo "wifi sources: $3 @ $2"
    fi
}
fetch() {
    mkdir -p "$WSRC"
    fetch_one "$R8189_URL" "$R8189_REV" "$R8189_SRC" "$R8189"
    fetch_one "$ATBM_URL" "$ATBM_REV" "$ATBM_SRC" "$ATBM"
}

VAR=${1:-}
case "$VAR" in
    fetch) fetch; exit 0 ;;
    v2|v1a|v1b|v2-debug|v1a-debug|v1b-debug|v2-ipv6|v1a-ipv6|v1b-ipv6|v2-debug-ipv6|v1a-debug-ipv6|v1b-debug-ipv6) ;;
    *) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
KOUT="$WORK/build-$VAR"
OUT="$KPROJ/out/$VAR/modules"
B="$WORK/build-$VAR-wifi"
test -f "$KOUT/Module.symvers" || { echo "ERROR: build the kernel first ($KOUT)"; exit 1; }
case "$VAR" in v1b*) exit 0 ;; esac
fetch
mkdir -p "$OUT" "$B"

kmake() {   # <module dir> <log name> [make args]: external module against the variant build tree
    local d=$1 log=$2; shift 2
    if ! make -C "$KSRC" O="$KOUT" M="$d" "$@" modules >"$B/$log.log" 2>&1; then
        grep -E "error|Error" "$B/$log.log" | head -20; echo "ERROR: $log failed, see $B/$log.log"; exit 1
    fi
}

# --- rtl8189fs: build options of the lindenis rtl8189fs Makefile (the Allwinner settings of the
# stock 8189fs.ko), minus the features the stock module does not have
d="$B/8189fs"; rm -rf "$d"; cp -r "$R8189_SRC" "$d"; rm -rf "$d/.git"
set_opt() {
    sed -i -E "s/^($1) *= *[a-z0-9x]+/\1 = $2/" "$d/Makefile"
    grep -qE "^$1 = $2" "$d/Makefile" || { echo "ERROR: 8189fs option $1 not found"; exit 1; }
}
set_opt CONFIG_PLATFORM_I386_PC n
set_opt CONFIG_PLATFORM_ARM_SUNxI y
set_opt CONFIG_RTW_DEBUG n
set_opt CONFIG_PROC_DEBUG n
set_opt CONFIG_RTW_GRO y
set_opt CONFIG_RTW_NAPI y
set_opt CONFIG_RTW_WIFI_HAL n
set_opt CONFIG_WOWLAN n
set_opt CONFIG_GPIO_WAKEUP n
sed -i 's/^ccflags-y += -DCONFIG_CONCURRENT_MODE$/# &/' "$d/Makefile"                 # no virtual interfaces
sed -i -E 's@^#define CONFIG_P2P$@/* #define CONFIG_P2P */@' "$d/include/autoconf.h"  # no P2P
# EXTRA_CFLAGS += $(ccflags-y) loops with the ccflags-y += $(EXTRA_CFLAGS) of the 4.9 Makefile.lib
sed -i 's/^EXTRA_CFLAGS += \$(ccflags-y)$/# &/' "$d/Makefile"
kmake "$d" 8189fs CONFIG_RTL8189FS=m
cp "$d/8189fs.ko" "$OUT/8189fs.ko"
echo "wifi: 8189fs.ko (rtl8189fs v5.7.9)"

# --- AltoBeam ATBM603x USB, module named as the stock one of the y211ga/y291ga
case "$VAR" in v2*) ;; *) exit 0 ;; esac
d="$B/atbm"; rm -rf "$d"; mkdir -p "$d"
(cd "$ATBM_SRC" && tar cf - --exclude=.git --exclude=atbm606x --exclude=atbm603x_comb .) | (cd "$d" && tar xf -)
unset_c() { sed -i "/^$1=/d" "$d/.config"; echo "# $1 is not set" >> "$d/.config"; }
set_c() { sed -i "/^${1%%=*}=/d; /^# ${1%%=*} is not set/d" "$d/.config"; echo "$1" >> "$d/.config"; }
unset_c CONFIG_ATBM_SDIO_BUS
set_c CONFIG_ATBM_USB_BUS=y
unset_c CONFIG_ATBM_SDIO_MMCx
set_c 'CONFIG_ATBM_MODULE_NAME="atbm603x_wifi_usb"'
set_c CONFIG_ATBM_USB_VID=0x007a
set_c CONFIG_ATBM_USB_PID=0x8888
for o in CONFIG_ATBM_FUNC_MODULE_FS CONFIG_ATBM_FUNC_DEV_CTRL_API CONFIG_ATBM_FUNC_SW_ENC \
         CONFIG_ATBM_SUPPORT_BRIDGE CONFIG_ATBM_FUNC_PRIVE_IE CONFIG_ATBM_FUNC_P2P_ENABLE \
         CONFIG_ATBM_APOLLO_WAPI_SUPPORT; do unset_c $o; done
cp -f "$(dirname "$0")/firmware_usb.h" "$d/hal_apollo/firmware_usb.h"
kmake "$d" atbm
cp "$(find "$d" -name atbm603x_wifi_usb.ko -print -quit)" "$OUT/atbm603x_wifi_usb.ko"
echo "wifi: atbm603x_wifi_usb.ko (firmware_usb.h)"

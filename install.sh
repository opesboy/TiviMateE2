#!/bin/sh
# TiviMateE2 Installer - Version 1.0.50-r159 (Python 3 + Python 2.7)
VERSION='1.0.50-r159'
BASE='https://raw.githubusercontent.com/opesboy/TiviMateE2/main'
IPK='enigma2-plugin-extensions-tivimatee2_1.0.50_all.ipk'
DEB='enigma2-plugin-extensions-tivimatee2_1.0.50_all.deb'
PKG_NAME='enigma2-plugin-extensions-tivimatee2'
SHA256_IPK='d1c68caabe49b523cb2fc187d0a397e86fd1777f6baaa9ca8469bf45fd8d36e6'
SHA256_DEB='d1c68caabe49b523cb2fc187d0a397e86fd1777f6baaa9ca8469bf45fd8d36e6'
NEED_KB=60000
UPGRADE_NEED_KB=30000

ok() { echo "[ OK ] $*"; }
info() { echo "[ .. ] $*"; }
fail() { echo "[FAIL] $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || fail 'Run as root'

cat <<'BANNER'
 _______  ___   __   __  ___   __   __  _______  _______  _______
|       ||   | |  | |  ||   | |  |_|  ||   _   ||       ||       |
|_     _||   | |  |_|  ||   | |       ||  |_|  ||_     _||    ___|
  |   |  |   | |       ||   | |       ||       |  |   |  |   |___
  |   |  |   | |       ||   | |       ||       |  |   |  |    ___|
  |   |  |   | |     | |   | | ||_|| ||   _   |  |   |  |   |___
  |___|  |___| |___|___| |___| |_|   |_||__| |__| |___|  |_______|
                    TiviMate E2 - online installer
                         Version 1.0.50-r159
----------------------------------------------------------------
BANNER

IMAGE=''
if [ -f /etc/image-version ]; then
    D=$(grep -i '^distro=' /etc/image-version | head -n1 | cut -d= -f2)
    V=$(grep -iE '^(imageversion|version)=' /etc/image-version | head -n1 | cut -d= -f2)
    [ -n "$D" ] && IMAGE="$D $V"
fi

[ -z "$IMAGE" ] && [ -f /etc/vtiversion.info ] && IMAGE="VTi $(head -n1 /etc/vtiversion.info)"
[ -z "$IMAGE" ] && IMAGE='Enigma2'

PY=''
for p in python3 python2.7 python python2; do
    if command -v "$p" >/dev/null 2>&1 && "$p" -c 'import sys,hashlib; sys.exit(0 if sys.version_info[0]==3 or sys.version_info[:2]==(2,7) else 1)' 2>/dev/null; then
        PY=$p
        break
    fi
done

[ -n "$PY" ] || fail 'Python 2.7 or 3 required'

ok "Image: $IMAGE"
ok "Python: $($PY -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
info "Latest version: $VERSION"

if command -v dpkg >/dev/null 2>&1; then
    MGR=dpkg
    F="$DEB"
    SHA256="$SHA256_DEB"
    CUR=$(dpkg-query -W -f='${Version}' "$PKG_NAME" 2>/dev/null)
    STATUS=$(dpkg-query -W -f='${Status}' "$PKG_NAME" 2>/dev/null)
    [ "$STATUS" = 'install ok installed' ] || CUR=''
elif command -v opkg >/dev/null 2>&1; then
    MGR=opkg
    F="$IPK"
    SHA256="$SHA256_IPK"
    CUR=$(opkg status "$PKG_NAME" 2>/dev/null | awk '/^Version:/ {v=$2} /^Status: .* installed$/ {installed=1} END {if(installed) print v}')
else
    fail 'No supported package manager found'
fi

if [ -n "$CUR" ]; then
    info "Installed version: $CUR"
    NEED_KB=$UPGRADE_NEED_KB
else
    info 'Installed version: none'
fi

free_kb() {
    df -k "$1" 2>/dev/null | awk 'NR>1 {v=$(NF-2)} END {print v+0}'
}

TMPDIR=''
for d in /tmp /var/volatile/tmp /media/hdd /media/usb; do
    [ -d "$d" ] && [ -w "$d" ] || continue
    if [ "$(free_kb "$d")" -ge 25000 ]; then
        TMPDIR="$d"
        break
    fi
done

[ -n "$TMPDIR" ] || fail 'Not enough free space to download the package'

FLASH=$(free_kb /usr)
info "Free space: download area $(free_kb "$TMPDIR") kB, receiver flash $FLASH kB"

[ "$FLASH" -ge "$NEED_KB" ] || fail "Receiver flash needs at least $NEED_KB kB free"

WORK=$(mktemp -d "$TMPDIR/tivimatee2.XXXXXX") || fail 'Cannot create temporary directory'

trap 'rm -rf "$WORK"' 0
trap 'exit 1' HUP INT TERM

P="$WORK/$F"

info 'Downloading the package ...'

wget -q -O "$P" "$BASE/$F" 2>/dev/null || curl -fLsS -o "$P" "$BASE/$F" || fail 'Download failed - check internet and TLS certificates'

[ -s "$P" ] || fail 'Downloaded file is empty'

ok "Downloaded $(( $(wc -c < "$P") / 1024 )) kB"

"$PY" - "$P" "$SHA256" <<'PY'
import sys, hashlib
h=hashlib.sha256()
with open(sys.argv[1], 'rb') as f:
    for block in iter(lambda: f.read(131072), b''):
        h.update(block)
sys.exit(0 if h.hexdigest()==sys.argv[2] else 1)
PY

[ "$?" = 0 ] || fail 'Checksum error - file is damaged, try again'

ok 'Checksum verified'
info "Installing TiviMate $VERSION ..."

if [ "$MGR" = dpkg ]; then
    dpkg -i --force-overwrite "$P" || fail 'Install failed'
    INSTALLED=$(dpkg-query -W -f='${Version}|${Status}' "$PKG_NAME" 2>/dev/null)
    [ "$INSTALLED" = "$VERSION|install ok installed" ] || fail 'Package configuration incomplete'
else
    opkg install --force-reinstall --force-overwrite "$P" || fail 'Install failed'
    INSTALLED=$(opkg status "$PKG_NAME" 2>/dev/null | awk '/^Version:/ {v=$2} /^Status: .* installed$/ {installed=1} END {if(installed) print v}')
    [ "$INSTALLED" = "$VERSION" ] || fail 'Package configuration incomplete'
fi

EXT=/usr/lib/enigma2/python/Plugins/Extensions

[ -d "$EXT/TiviMateE2" ] || [ -d "$EXT/TiviMateE2Py27" ] || fail 'Plugin files not found'

ok "TiviMate $VERSION installed"
info 'Restart Enigma2 GUI manually.'

exit 0

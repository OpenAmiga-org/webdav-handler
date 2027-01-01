#!/bin/bash
# Puts the release together and packs it: dist/WebDAVHandler.lha
#
# Off the main branch everything is a beta: the builds must be beta builds
# (tools/build_os4.sh marks them), the archive is dist/WebDAVHandler_beta.lha,
# the readme says BETA, and betas never go to OS4Depot.
#
#   tools/make_lha.sh      (after tools/build_os4.sh)
#
# Layout:
#   WebDAVHandler/                 drawer (+ icon)
#     Install                         Installation Utility script
#     WebDAVHandler.guide          documentation
#     LICENSE.txt, Third-party.txt
#     L/webdav-handler
#     Prefs/wdvprefs                  prefs program (the server list)
#     Prefs/Env-Archive/Sys/def_WDV.info   icon of the WDV: volume (Install
#                                     copies it to ENVARC:Sys and ENV:Sys)
#     Devs/DOSDrivers/WDV             DOSDriver
#   WebDAVHandler.readme           OS4Depot readme
#
# The LHA and the readme are also copied to $RELEASES (default: the shared
# folder's releases/), when that folder exists.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LHA="${LHA:-$HOME/linux_archivers/lha/lha}"
RELEASES="${RELEASES:-/media/sf_claude_folder/releases}"
STAGE="$ROOT/build/stage"
BRANCH=$(git -C "$ROOT" branch --show-current)
BETA=""
if [ "$BRANCH" != main ]; then
	BETA=_beta
fi
OUT="$ROOT/dist/WebDAVHandler$BETA.lha"
LIC="$ROOT/build/deps/licenses"
VH="$ROOT/src/os4/version.h"

ver=$(sed -n 's/^#define WDV_VERSION  *\([0-9]*\)/\1/p' "$VH").$(sed -n 's/^#define WDV_REVISION \([0-9]*\)/\1/p' "$VH")
amigadate=$(sed -n 's/^#define WDV_DATE *"\(.*\)"/\1/p' "$VH")
isodate=$(date +%d.%m.%Y)   # the readme date, DD.MM.YYYY
bin="$ROOT/build/os4/webdav-handler"
prefs="$ROOT/build/os4/wdvprefs"

for f in webdav-handler wdvprefs; do
	verstr=$(LC_ALL=C grep -a -o -m1 "\$VER: $f $ver ([[:print:]]*" "$ROOT/build/os4/$f" || true)
	if [ -z "$verstr" ]; then
		echo "build/os4/$f is not version $ver; run tools/build_os4.sh" >&2
		exit 1
	fi
	case "$verstr" in
	*") beta") isbeta=_beta ;;
	*) isbeta="" ;;
	esac
	if [ "$isbeta" != "$BETA" ]; then
		echo "build/os4/$f (\"$verstr\") does not fit branch $BRANCH; run tools/build_os4.sh" >&2
		exit 1
	fi
done

# every release says what changed: the readme and the guide need an entry
# for this version
if ! grep -q "^### $ver[ (]" "$ROOT/package/WebDAVHandler.readme"; then
	echo "package/WebDAVHandler.readme has no History entry \"### $ver (...)\"" >&2
	exit 1
fi
if ! grep -q "^@{b}$ver[ (]" "$ROOT/package/WebDAVHandler/WebDAVHandler.guide"; then
	echo "WebDAVHandler.guide has no History entry for $ver" >&2
	exit 1
fi

# the documents and the Install script name the clib4 the build needs
clib4=$(cat "$ROOT/build/os4/CLIB4_VERSION")
if ! grep -q "^requirements: clib4.library $clib4," "$ROOT/package/WebDAVHandler.readme" ||
   ! grep -q "^- clib4.library $clib4 or newer" "$ROOT/package/WebDAVHandler.readme" ||
   ! grep -q "clib4.library $clib4 or newer" "$ROOT/package/WebDAVHandler/WebDAVHandler.guide" ||
   ! grep -q "\"clib4.library\" ${clib4%.*} ${clib4#*.} " "$ROOT/package/WebDAVHandler/Install"; then
	echo "the build needs clib4.library $clib4; the readme, the guide or Install says otherwise" >&2
	exit 1
fi

# README.md's Changelog comes from the readme's History
python3 -I "$ROOT/tools/update_readme.py"

rm -rf "$STAGE"
D="$STAGE/WebDAVHandler"
mkdir -p "$D/L" "$D/Prefs/Env-Archive/Sys" "$D/Devs/DOSDrivers" "$ROOT/dist"

cp "$bin" "$D/L/webdav-handler"
cp "$prefs" "$D/Prefs/wdvprefs"
cp "$ROOT/package/WebDAVHandler/Install" "$D/"
cp "$ROOT/package/WebDAVHandler/Devs/DOSDrivers/WDV" "$D/Devs/DOSDrivers/"
sed -e "s/^@\$VER: WebDAVHandler.guide [0-9.]* ([0-9.]*)/@\$VER: WebDAVHandler.guide $ver ($amigadate)/" \
	"$ROOT/package/WebDAVHandler/WebDAVHandler.guide" > "$D/WebDAVHandler.guide"
cp "$ROOT/UNLICENSE" "$D/LICENSE.txt"
# the archive copy in ISO-8859-1 (OS4Depot and Amiga programs)
if [ -n "$BETA" ]; then
	sed -e "s/@VERSION@/$ver beta/" -e "s/@DATE@/$isodate/" \
		-e "s/^\(description: .*\)$/\1 - BETA/" \
		-e "0,/^hend:$/s//hend:\n\nTHIS IS A BETA (branch $BRANCH). Do not upload it to OS4Depot.\n/" \
		"$ROOT/package/WebDAVHandler.readme"
else
	sed -e "s/@VERSION@/$ver/" -e "s/@DATE@/$isodate/" "$ROOT/package/WebDAVHandler.readme"
fi | iconv -f UTF-8 -t ISO-8859-1 > "$STAGE/WebDAVHandler.readme"

{
	echo "webdav-handler is public domain (LICENSE.txt). The handler binary"
	echo "contains code from the following libraries, which are distributed under"
	echo "their own licences, reproduced here."
	echo
	echo "======================================================================"
	echo "libcurl $(sed -n 's/#define LIBCURL_VERSION "\(.*\)"/\1/p' "$ROOT/build/deps/curl-amissl/include/curl/curlver.h") - https://curl.se/"
	echo "======================================================================"
	cat "$ROOT/build/deps/curl-8.21.0/COPYING"
	echo
	echo "======================================================================"
	echo "Expat - https://libexpat.github.io/"
	echo "======================================================================"
	cat "$LIC/expat-COPYING"
	echo
	echo "======================================================================"
	echo "zlib - https://zlib.net/"
	echo "======================================================================"
	cat "$LIC/zlib-license.txt"
	echo
	echo "======================================================================"
	echo "clib4 (C library, linked parts and clib4.library) - https://github.com/AmigaLabs/clib4"
	echo "======================================================================"
	cat "$LIC/clib4-LICENSE"
	echo
	echo "======================================================================"
	echo "AmiSSL link library (libamisslstubs) - https://github.com/jens-maus/amissl"
	echo "Licensed under the Apache License, Version 2.0:"
	echo "======================================================================"
	cat "$LIC/apache-2.0.txt"
} > "$D/Third-party.txt"

# icons made by icon.library itself, see package/icons/README.md
I="$ROOT/package/icons"
cp "$I/WebDAVHandler.info" "$STAGE/"
for f in Install WebDAVHandler.guide LICENSE.txt Third-party.txt L Prefs Devs; do
	cp "$I/$f.info" "$D/$f.info"
done
cp "$I/Devs_DOSDrivers.info" "$D/Devs/DOSDrivers.info"
cp "$I/Devs_DOSDrivers_WDV.info" "$D/Devs/DOSDrivers/WDV.info"
cp "$I/Prefs_wdvprefs.info" "$D/Prefs/wdvprefs.info"
cp "$I/def_WDV.info" "$D/Prefs/Env-Archive/Sys/def_WDV.info"

rm -f "$OUT"
(cd "$STAGE" && "$LHA" aq2o5 "$OUT" WebDAVHandler.info WebDAVHandler.readme WebDAVHandler)
"$LHA" l "$OUT" | tail -n +1
echo "version $ver -> $OUT"
if [ -d "$RELEASES" ]; then
	cp -p "$OUT" "$RELEASES/"
	cp -p "$STAGE/WebDAVHandler.readme" "$RELEASES/WebDAVHandler$BETA.readme"
	echo "copied LHA and readme to $RELEASES"
else
	echo "note: $RELEASES not found, nothing copied" >&2
fi

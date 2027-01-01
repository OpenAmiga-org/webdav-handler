#!/bin/bash
# Cross-compiles the AmigaOS 4 parts in the walkero/amigagccondocker image.
#
#   tools/build_os4.sh            handler   -> build/os4/webdav-handler
#                                 and prefs -> build/os4/wdvprefs
#   tools/build_os4.sh curltest   test tool -> build/os4/curltest
#
# Every handler build raises WDV_REVISION in src/os4/version.h and sets
# today's date. Builds off the main branch are betas: " beta" after the
# version string.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${OS4_IMAGE:-walkero/amigagccondocker:os4-gcc15-3.7.0}"
WHAT="${1:-handler}"
VH="$ROOT/src/os4/version.h"

if [ "$WHAT" = handler ] && [ "${WDV_NO_BUMP:-}" = "" ]; then
	rev=$(sed -n 's/^#define WDV_REVISION \([0-9]*\)/\1/p' "$VH")
	sed -i "s/^#define WDV_REVISION .*/#define WDV_REVISION $((rev + 1))/" "$VH"
	sed -i "s/^#define WDV_DATE .*/#define WDV_DATE     \"$(date +%-d.%-m.%Y)\"/" "$VH"
fi

mkdir -p "$ROOT/build/os4"
# the AmiSSL 6 SDK (interface offsets, see tools/gen_amissl_glue.py);
# fetched again when AMISSL6_VER changes (6.2 = OpenSSL 4.1.1, the same
# amissl_v41x interface as 6.1)
AMISSL6_VER=6.2
if [ "$(cat "$ROOT/build/deps/amissl6-sdk/VERSION" 2>/dev/null)" != "$AMISSL6_VER" ]; then
	rm -rf "$ROOT/build/deps/amissl6-sdk"
	mkdir -p "$ROOT/build/deps/amissl6-sdk"
	(cd "$ROOT/build/deps" && gh release download "$AMISSL6_VER" -R jens-maus/amissl \
		-p "AmiSSL-$AMISSL6_VER-SDK.lha" --clobber && \
		cd amissl6-sdk && "${LHA:-$HOME/linux_archivers/lha/lha}" xq "../AmiSSL-$AMISSL6_VER-SDK.lha" >/dev/null && \
		echo "$AMISSL6_VER" > VERSION)
fi
# clib4 of its own instead of the image's (2.5): headers, link library and
# startup code of the release on OS4Depot (development/library/misc/clib4.lha,
# the same file as on GitHub). A program needs at least the clib4.library it
# was linked with, so a new version here also goes into the Install script,
# the guide and the readme (tools/make_lha.sh checks them).
CLIB4_VER=2.6
CLIB4_SHA256=92f2c0673afe1c45b8333ce334beb87b58b165c1fc0331dfe077c9363e75d014
CLIB4="build/deps/clib4-$CLIB4_VER"
if [ "$(cat "$ROOT/$CLIB4/VERSION" 2>/dev/null)" != "$CLIB4_VER" ]; then
	rm -rf "${ROOT:?}/$CLIB4"
	mkdir -p "$ROOT/$CLIB4"
	(cd "$ROOT/$CLIB4" && gh release download "v$CLIB4_VER" -R AmigaLabs/clib4 \
		-p "clib4-v$CLIB4_VER.lha" --clobber && \
		echo "$CLIB4_SHA256  clib4-v$CLIB4_VER.lha" | sha256sum -c --quiet && \
		"${LHA:-$HOME/linux_archivers/lha/lha}" xq "clib4-v$CLIB4_VER.lha" >/dev/null && \
		echo "$CLIB4_VER" > VERSION)
fi
# make does not see a changed clib4: build everything again then
if [ "$(cat "$ROOT/build/os4/CLIB4_VERSION" 2>/dev/null)" != "$CLIB4_VER" ]; then
	rm -f "$ROOT"/build/os4/*.o "$ROOT"/build/os4/{webdav-handler,wdvprefs,curltest,curlspeed}
	echo "$CLIB4_VER" > "$ROOT/build/os4/CLIB4_VERSION"
fi
# off main: a beta; build the programs again when that changed (make does not
# see it)
beta=()
if [ "$(git -C "$ROOT" branch --show-current)" != main ]; then
	beta=(BETA=1)
	echo "branch $(git -C "$ROOT" branch --show-current): beta build"
fi
if [ "$(cat "$ROOT/build/os4/BETA" 2>/dev/null)" != "${beta[*]}" ]; then
	rm -f "$ROOT"/build/os4/{webdav-handler,wdvprefs}
	echo "${beta[*]}" > "$ROOT/build/os4/BETA"
fi
# the AmiSSL stubs for AmiSSL 5 and 6
python3 -I "$ROOT/tools/gen_amissl_glue.py" "$ROOT/build/os4"
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$ROOT":/src -w /src \
	-v "$ROOT/$CLIB4/clib4":/opt/ppc-amigaos/ppc-amigaos/SDK/clib4:ro "$IMAGE" \
	make -f tools/os4.mk CLIB4_VER="$CLIB4_VER" "${beta[@]}" "$WHAT" $([ "$WHAT" = handler ] && echo prefs) < /dev/null
if [ "$WHAT" = handler ]; then
	# clib4's startup code names the version it was linked with, in a string
	# of its own (-z -x: not the handler's requester text)
	for f in webdav-handler wdvprefs; do
		if ! LC_ALL=C grep -a -q -z -x -F "clib4.library $CLIB4_VER" "$ROOT/build/os4/$f"; then
			echo "build/os4/$f is not linked with clib4 $CLIB4_VER" >&2
			exit 1
		fi
	done
	# (no pipe: with pipefail, strings | grep -m1 fails on SIGPIPE)
	LC_ALL=C grep -a -o -m1 '\$VER: [[:print:]]*' "$ROOT/build/os4/webdav-handler"
	LC_ALL=C grep -a -o -m1 '\$VER: [[:print:]]*' "$ROOT/build/os4/wdvprefs"
fi

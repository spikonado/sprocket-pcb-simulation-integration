#!/usr/bin/env bash
NAME=ngspice
VERSION=47
URL=https://downloads.sourceforge.net/project/ngspice/ng-spice-rework/47/ngspice-47.tar.gz
SHA256=894e649651f1838a14095e5a5439e7d3aa63e87ede14d283173fda4fcdef675f
PATCHES=(ngspice-spinit-lib-dir.patch)
source "$(dirname "$0")/../lib.sh"

fetch
apply_patches "${PATCHES[@]}"
credit "$SRC/COPYING"
cd "$SRC"
if [ "$(uname)" = Linux ]; then
	# HICUM's C++ adds -lstdc++ to LIBS, which -static-libstdc++ doesn't cover.
	export ac_cv_lib_stdcpp_main=no LIBS=-l:libstdc++.a
fi
# Batch use only, so no X11, readline, or FFTW. Code models load from $SPICE_LIB_DIR/../../lib/ngspice.
./configure --prefix="$ROOT/ngspice" --disable-dependency-tracking --enable-xspice --enable-cider \
	--enable-osdi --disable-openmp --with-x=no --with-readline=no --with-editline=no --with-fftw3=no
make -j"$JOBS"
if [ "$(uname)" = Darwin ]; then
	# Code models link with -undefined suppress, so a full strip can't drop the symbols they reference.
	make install
	strip "$ROOT/ngspice/bin/ngspice"
	strip -x "$ROOT"/ngspice/lib/ngspice/*.cm
	codesign -f -s - "$ROOT/ngspice/bin/ngspice" "$ROOT"/ngspice/lib/ngspice/*.cm
else
	make install-strip
fi
rm -rf "$ROOT/ngspice/include" "$ROOT/ngspice/lib/pkgconfig" "$ROOT/ngspice/share/man"

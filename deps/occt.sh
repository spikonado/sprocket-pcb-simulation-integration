#!/usr/bin/env bash
NAME=occt
VERSION=8.0.1
URL=https://github.com/Open-Cascade-SAS/OCCT/archive/refs/tags/V8_0_1.tar.gz
SHA256=0d6913eae4bcc09a3653ceced6dda1aec11c35a1513d4c06762c9b002092c68a
source "$(dirname "$0")/../lib.sh"

PREFIX=$WORK/occt
fetch
credit "$SRC/LICENSE_LGPL_21.txt" "$SRC/OCCT_LGPL_EXCEPTION.txt"
if [ -f "$PREFIX/.complete" ]; then
	exit 0
fi
rm -rf "$PREFIX"
# Only the modeling toolkits and STEP/IGES readers Gmsh links; OCCT adds their dependencies.
cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
	-DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_LIBRARY_TYPE=Static \
	-DBUILD_MODULE_ApplicationFramework=OFF -DBUILD_MODULE_DataExchange=OFF -DBUILD_MODULE_Draw=OFF \
	-DBUILD_MODULE_Visualization=OFF -DBUILD_ADDITIONAL_TOOLKITS="TKDESTEP TKDEIGES" \
	-DUSE_FREETYPE=OFF -DUSE_TK=OFF -DUSE_XLIB=OFF -DUSE_OPENGL=OFF -DUSE_GLES2=OFF \
	-DBUILD_DOC_Overview=OFF -DBUILD_SAMPLES_QT=OFF
cmake --build "$SRC/build" --parallel "$JOBS"
cmake --install "$SRC/build"
touch "$PREFIX/.complete"

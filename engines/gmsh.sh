#!/usr/bin/env bash
NAME=gmsh
VERSION=5.0.0
URL=https://gmsh.info/src/gmsh-5.0.0-source.tgz
SHA256=53c52947240ef56edd82ca568f82345a0b4b7814e6090bb473233dab32b56851
source "$(dirname "$0")/../lib.sh"

"$REPO/deps/occt.sh"
"$REPO/deps/zlib.sh"
fetch
credit "$SRC/LICENSE.txt" "$SRC/CREDITS.txt"
# The discrete CAD modeler uses std::thread without linking threads, which glibc before 2.34 needs.
export LDFLAGS="${LDFLAGS:-} -pthread"
# Headless with the OCC kernel. Contrib libraries build from Gmsh's tree; options that would link
# system libraries are off, and zlib, which Netgen needs, is the static one built above.
cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$ROOT/gmsh" \
	-DGMSH_RELEASE=ON -DCMAKE_PREFIX_PATH="$WORK/occt" -DZLIB_INCLUDE_DIR="$WORK/zlib/include" \
	-DZLIB_LIBRARY="$WORK/zlib/lib/libz.a" \
	-DENABLE_OCC=ON -DENABLE_OCC_STATIC=ON -DENABLE_OCC_CAF=OFF -DENABLE_FLTK=OFF -DENABLE_OPENMP=OFF \
	-DENABLE_BLAS_LAPACK=OFF -DENABLE_CGNS=OFF -DENABLE_MED=OFF -DENABLE_MMG=OFF -DENABLE_FFMPEG=OFF \
	-DENABLE_GEOMETRYCENTRAL=OFF -DENABLE_GETDP=OFF -DENABLE_PETSC=OFF -DENABLE_SLEPC=OFF \
	-DENABLE_MUMPS=OFF -DENABLE_POPPLER=OFF -DENABLE_TCMALLOC=OFF -DENABLE_MPI=OFF -DENABLE_TESTS=OFF
cmake --build "$SRC/build" --parallel "$JOBS"
cmake --install "$SRC/build" --strip
rm -rf "$ROOT/gmsh/include" "$ROOT/gmsh/lib" "$ROOT/gmsh/share"

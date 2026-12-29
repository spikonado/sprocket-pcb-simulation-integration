#!/usr/bin/env bash
NAME=zlib
VERSION=1.4
URL=https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz
SHA256=02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584
source "$(dirname "$0")/../lib.sh"

fetch
credit "$SRC/LICENSE"
cd "$SRC"
CFLAGS="-O2 -fPIC" ./configure --static --prefix="$WORK/zlib"
make -j"$JOBS" install

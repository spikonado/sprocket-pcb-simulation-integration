#!/usr/bin/env bash
# Builds every engine and pcb-sim into pcb-simulation-<version>-<platform>.tar.gz in <out dir>.
# Usage: build.sh <platform> <version> <out dir>
source "$(dirname "$0")/lib.sh"

platform=$1
version=$2
mkdir -p "$3"
out=$(cd "$3" && pwd)

rm -rf "$ROOT"
mkdir -p "$ROOT"
cat > "$ROOT/SOURCES.md" <<EOF
# Sources

Built from these upstream sources with the scripts and patches at
https://github.com/spikonado/sprocket-pcb-simulation-integration/tree/v$version.

EOF

for engine in "$REPO"/engines/*.sh; do
	"$engine"
done

# pcb-sim finds the engines next to itself. Its tests run on the engines just built.
use_rustup
(
	cd "$REPO/pcb-sim"
	PCB_SIM_ROOT=$ROOT cargo test --release --locked -- --include-ignored
	cargo build --release --locked
	cp target/release/pcb-sim "$ROOT/pcb-sim"
)
mkdir -p "$ROOT/LICENSES/pcb-sim"
cp "$REPO/pcb-sim/LICENSE.md" "$ROOT/LICENSES/pcb-sim/"

archive=$out/pcb-simulation-$version-$platform.tar.gz
# Lists the root's entries so the archive has no ./ prefix; COPYFILE_DISABLE keeps macOS metadata out.
(cd "$ROOT" && COPYFILE_DISABLE=1 tar -czf "$archive" -- *)
rm -rf "$ROOT"
echo "$archive"

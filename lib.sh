set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export WORK=${WORK:-$REPO/.work}
export ROOT=${ROOT:-$WORK/root}
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN)}

case $(uname) in
	Linux) export CC=gcc CXX=g++ LDFLAGS="-static-libgcc -static-libstdc++" ;;
	Darwin) export MACOSX_DEPLOYMENT_TARGET=13.0 ;;
esac

sha256() {
	if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

# Puts rustup on PATH, installing it into $WORK when the build environment has none.
# pcb-sim/rust-toolchain.toml picks the toolchain.
use_rustup() {
	if command -v rustup >/dev/null; then
		return
	fi
	export RUSTUP_HOME=$WORK/rustup CARGO_HOME=$WORK/cargo
	if [ ! -x "$CARGO_HOME/bin/rustup" ]; then
		curl --proto '=https' --tlsv1.2 --fail --silent --show-error https://sh.rustup.rs |
			sh -s -- -y --quiet --profile minimal --default-toolchain none --no-modify-path
	fi
	export PATH=$CARGO_HOME/bin:$PATH
}

# Unpacks $URL, after checking it against $SHA256, into a fresh $SRC.
fetch() {
	local archive="$WORK/downloads/$NAME-$VERSION.tar.gz"
	mkdir -p "$WORK/downloads"
	if [ ! -f "$archive" ]; then
		curl --fail --silent --show-error --location --retry 3 --output "$archive.part" "$URL"
		mv "$archive.part" "$archive"
	fi
	local actual
	actual=$(sha256 "$archive")
	if [ "$actual" != "$SHA256" ]; then
		echo "$URL has SHA-256 $actual, expected $SHA256" >&2
		exit 1
	fi
	SRC="$WORK/src/$NAME"
	rm -rf "$SRC"
	mkdir -p "$SRC"
	tar -xzf "$archive" -C "$SRC" --strip-components 1
}

# Applied in order. When a patch stops applying because upstream released its fix, delete it.
apply_patches() {
	local patch
	for patch in "$@"; do
		patch -d "$SRC" -p1 --forward --quiet < "$REPO/patches/$patch"
	done
}

credit() {
	mkdir -p "$ROOT/LICENSES/$NAME"
	cp "$@" "$ROOT/LICENSES/$NAME/"
	echo "- $NAME $VERSION: $URL (SHA-256 \`$SHA256\`)" >> "$ROOT/SOURCES.md"
}

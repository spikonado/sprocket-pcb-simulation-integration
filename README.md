# sprocket-pcb-simulation-integration

Builds, smoke-tests, and publishes [Sprocket](https://github.com/spikonado/sprocket)'s PCB Simulation integration: the `pcb-sim` command and the simulation engines it runs.

## Releases

Each GitHub release (`vX.Y.Z`) contains:

- `pcb-simulation-<version>-<platform>.tar.gz` for `linux-x64`, `linux-arm64`, and `darwin-arm64`, each holding:
  - `pcb-sim`: the command agents run, built from `pcb-sim/`, which finds the engines next to itself
  - `ngspice/`: headless ngspice with XSPICE code models, CIDER, and OSDI, patched with `patches/ngspice-*.patch`
  - `gmsh/`: headless Gmsh with OpenCASCADE (OCCT) linked statically
  - `LICENSES/` and `SOURCES.md`, the upstream sources with their SHA-256 hashes
- `manifest.json` describing the release versions and asset names

The archives unpack anywhere and need nothing beyond glibc 2.28 (Ubuntu 22.04+, Debian 12+) or macOS 13+:

```sh
<root>/pcb-sim circuit board.kicad_sch --analysis '.tran 1u 5m'
SPICE_LIB_DIR=<root>/ngspice/share/ngspice <root>/ngspice/bin/ngspice -b circuit.cir
<root>/gmsh/bin/gmsh model.geo -3 -o model.msh
```

Each engine has one build script in `engines/`, and the libraries they link have one in `deps/`. Each script pins its upstream version, URL, and SHA-256. `build.sh` runs them all, then tests and builds `pcb-sim` against the fresh engines, into one archive. `pcb-sim` takes KiCad's stroke font from Sprocket's `sprocket-kicad` crate at a pinned commit. Linux builds run in manylinux_2_28 containers. `smoke-test.py` runs the unpacked archive on stock Ubuntu 22.04 and on macOS, and checks that every binary links only OS libraries.

To run `pcb-sim`'s engine tests locally, point `PCB_SIM_ROOT` at an unpacked archive: `PCB_SIM_ROOT=<root> cargo test -- --include-ignored` in `pcb-sim/`.

Releases are built automatically by `.github/workflows/release.yml` on a weekly schedule, on build file changes, or via manual dispatch. A change to the build files, including a pinned version, bumps the minor version.

Written by Claude Opus 5.5 (claude-opus-5-5) through Sprocket.

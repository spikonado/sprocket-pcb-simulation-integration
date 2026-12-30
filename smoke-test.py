# Runs pcb-sim and each engine from an unpacked archive the way Sprocket does, from outside the
# build prefix, checks the results numerically, and checks every binary links only OS libraries.
# Usage: python smoke-test.py <unpacked archive> <compiled smoke/osdi-resistor.c>
import json
import math
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
work = Path(tempfile.mkdtemp())
shutil.copy(sys.argv[2], work / "rtest.osdi")

NGSPICE = root / "ngspice" / "bin" / "ngspice"
NGSPICE_ENV = {"SPICE_LIB_DIR": str(root / "ngspice" / "share" / "ngspice")}
GMSH = root / "gmsh" / "bin" / "gmsh"
PCB_SIM = root / "pcb-sim"

LINUX_LIBRARIES = re.compile(r"(linux-vdso|ld-linux[-\w]*|libc|libm|libdl|libpthread|librt|libgcc_s)\.so[.\d]*")
MACOS_LIBRARIES = ("/usr/lib/", "/System/")
MACOS_MINIMUM = (13, 0)


def run(args, env):
    result = subprocess.run(args, cwd=work, env=env, capture_output=True, text=True, timeout=600)
    output = result.stdout + result.stderr
    if result.returncode != 0:
        sys.exit(f"{' '.join(map(str, args))} exited with {result.returncode}:\n{output}")
    return output


def check(label, actual, expected, tolerance):
    if not math.isclose(actual, expected, rel_tol=tolerance):
        sys.exit(f"{label} is {actual}, expected {expected}")
    print(f"{label} = {actual:g}")


def spice(name, netlist):
    path = work / f"{name}.cir"
    path.write_text(netlist)
    output = run([NGSPICE, "-b", path.name], NGSPICE_ENV)
    if re.search(r"error|spinit|couldn't be loaded", output, re.I):
        sys.exit(f"ngspice {name} reported a problem:\n{output}")
    return lambda vector: float(re.search(rf"^{re.escape(vector)}\s*=\s*(\S+)", output, re.M).group(1))


def check_divider():
    result = spice("divider", "* divider\nV1 in 0 DC 10\nR1 in mid 1k\nR2 mid 0 3k\n.control\nop\nprint v(mid)\n.endc\n.end\n")
    check("divider v(mid)", result("v(mid)"), 7.5, 1e-6)


def check_rc():
    result = spice(
        "rc",
        "* rc\nV1 in 0 PULSE(0 1 0 1n 1n 1 2)\nR1 in out 1k\nC1 out 0 1u\n.tran 1u 5m\n"
        f".meas tran tau WHEN v(out)={1 - math.exp(-1)} RISE=1\n.end\n",
    )
    check("RC time constant", result("tau"), 1e-3, 1e-2)


def check_xspice():
    result = spice(
        "xspice",
        "* xspice\nV1 in 0 DC 2\nA1 in amp gain2\n.model gain2 gain(gain=2.5)\nE1 poly 0 POLY(1) in 0 1 3\n"
        "R1 amp 0 1k\nR2 poly 0 1k\n.control\nop\nprint v(amp) v(poly)\n.endc\n.end\n",
    )
    check("XSPICE gain v(amp)", result("v(amp)"), 5, 1e-6)
    check("spice2poly v(poly)", result("v(poly)"), 7, 1e-6)


def check_osdi():
    result = spice(
        "osdi",
        "* osdi\nV1 in 0 DC 10\nR1 in out 1k\nN1 out 0 rdiv\n.model rdiv rtest r=3k\n"
        ".control\npre_osdi rtest.osdi\nop\nprint v(out)\n.endc\n.end\n",
    )
    check("OSDI divider v(out)", result("v(out)"), 7.5, 1e-6)


def check_pcb_sim():
    (work / "pcb-sim rc.cir").write_text("* rc\nV1 in 0 PULSE(0 1 0 1n 1n 1 2)\nR1 in out 1k\nC1 out 0 1u\n.end\n")
    output = run(
        [PCB_SIM, "circuit", "pcb-sim rc.cir", "--analysis", ".tran 5u 5m",
         "--measure", "tran vtau FIND v(out) AT=1m", "--check", "vtau>0.63"],
        {},
    )
    summary = json.loads(output)
    if summary["verdict"] != "pass" or not Path(summary["analyses"][0]["plot"]).is_file():
        sys.exit(f"pcb-sim didn't pass with a plot:\n{output}")
    check("pcb-sim vtau", summary["measurements"]["vtau"], 1 - math.exp(-1), 1e-2)


def msh_sections(path):
    sections, name = {}, None
    for line in path.read_text().splitlines():
        if line.startswith("$End"):
            name = None
        elif line.startswith("$"):
            name = line[1:]
            sections[name] = []
        elif name:
            sections[name].append(line.split())
    return sections


def msh_blocks(lines, lines_per_item):
    index = 1
    for _ in range(int(lines[0][0])):
        header, count = lines[index], int(lines[index][3])
        yield header, index + 1, count
        index += 1 + count * lines_per_item


def check_gmsh():
    hole = 0.25
    (work / "box.geo").write_text(
        'SetFactory("OpenCASCADE");\nBox(1) = {0, 0, 0, 1, 1, 1};\n'
        f"Cylinder(2) = {{0.5, 0.5, -0.1, 0, 0, 1.2, {hole}}};\n"
        "BooleanDifference(3) = { Volume{1}; Delete; }{ Volume{2}; Delete; };\n"
        "Mesh.MeshSizeMax = 0.1;\nMesh.MeshSizeFromCurvature = 24;\n"
    )
    run([GMSH, "box.geo", "-3", "-format", "msh41", "-o", "box.msh"], {})
    sections = msh_sections(work / "box.msh")

    nodes = sections["Nodes"]
    coordinates = {}
    for _, start, count in msh_blocks(nodes, 2):
        for offset in range(count):
            coordinates[nodes[start + offset][0]] = [float(x) for x in nodes[start + count + offset][:3]]

    elements = sections["Elements"]
    volume, tetrahedra = 0.0, 0
    for header, start, count in msh_blocks(elements, 1):
        if header[0] != "3":
            continue
        if header[2] != "4":
            sys.exit(f"Gmsh wrote 3D elements of type {header[2]}, expected 4-node tetrahedra")
        for line in elements[start : start + count]:
            a, b, c, d = (coordinates[tag] for tag in line[1:5])
            u, v, w = ([p[i] - a[i] for i in range(3)] for p in (b, c, d))
            volume += abs(
                u[0] * (v[1] * w[2] - v[2] * w[1]) - u[1] * (v[0] * w[2] - v[2] * w[0]) + u[2] * (v[0] * w[1] - v[1] * w[0])
            ) / 6
            tetrahedra += 1
    if not tetrahedra:
        sys.exit("Gmsh wrote no 3D elements")
    print(f"Gmsh tetrahedra = {tetrahedra}")
    check("Gmsh meshed volume", volume, 1 - math.pi * hole**2, 1e-2)


def binaries(magics):
    for path in sorted(root.rglob("*")):
        if path.is_file() and not path.is_symlink():
            with path.open("rb") as file:
                if file.read(4) in magics:
                    yield path


def check_linux_libraries():
    for path in binaries({b"\x7fELF"}):
        output = subprocess.run(["ldd", path], capture_output=True, text=True).stdout
        for line in output.splitlines():
            library = Path(line.split()[0]).name
            if "statically linked" in line:
                continue
            if "not found" in line or not LINUX_LIBRARIES.fullmatch(library):
                sys.exit(f"{path.relative_to(root)} links {line.strip()}")
        print(f"{path.relative_to(root)} links only OS libraries")


def check_macos_libraries():
    for path in binaries({b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"}):
        own = subprocess.run(["otool", "-D", path], capture_output=True, text=True, check=True).stdout.splitlines()[1:]
        links = subprocess.run(["otool", "-L", path], capture_output=True, text=True, check=True).stdout.splitlines()[1:]
        for line in links:
            library = line.split(" (compatibility")[0].strip()
            if library not in own and not library.startswith(MACOS_LIBRARIES):
                sys.exit(f"{path.relative_to(root)} links {library}")
        commands = subprocess.run(["otool", "-l", path], capture_output=True, text=True, check=True).stdout
        for minimum in re.findall(r"^\s*minos (\S+)", commands, re.M):
            if tuple(map(int, minimum.split("."))) > MACOS_MINIMUM:
                sys.exit(f"{path.relative_to(root)} needs macOS {minimum}")
        print(f"{path.relative_to(root)} links only OS libraries")


print(run([NGSPICE, "-v"], NGSPICE_ENV).strip().splitlines()[0])
print(f"Gmsh {run([GMSH, '-version'], {}).strip()}")
check_divider()
check_rc()
check_xspice()
check_osdi()
check_pcb_sim()
check_gmsh()
check_linux_libraries() if platform.system() == "Linux" else check_macos_libraries()
print("Smoke test passed")

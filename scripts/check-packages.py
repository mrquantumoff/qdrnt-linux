#!/usr/bin/env python3
"""Check that every package the ISO and the installer ask for still exists, and
that qdrnt-freetype is as new as freetype2.

The installer only logs a missing optional package, so a renamed or dropped one
would go unnoticed. Run as root on Arch/CachyOS with python-yaml, e.g. in the
cachyos/cachyos container. Exits with 1 and lists the missing names.
"""
import ast
import io
import pathlib
import re
import subprocess
import sys
import tarfile
import tempfile

import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULES = ROOT / "calamares/src/modules"
SCRIPTS = ROOT / "calamares/src/scripts"


def package_list(path):
    lines = (line.split("#")[0].strip() for line in path.read_text().splitlines())
    return {line for line in lines if line}


def netinstall(groups):
    names = set()
    for group in groups:
        for package in group.get("packages", []):
            names.add(package if isinstance(package, str) else package["name"])
        names |= netinstall(group.get("subgroups", []))
    return names


def pacstrap():
    """The base list, and what main.py adds to it for each bootloader, filesystem and CPU."""
    names = set(yaml.safe_load((MODULES / "pacstrap/pacstrap.conf").read_text())["basePackages"])
    for node in ast.walk(ast.parse((MODULES / "pacstrap/main.py").read_text())):
        added = None
        if isinstance(node, ast.AugAssign) and getattr(node.target, "id", "") == "base_packages":
            added = node.value
        elif isinstance(node, ast.Call) and ast.unparse(node.func) == "base_packages.append":
            added = node.args[0]
        if added is not None:
            names |= {c.value for c in ast.walk(added) if isinstance(c, ast.Constant)}
    return names


def aur_script():
    """Packages the installer scripts expect in [qdrnt], e.g. `install_aur <pkgbase> <pkgname>`."""
    text = (SCRIPTS / "qdrnt-aur").read_text()
    names = set(re.findall(r"\binstall_aur [\w-]+ ([\w-]+)", text))
    for group in re.findall(r"waywallen_pkgs\+?=\(([^)]*)\)", text):
        names |= set(group.split())
    return names | {"kwin-effects-qdrnt", "nvapp", "qdrnt-mirrorlist", "qdrnt-freetype", "qdrnt-plasma", "qdrnt-settings"}


def repos():
    """[cidercollective] and [qdrnt], as qdrnt-repos adds them."""
    found = re.findall(r"^add_repo (\S+) '?(https://[^\s']+)", (SCRIPTS / "qdrnt-repos").read_text(), re.M)
    assert len(found) == 2, found
    return "".join(f"\n[{name}]\nServer = {url}\n" for name, url in found)


def missing(names, config):
    # Only names are looked up, nothing is downloaded or installed.
    config = re.sub(r"(?m)^SigLevel.*$", "SigLevel = Never", config)
    config = re.sub(r"(?s)\[qdrnt-local\].*?(?=\n\[)", "", config)
    with tempfile.TemporaryDirectory() as tmp:
        conf = pathlib.Path(tmp, "pacman.conf")
        conf.write_text(config)
        pacman = ["pacman", "--config", str(conf), "--dbpath", tmp,
                  "--noconfirm", "--disable-sandbox"]
        subprocess.run([*pacman, "-Sy"], check=True, stdout=subprocess.DEVNULL)
        # Resolves package names, provides and groups.
        result = subprocess.run([*pacman, "-Spdd", *sorted(names)], capture_output=True, text=True,
                                env={"LC_ALL": "C", "PATH": "/usr/bin"})
    gone = set(re.findall(r"target not found: (\S+)", result.stderr))
    if result.returncode and not gone:
        sys.exit(f"pacman failed:\n{result.stderr}")
    return gone


def freetype_versions():
    """The published one of ours and the stock one. Systems use the stock library while they differ."""
    url = re.search(r"\[qdrnt\]\nServer = (\S+)", repos())[1].replace("$arch", "x86_64")
    # Cloudflare, in front of it, refuses Python's own client, and caches qdrnt.db.tar.gz.
    db = subprocess.run(["curl", "-fsSL", "--retry", "3", f"{url}/qdrnt.db"], check=True, capture_output=True).stdout
    names = tarfile.open(fileobj=io.BytesIO(db)).getnames()
    ours = next(m[1] for m in (re.fullmatch(r"qdrnt-freetype-([^-]+)-[^-]+", name) for name in names) if m)
    info = subprocess.run(["pacman", "-Si", "freetype2"], check=True, capture_output=True, text=True,
                          env={"LC_ALL": "C", "PATH": "/usr/bin"}).stdout
    return ours, re.search(r"(?m)^Version\s*: (?:\d+:)?(.+)-", info)[1]


def main():
    local = {path.name for path in (ROOT / "pkgbuilds").iterdir()}
    target = pacstrap() | aur_script() | netinstall(
        yaml.safe_load((MODULES / "netinstall/netinstall.yaml").read_text()))
    checks = {
        "live ISO": (package_list(ROOT / "archiso/packages_desktop.x86_64") - local,
                     (ROOT / "archiso/pacman.conf").read_text()),
        "installer": (target, (ROOT / "archiso/airootfs/etc/pacman-more.conf").read_text() + repos()),
    }
    failed = False
    for name, (packages, config) in checks.items():
        gone = missing(packages, config)
        print(f"{name}: {len(packages)} packages, {len(gone)} missing")
        for package in sorted(gone):
            print(f"::error::{name}: package not found: {package}")
        failed |= bool(gone)
    ours, stock = freetype_versions()
    if ours != stock:
        print(f"::error::qdrnt-freetype is {ours} in [qdrnt], but freetype2 is {stock}: if publishing it failed, update its patches, or text gets thinner")
        failed = True
    sys.exit(failed)


if __name__ == "__main__":
    main()

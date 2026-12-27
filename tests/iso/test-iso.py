#!/usr/bin/env python3
"""Boot a qdrnt ISO in QEMU, install it to an empty disk, boot that and check it.

Runs the ISO's own Calamares with its own configuration, without its pages: the
choices a person makes there are preset by guest/main.py. The host talks to the
guest through the QEMU guest agent.

Needs KVM, OVMF, python-yaml, about 40 GB of disk and network access.

    tests/iso/test-iso.py out/desktop/qdrnt-*.iso --desktop KDE-Desktop

Screenshots, the installer log and the serial console end up in --out.
"""
import argparse
import base64
import json
import pathlib
import shutil
import socket
import subprocess
import sys
import time

import yaml

HERE = pathlib.Path(__file__).resolve().parent
USER, PASSWORD = "tester", "qdrnt-test"
# The groups that qdrnt's scripts configure. The other default ones only add
# packages (tens of GB); check-packages.py makes sure those exist.
BASE_GROUPS = ["CachyOS required (hidden)", "CachyOS kernels (hidden)", "CachyOS Packages",
               "CachyOS shell configuration", "Base-devel + Common packages",
               "qdrnt applications"]
STAGES = ("disk", "users", "agent", "done")
OVMF = [("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/edk2/x64/OVMF_VARS.4m.fd"),
        ("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd")]


def step(message):
    print(f"[{time.strftime('%H:%M:%S')}] {message}", flush=True)


class Failure(Exception):
    pass


class JsonSocket:
    """QMP and the guest agent both speak newline-separated JSON over a socket."""

    def __init__(self, path, timeout):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(timeout)
        self.sock.connect(str(path))
        self.buffer = b""

    def read(self):
        while b"\n" not in self.buffer:
            data = self.sock.recv(1 << 16)
            if not data:
                raise ConnectionError("socket closed")
            self.buffer += data
        line, self.buffer = self.buffer.split(b"\n", 1)
        return json.loads(line)

    def call(self, command, **arguments):
        self.sock.sendall(json.dumps({"execute": command, "arguments": arguments}).encode() + b"\n")
        while True:
            reply = self.read()
            if "error" in reply:
                raise Failure(f"{command}: {reply['error']}")
            if "return" in reply:
                return reply["return"]

    def close(self):
        self.sock.close()


class Machine:
    def __init__(self, args, out, name, iso=None):
        self.out, self.name = out, name
        self.agent_path, self.qmp_path = out / f"{name}.agent", out / f"{name}.qmp"
        code = next((c for c, _ in OVMF if pathlib.Path(c).exists()), None)
        command = [
            "qemu-system-x86_64", "-enable-kvm", "-machine", "q35", "-cpu", "host",
            "-smp", str(args.cpus), "-m", str(args.memory),
            "-drive", f"if=pflash,format=raw,unit=0,readonly=on,file={code}",
            "-drive", f"if=pflash,format=raw,unit=1,file={out / 'vars.fd'}",
            "-drive", f"if=virtio,format=qcow2,cache=unsafe,discard=unmap,file={out / 'disk.qcow2'}",
            "-nic", "user,model=virtio-net-pci", "-device", "virtio-rng-pci",
            "-vga", "none", "-device", "virtio-vga", "-display", "none",
            "-serial", f"file:{out / (name + '.serial.log')}",
            "-qmp", f"unix:{self.qmp_path},server,nowait",
            "-device", "virtio-serial",
            "-chardev", f"socket,id=agent,path={self.agent_path},server=on,wait=off",
            "-device", "virtserialport,chardev=agent,name=org.qemu.guest_agent.0",
        ]
        if iso:
            command += ["-cdrom", str(iso)]
        self.process = subprocess.Popen(command)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait()

    def agent(self, command, **arguments):
        channel = JsonSocket(self.agent_path, 30)
        try:
            return channel.call(command, **arguments)
        finally:
            channel.close()

    def wait_for_agent(self, timeout):
        deadline = time.time() + timeout
        while time.time() < deadline:
            if self.process.poll() is not None:
                raise Failure(f"{self.name}: QEMU exited with {self.process.returncode}")
            try:
                # Short timeout: a request before the agent runs is never answered.
                channel = JsonSocket(self.agent_path, 3)
                try:
                    channel.call("guest-ping")
                    return
                finally:
                    channel.close()
            except (OSError, ValueError):
                time.sleep(2)
        raise Failure(f"{self.name}: did not boot within {timeout} s")

    def start(self, command):
        return self.agent("guest-exec", path="/bin/bash", arg=["-c", command], **{"capture-output": True})["pid"]

    def finished(self, pid):
        """None while it runs, then (exit code, output)."""
        status = self.agent("guest-exec-status", pid=pid)
        if not status["exited"]:
            return None
        text = "".join(base64.b64decode(status.get(key, "")).decode(errors="replace")
                       for key in ("out-data", "err-data"))
        return status.get("exitcode", -1), text

    def run(self, command, timeout=60, check=True):
        pid, deadline = self.start(command), time.time() + timeout
        while (result := self.finished(pid)) is None:
            if time.time() > deadline:
                raise Failure(f"timed out after {timeout} s: {command[:80]}")
            time.sleep(1)
        if check and result[0]:
            raise Failure(f"exit code {result[0]}: {command[:80]}\n{result[1]}")
        return result

    def read(self, path):
        return self.run(f"cat {path}")[1]

    def write(self, path, text):
        data = base64.b64encode(text.encode()).decode()
        self.run(f"mkdir -p $(dirname {path}) && base64 -d <<< {data} > {path}")

    def screenshot(self, name):
        qmp = JsonSocket(self.qmp_path, 30)
        try:
            qmp.read()
            qmp.call("qmp_capabilities")
            qmp.call("screendump", filename=str(self.out / f"{name}.png"), format="png")
        finally:
            qmp.close()

    def power_off(self):
        self.start("systemctl poweroff")
        try:
            self.process.wait(120)
        except subprocess.TimeoutExpired:
            raise Failure(f"{self.name}: did not power off") from None


def select_packages(groups, wanted):
    """What the netinstall page hands over for these groups and their default subgroups."""
    operations = {"install": [], "try_install": []}

    def add(group, critical):
        critical = group.get("critical", critical)
        operations["install" if critical else "try_install"] += group.get("packages", [])
        for subgroup in group.get("subgroups", []):
            if subgroup.get("selected", True):
                add(subgroup, critical)

    found = {group["name"]: group for group in groups}
    if missing := set(wanted) - set(found):
        raise Failure(f"no such netinstall group: {', '.join(sorted(missing))}")
    for name in wanted:
        add(found[name], False)
    return operations


def test_settings(settings):
    """The ISO's own settings.conf, with the pages replaced by the isotest stages."""
    before, sequence = settings.split("\nsequence:", 1)
    show, rest = sequence.split("- exec:", 1)
    jobs, after = rest.split("- show:", 1)
    after = after[after.index("\n\n"):]
    jobs = jobs.replace("\n  - partition\n", "\n  - isotest@disk\n")
    jobs = jobs.replace("\n  - users\n  - locale\n  - keyboard\n", "\n  - isotest@users\n")
    jobs = jobs.replace("\n  - umount\n", "\n  - isotest@agent\n  - umount\n  - isotest@done\n")
    if jobs.count("isotest@") != len(STAGES):
        raise Failure("settings.conf has changed: can't place the isotest stages")
    before = before.replace("modules-search: [ local ]", "modules-search: [ local, /run/iso-test/modules ]")
    stages = "".join(f"\n- id: {stage}\n  module: isotest\n  config: isotest-{stage}.conf\n"
                     for stage in STAGES)
    text = f"{before}{stages}\nsequence:\n- exec:{jobs}{after}"
    if "/run/iso-test/modules" not in yaml.safe_load(text)["modules-search"]:
        raise Failure("settings.conf has changed: can't add the isotest module")
    return text


def check_live_session(live):
    step("waiting for the live desktop")
    for _ in range(60):
        if live.run("pgrep -u liveuser plasmashell", check=False)[0] == 0:
            break
        time.sleep(2)
    else:
        live.screenshot("live")
        raise Failure("the live Plasma session did not start")
    time.sleep(30)  # software rendering takes a while to draw the desktop
    live.screenshot("live")


def install(live, args, out):
    step("refreshing the keyring")
    live.run("/usr/local/bin/qdrnt-refresh-keyring", timeout=600)

    groups = yaml.safe_load(live.read("/etc/calamares/modules/netinstall.yaml"))
    operations = select_packages(groups, [*BASE_GROUPS, args.desktop, *args.group])
    users = yaml.safe_load(live.read("/etc/calamares/modules/users.conf"))
    preset = {
        "user": USER, "password": PASSWORD, "bootloader": args.bootloader,
        "groups": [g if isinstance(g, str) else g["name"] for g in users["defaultGroups"]],
        "packageOperations": [{key: names, "source": "netinstall@netinstall"}
                              for key, names in operations.items() if names],
    }
    live.write("/run/iso-test/preset.json", json.dumps(preset))
    for name in ("module.desc", "main.py"):
        live.write(f"/run/iso-test/modules/isotest/{name}", (HERE / "guest" / name).read_text())
    for stage in STAGES:
        live.write(f"/etc/calamares/modules/isotest-{stage}.conf", f"---\nstage: {stage}\n")
    # The isotest stages stand in for the pages that jobs may require.
    live.run("sed -i '/^requiredModules/d' /usr/lib/calamares/modules/*/module.desc")
    settings = test_settings(live.read("/usr/share/calamares/settings_online.conf"))
    live.write("/etc/calamares/settings.conf", settings)

    step(f"installing {args.desktop} with {args.bootloader}")
    log = "/root/.cache/calamares/session.log"
    pid = live.start("export HOME=/root LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen; cd /root; "
                     "exec calamares -D6 >/dev/null 2>&1")
    deadline, last = time.time() + args.install_timeout, ""
    try:
        # Without a last page Calamares doesn't quit: the `done` stage reports the end.
        while live.run("test -e /run/iso-test/done", check=False)[0]:
            if result := live.finished(pid):
                raise Failure(f"Calamares exited early with {result[0]}")
            time.sleep(10)
            # A failed install leaves Calamares open on its error message.
            failed = live.run(f"grep -A20 -e 'Installation failed:' -e 'STARTUP: failed modules' {log}", check=False)
            if failed[0] == 0:
                raise Failure(failed[1])
            job = live.run(f"grep -o 'Starting job.*' {log} | tail -n1", check=False)[1].strip()
            if job != last:
                step(f"  {job}")
                last = job
            if time.time() > deadline:
                raise Failure(f"the install took longer than {args.install_timeout} s")
    finally:
        live.run(f"zstd -qf {log} -o /tmp/install.log.zst", check=False)
        save(live, "/tmp/install.log.zst", out / "install.log.zst")
    return sorted({*operations["install"], *operations["try_install"]})


def save(machine, source, target):
    handle = machine.agent("guest-file-open", path=source, mode="r")
    try:
        with open(target, "wb") as f:
            while not (chunk := machine.agent("guest-file-read", handle=handle, count=1 << 20))["eof"] or chunk["count"]:
                f.write(base64.b64decode(chunk["buf-b64"]))
                if chunk["eof"]:
                    break
    finally:
        machine.agent("guest-file-close", handle=handle)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("iso", type=pathlib.Path)
    parser.add_argument("--desktop", default="KDE-Desktop", choices=["Cosmic", "KDE-Desktop", "GNOME-Desktop"])
    parser.add_argument("--bootloader", default="limine", choices=["limine", "systemd-boot"])
    parser.add_argument("--group", action="append", default=[], help="another netinstall group to install")
    parser.add_argument("--out", type=pathlib.Path, default=pathlib.Path("iso-test"))
    parser.add_argument("--memory", type=int, default=8192, help="MiB")
    parser.add_argument("--cpus", type=int, default=4)
    parser.add_argument("--install-timeout", type=int, default=5400, help="seconds")
    parser.add_argument("--keep-disk", action="store_true")
    args = parser.parse_args()

    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    variables = next((v for _, v in OVMF if pathlib.Path(v).exists()), None)
    if not variables:
        sys.exit("OVMF not found")
    shutil.copy(variables, out / "vars.fd")
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(out / "disk.qcow2"), "80G"], check=True)

    try:
        with Machine(args, out, "live", args.iso.resolve()) as live:
            step("booting the ISO")
            live.wait_for_agent(400)
            check_live_session(live)
            packages = install(live, args, out)
            live.power_off()
        with Machine(args, out, "installed") as installed:
            step("booting the installed system")
            installed.wait_for_agent(300)
            installed.write("/run/check-installed.sh", (HERE / "guest/check-installed.sh").read_text())
            code, output = installed.run(
                f"bash /run/check-installed.sh {USER} {args.desktop} {' '.join(packages)}", timeout=900, check=False)
            installed.screenshot("installed")
            print(output)
            if code:
                raise Failure("the installed system has problems")
            installed.power_off()
    except Failure as failure:
        step(f"FAILED: {failure}")
        sys.exit(1)
    finally:
        if not args.keep_disk:
            (out / "disk.qcow2").unlink(missing_ok=True)
    step("passed")


if __name__ == "__main__":
    main()

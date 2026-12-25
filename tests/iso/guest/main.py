"""Calamares job that stands in for the pages a person would click through.

One instance per stage (see test-iso.py):
  disk   partitions the empty test disk and fills the global storage like the
         partition, packagechooser and netinstall pages
  users  creates the account and sets the timezone and keymap
  agent  adds what the test needs to look inside the installed system
  done   tells the host that every job succeeded
Every other job is the ISO's own.
"""
import json
import subprocess

import libcalamares

DISK = "/dev/vda"
with open("/run/iso-test/preset.json", encoding="utf-8") as f:
    PRESET = json.load(f)


def sh(command, stdin=None):
    subprocess.run(["bash", "-euo", "pipefail", "-c", command], check=True, text=True, input=stdin)


def blkid(tag, device):
    return subprocess.check_output(["blkid", "-s", tag, "-o", "value", device], text=True).strip()


def disk():
    esp, root = DISK + "1", DISK + "2"
    sh(f"sfdisk {DISK}", "label: gpt\nsize=4G, type=uefi\ntype=linux\n")
    sh(f"udevadm settle; mkfs.fat -F32 {esp}; mkfs.btrfs -f {root}; udevadm settle")

    def partition(device, mount_point, fs):
        return {"device": device, "mountPoint": mount_point, "fs": fs, "fsName": fs, "claimed": True,
                "uuid": blkid("UUID", device), "partuuid": blkid("PARTUUID", device),
                "partlabel": "", "parttype": "", "partattrs": 0, "features": {}}

    storage = {
        "partitions": [partition(root, "/", "btrfs"), partition(esp, "/boot", "fat32")],
        "partitionChoices": {"install": "erase", "swap": "none"},
        "bootLoader": {"installPath": esp},
        "firmwareType": "efi",
        "efiSystemPartition": "/boot",
        "hasInternet": True,
        "localeConf": {"LANG": "en_US.UTF-8"},
        "username": PRESET["user"],
        "fullname": PRESET["user"],
        "hostname": "qdrnt-test",
        "packagechooser_bootloader": PRESET["bootloader"],
        "packagechooser_zshplugins": "git,sudo",
        "packageOperations": PRESET["packageOperations"],
    }
    for key, value in storage.items():
        libcalamares.globalstorage.insert(key, value)


def users():
    root = libcalamares.globalstorage.value("rootMountPoint")
    user, password = PRESET["user"], PRESET["password"]
    sh(f"""
        for group in {' '.join(PRESET['groups'])}; do
            arch-chroot {root} groupadd --system --force "$group"
        done
        arch-chroot {root} useradd -m -s /bin/bash -G {','.join(PRESET['groups'])} {user}
        arch-chroot {root} chpasswd <<< "{user}:{password}"
        install -d -m 750 {root}/etc/sudoers.d
        echo "%wheel ALL=(ALL) ALL" > {root}/etc/sudoers.d/10-installer
        echo qdrnt-test > {root}/etc/hostname
        ln -sf /usr/share/zoneinfo/Etc/UTC {root}/etc/localtime
        echo KEYMAP=us > {root}/etc/vconsole.conf
    """)


def agent():
    root = libcalamares.globalstorage.value("rootMountPoint")
    # AppArmor's profile for the agent would block the checks it runs.
    sh(f"""
        arch-chroot {root} pacman -S --noconfirm --needed qemu-guest-agent
        mkdir -p {root}/etc/apparmor.d/disable
        ln -sf /etc/apparmor.d/qemu-ga {root}/etc/apparmor.d/disable/qemu-ga
    """)


def done():
    sh("touch /run/iso-test/done")


def run():
    stage = libcalamares.job.configuration["stage"]
    try:
        {"disk": disk, "users": users, "agent": agent, "done": done}[stage]()
    except subprocess.CalledProcessError as error:
        return f"isotest {stage} failed", str(error)
    return None

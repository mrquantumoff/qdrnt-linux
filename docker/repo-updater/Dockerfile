# Keeps the [qdrnt] pacman repo up to date: runs scripts/publish-repo.sh from
# the latest qdrnt-linux checkout every week. See compose.yml.
FROM cachyos/cachyos:latest

RUN pacman-key --init \
    && pacman-key --populate archlinux cachyos \
    && pacman -Syu --noconfirm --needed base-devel git gnupg rclone tzdata \
    && rm -rf /var/cache/pacman/pkg/*

COPY --chmod=755 update-loop.sh /usr/local/bin/update-loop
VOLUME /var/lib/qdrnt-repo
CMD ["update-loop"]

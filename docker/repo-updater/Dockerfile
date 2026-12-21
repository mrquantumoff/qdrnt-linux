# Keeps the [qdrnt] pacman repo up to date: runs scripts/publish-repo.sh from
# the latest qdrnt-linux checkout every week. See compose.yml.
FROM cachyos/cachyos:latest

# The base image disables pacman's download timeout: one stalled connection would
# hang an unattended run forever instead of moving on to the next mirror.
RUN sed -i '/^DisableDownloadTimeout/d' /etc/pacman.conf \
    && pacman-key --init \
    && pacman-key --populate archlinux cachyos \
    && pacman -Syu --noconfirm --needed base-devel git gnupg rclone tzdata \
    && rm -rf /var/cache/pacman/pkg/*

COPY --chmod=755 update-loop.sh /usr/local/bin/update-loop
VOLUME /var/lib/qdrnt-repo
CMD ["update-loop"]

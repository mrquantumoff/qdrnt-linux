# qdrnt: COSMIC takes its environment from the login shell, not from environment.d.
# The generator's output has the user's own environment.d files applied.
eval "$(/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator 2>/dev/null \
    | sed -nE 's/^(FREETYPE_PROPERTIES|CLEARSTEM_MODE|QT_DF_[A-Z]+)=/export &/p')"

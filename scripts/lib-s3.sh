# shellcheck shell=bash
# The rclone remote "s3" for the qdrnt-repo bucket, shared by publish-repo.sh and
# publish-iso.sh. Configured from the environment, no config file:
#   QDRNT_S3_ENDPOINT    S3 API URL, e.g. http://localhost:9000 (required)
#   QDRNT_S3_ACCESS_KEY  access key with write access to the bucket (required)
#   QDRNT_S3_SECRET_KEY  its secret (required)
#   QDRNT_S3_BUCKET      bucket name (default: qdrnt-repo)
: "${QDRNT_S3_ENDPOINT:?}" "${QDRNT_S3_ACCESS_KEY:?}" "${QDRNT_S3_SECRET_KEY:?}"
# shellcheck disable=SC2034
bucket="${QDRNT_S3_BUCKET:-qdrnt-repo}"

# The endpoint must reach the server directly, not through Cloudflare: that turns
# HEAD into GET for .zst and .gz files, which breaks the signature of rclone's
# checks, so multipart uploads (files over the cutoff) would never succeed.
export RCLONE_CONFIG_S3_TYPE=s3 \
    RCLONE_CONFIG_S3_PROVIDER=Other \
    RCLONE_CONFIG_S3_ENDPOINT="$QDRNT_S3_ENDPOINT" \
    RCLONE_CONFIG_S3_ACCESS_KEY_ID="$QDRNT_S3_ACCESS_KEY" \
    RCLONE_CONFIG_S3_SECRET_ACCESS_KEY="$QDRNT_S3_SECRET_KEY" \
    RCLONE_CONFIG_S3_FORCE_PATH_STYLE=true \
    RCLONE_CONFIG_S3_UPLOAD_CUTOFF=50M \
    RCLONE_CONFIG_S3_CHUNK_SIZE=50M \
    RCLONE_STATS=1m RCLONE_STATS_ONE_LINE=true RCLONE_STATS_LOG_LEVEL=NOTICE

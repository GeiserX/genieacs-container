#!/bin/sh
# /usr/local/bin/entrypoint.sh
set -eu

if [ "$(id -u)" -eq 0 ]; then
  # Start cron for daily logrotate, then drop to the unprivileged genieacs user.
  service cron start
  exec gosu genieacs "$@"
fi

# Already running as non-root (e.g. Kubernetes runAsNonRoot: true, runAsUser: 999).
# Cron requires root, so skip it and exec the container command directly.
echo "entrypoint: running as uid $(id -u); skipping cron/logrotate" >&2
exec "$@"

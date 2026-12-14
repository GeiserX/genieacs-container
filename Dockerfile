# syntax=docker/dockerfile:1
####################################################################
# GenieACS v1.2.16 Dockerfile                                      #
# docker buildx build --platform linux/amd64,linux/arm64 \         #
#   -t drumsergio/genieacs:1.2.16.x -t drumsergio/genieacs:latest \#
#   --push .                                                       #
####################################################################
FROM node:24-bookworm AS build

# packages needed only to build genieacs
RUN apt-get update \
 && apt-get install -y --no-install-recommends git python3 make g++ \
 && rm -rf /var/lib/apt/lists/*

# Install GenieACS
WORKDIR /opt
ARG GENIEACS_VERSION=v1.2.16
RUN git clone --depth 1 --single-branch \
      --branch "${GENIEACS_VERSION}" \
      https://github.com/genieacs/genieacs.git

WORKDIR /opt/genieacs
RUN npm ci \
 && npm run build \
 && npm prune --omit=dev \
 && rm -rf .git

###########################################
# ----- helper stage: service files ------#
###########################################
FROM debian:bookworm-slim AS services
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /tmp
RUN git clone --depth 1 --single-branch --branch 1.2.16 \
      https://github.com/GeiserX/genieacs-services.git

##################################
# -------- Final image ----------#
##################################
FROM debian:bookworm-slim

LABEL org.opencontainers.image.title="genieacs" \
      org.opencontainers.image.description="GenieACS (TR-069 ACS) Docker image with multi-arch support" \
      org.opencontainers.image.source="https://github.com/GeiserX/genieacs-container" \
      org.opencontainers.image.documentation="https://geiserx.github.io/genieacs-container/" \
      org.opencontainers.image.licenses="GPL-3.0-or-later" \
      org.opencontainers.image.authors="Sergio Fernandez <acsdesk@protonmail.com>"

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      supervisor ca-certificates iputils-ping logrotate wget cron gosu \
 && rm -rf /var/lib/apt/lists/*

# The CA bundle must postdate the eMudhra distrust (20250419~deb12u2); its own line,
# so a cached layer of the line above cannot keep the old bundle. Node's built-in
# roots still trust those intermediates, so verify against the system bundle instead.
RUN apt-get update \
 && apt-get install -y --no-install-recommends --only-upgrade ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && v="$(dpkg-query -W -f='${Version}' ca-certificates)" \
 && if ! dpkg --compare-versions "$v" ge 20250419~deb12u2; then \
      echo "ca-certificates ${v:-missing} predates the eMudhra distrust" >&2; \
      exit 1; \
    fi
ENV NODE_OPTIONS=--use-openssl-ca

# Copy Node runtime and GenieACS artefacts from the build stage
COPY --from=build /usr/local /usr/local
COPY --from=build /opt/genieacs /opt/genieacs

# supervisor + helper scripts from the services repo
COPY --from=services /tmp/genieacs-services/supervisord.conf \
     /etc/supervisor/conf.d/genieacs.conf
COPY --from=services /tmp/genieacs-services/run_with_env.sh \
     /usr/local/bin/run_with_env.sh
RUN chmod +x /usr/local/bin/run_with_env.sh \
 && rm -rf /etc/cron.daily/dpkg /etc/cron.daily/apt-compat

# logrotate rule
COPY config/genieacs.logrotate /etc/logrotate.d/genieacs

# create runtime user
RUN useradd --system --no-create-home --home /opt/genieacs --uid 999 genieacs \
 && mkdir -p /opt/genieacs/ext /var/log/genieacs \
 && chown -R genieacs:genieacs /opt/genieacs /var/log/genieacs

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

WORKDIR /opt/genieacs

EXPOSE 7547 7557 7567 3000

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
  CMD ["wget", "--spider", "--quiet", "http://127.0.0.1:3000/"]

CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/genieacs.conf"]

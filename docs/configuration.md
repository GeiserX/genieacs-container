---
title: "GenieACS Docker ports, environment variables, Helm values"
description: "Look up the GenieACS ports 7547, 7557, 7567 and 3000, the volumes, the GENIEACS_ environment variables, the Helm values and security settings."
---

# Configuration

## Ports

| Port | Service | Description |
|------|---------|-------------|
| 7547 | CWMP | TR-069 ACS port for device communication |
| 7557 | NBI | Northbound Interface API |
| 7567 | FS | File Server for firmware/configuration files |
| 3000 | UI | Web-based user interface |

[Default login and ports](login-and-ports.md) has the address and the default login of each one.

## Volumes

- `/opt/genieacs/ext`: extension scripts, mounted from the `ext_volume` volume in Compose and the chart's
  PersistentVolumeClaim.
- `/var/log/genieacs`: the service, access and debug logs; not mounted by default, add a bind mount if you
  want them on the host.

## Environment variables

The last column is what `docker-compose.yml` and the chart set. The image itself sets none of these, so with
`docker run` pass the ones you need: without `GENIEACS_EXT_DIR`, GenieACS does not look in
`/opt/genieacs/ext`, and without the access log paths those lines go to the service logs.

| Variable | Description | Set by Compose and the chart |
|----------|-------------|---------|
| `GENIEACS_MONGODB_CONNECTION_URL` | MongoDB connection string | Compose: `mongodb://mongo/genieacs?authSource=admin`. Chart: built for you when `mongodb.enabled=true` |
| `GENIEACS_UI_JWT_SECRET` | JWT secret for UI authentication | None, required. Generate one with `openssl rand -hex 32` |
| `GENIEACS_EXT_DIR` | Extension scripts directory | `/opt/genieacs/ext` |
| `GENIEACS_CWMP_ACCESS_LOG_FILE` | CWMP access log path | `/var/log/genieacs/genieacs-cwmp-access.log` |
| `GENIEACS_NBI_ACCESS_LOG_FILE` | NBI access log path | `/var/log/genieacs/genieacs-nbi-access.log` |
| `GENIEACS_FS_ACCESS_LOG_FILE` | FS access log path | `/var/log/genieacs/genieacs-fs-access.log` |
| `GENIEACS_UI_ACCESS_LOG_FILE` | UI access log path | `/var/log/genieacs/genieacs-ui-access.log` |
| `GENIEACS_DEBUG_FILE` | Debug log path | `/var/log/genieacs/genieacs-debug.yaml` |
| `GENIEACS_FS_URL_PREFIX` | Address devices download files from, for example `https://files.example.com/` | Not set. GenieACS uses the host name of the ACS URL and port 7567 |

Set `GENIEACS_FS_URL_PREFIX` when devices reach the file server at another address than the CWMP port, for
example behind a proxy or with one LoadBalancer per Service on Kubernetes. Every other variable is in the
[GenieACS documentation](https://docs.genieacs.com/en/latest/environment-variables.html); add the `GENIEACS_`
prefix to the names there.

## Helm chart values

The values people change. Every key, with its default, is in the
[chart README](https://github.com/GeiserX/genieacs-container/blob/main/charts/genieacs/README.md) and in
[values.yaml](https://github.com/GeiserX/genieacs-container/blob/main/charts/genieacs/values.yaml).

```yaml
image:
  repository: drumsergio/genieacs
  tag: "1.2.16.11"

replicaCount: 1

ingress:
  enabled: false
  className: ""  # e.g. "nginx", "traefik"

# Kubernetes Gateway API alternative to `ingress` (requires the
# Gateway API CRDs and a Gateway controller in the cluster).
# Only `parentRefs` is required when enabled.
httpRoute:
  enabled: false
  parentRefs: []
  # - name: my-gateway
  #   namespace: gateway-system
  #   sectionName: https
  hostnames:
    - genieacs.local
  # Optional. Omit to match every request. Besides `path`, each entry
  # accepts `method`, `headers` and `queryParams`.
  matches:
    - path:
        type: PathPrefix
        value: /

# GENIEACS_UI_JWT_SECRET has no default; install and upgrade stop until it is
# set exactly one way. Recommended: a Secret you create, named here.
uiJwtSecret:
  existingSecret: ""   # e.g. genieacs-ui-jwt
  existingSecretKey: GENIEACS_UI_JWT_SECRET

# Or the value itself (it then sits in the Deployment spec):
# env:
#   GENIEACS_UI_JWT_SECRET: <output of openssl rand -hex 32>

# Inject env vars from Kubernetes Secrets/ConfigMaps
envFrom: []
# - secretRef:
#     name: genieacs-secrets

# Env vars with valueFrom (e.g. secretKeyRef)
extraEnvVars: []

# Bitnami MongoDB subchart (deployed alongside GenieACS by default)
mongodb:
  enabled: true
  auth:
    enabled: false
  persistence:
    enabled: true
    size: 8Gi

# Used when mongodb.enabled is false (bring your own MongoDB).
# Set either `url` directly, or `existingSecret` + `secretKey` to
# source the connection string from a Kubernetes Secret (recommended
# for production). If both are set, `existingSecret` takes precedence.
externalMongodb:
  url: ""
  existingSecret: ""
  secretKey: "connectionString"

persistence:
  enabled: true
  size: 5Gi

resources:
  limits:
    memory: 4Gi
  requests:
    cpu: 500m
    memory: 2Gi
```

Wrong types fail at `helm install`; the schema is `charts/genieacs/values.schema.json`. Most unknown keys do
not, so a misspelled value is ignored without a message. Check the result with `helm template` or
`helm get manifest`.

## Security

- The container starts as root so it can run cron, then `gosu` drops the GenieACS processes to the unprivileged `genieacs` user, uid 999.
- You can also run strictly non-root (`--user 999:999` in Docker, or `runAsNonRoot: true` and `runAsUser: 999` with `capabilities.drop: [ALL]` in the Helm chart). In that mode, `entrypoint.sh` skips cron and logrotate and runs `supervisord` directly as uid 999.
- In the Helm chart, `serviceAccount.automountServiceAccountToken` is `false` by default because GenieACS does not call the Kubernetes API. Set `networkPolicy.enabled: true` to restrict pod ingress to the four GenieACS ports and egress to DNS and MongoDB. That egress rule also blocks connection requests from GenieACS to devices and extension scripts that call other hosts; add rules under `networkPolicy.egress` for those, and repeat the DNS and MongoDB rules there, because your list replaces the default one.
- The NBI (port 7557) has no authentication: anyone who reaches it can read and change every device. Keep it off the internet. On one host, publish it as `127.0.0.1:7557:7557` in the compose file; on Kubernetes, leave its Service as `ClusterIP`.
- The CWMP port accepts any device by default. To ask devices for a user name and password, set `cwmp.auth` under Admin > Config, as the [GenieACS documentation](https://docs.genieacs.com/en/latest/cpe-authentication.html) describes.
- `GENIEACS_UI_JWT_SECRET` signs the UI login tokens and has no default. The chart refuses to install or
  upgrade without it, and refuses an empty value or a placeholder such as `changeme`. Keep it in a Secret
  and point `uiJwtSecret.existingSecret` at it, so it never sits in a values file:

  ```bash
  kubectl create namespace genieacs
  kubectl create secret generic genieacs-ui-jwt --namespace genieacs \
    --from-literal=GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)"
  helm upgrade --install genieacs genieacs/genieacs --namespace genieacs \
    --set uiJwtSecret.existingSecret=genieacs-ui-jwt
  ```

  After rotating it in the Secret, run `kubectl -n genieacs rollout restart deployment/genieacs`. A Secret
  listed under `envFrom` does not satisfy the check, because the chart cannot see inside it.
- Use `envFrom` or `extraEnvVars` to inject secrets from Kubernetes Secrets instead of writing them into `values.yaml`.
- Turn on MongoDB authentication for production deployments.

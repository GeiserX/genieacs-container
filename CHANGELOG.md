# Changelog

All notable changes to this project will be documented in this file.

## Helm Chart [0.7.1] - 2026-12-25

### Added
- **Chart README**: install, every value with its default, upgrade and uninstall. Artifact Hub shows it on the package page
- **`artifacthub.io/category: networking`**, so the chart is listed under a category on Artifact Hub

### Changed
- **GenieACS image `1.2.16.11`**: `image.tag`, `appVersion` and `docker-compose.yml` updated to `1.2.16.11`, a rebuild of the same GenieACS 1.2.16

## Helm Chart [0.7.0] - 2026-12-14

### Added
- **Optional `NetworkPolicy`** (`networkPolicy.enabled: false` by default) allowing ingress on the four GenieACS ports and egress to DNS and MongoDB, with custom rule overrides
- **Optional `startupProbe`** (`startupProbe.enabled: false` by default) to protect slow starts from liveness kills
- **Production deployment knobs**: `imagePullSecrets`, `podAnnotations`, `podLabels`, and `terminationGracePeriodSeconds` (default `30`)
- **`serviceAccount.automountServiceAccountToken: false`** by default (GenieACS does not call the Kubernetes API)

### Changed
- **GenieACS image `1.2.16.10`**: `image.tag`, `appVersion`, and `docker-compose.yml` updated to `1.2.16.10`
- **Hardened `helm test` pod**: runs as non-root (`uid 65534`), read-only root filesystem, all capabilities dropped, and `automountServiceAccountToken: false`

### Fixed
- **PodDisruptionBudget mutual exclusion**: setting `podDisruptionBudget.maxUnavailable` no longer renders `minAvailable` alongside it
- **`externalMongodb.url` quoting**: values containing quotes or backslashes are now YAML-quoted
- **Ingress annotations**: omit empty `annotations: {}` when `ingress.annotations` is unset

## [1.2.16.10] - 2026-12-14

### Added
- **Non-root container startup**: `entrypoint.sh` now detects when the container starts as a non-root user (such as `--user 999:999` or Kubernetes `runAsNonRoot: true`), skips cron/logrotate with a log notice, and runs `supervisord` directly
- **Built-in Docker `HEALTHCHECK`** against `http://127.0.0.1:3000/`
- **CI lint guards**: added ShellCheck (`entrypoint.sh`, `.github/scripts/*.sh`) and Hadolint (`Dockerfile` with `.hadolint.yaml`) to `ci.yml`, plus smoke checks for CWMP (`405`), FS, `logrotate -d`, and non-root startup

### Changed
- **Smaller runtime image**: pruned npm devDependencies and `.git` from `/opt/genieacs`, removed `git` from the final image, replaced deprecated `LABEL maintainer` with OCI labels, and consolidated layers

### Fixed
- **Logrotate with open file descriptors**: added `copytruncate` and `notifempty` to `config/genieacs.logrotate` so rotated logs actually reclaim disk space
- **`.gitignore` encoding**: repaired UTF-16 null bytes on `genieacs-*.tgz`, normalized line endings to LF, and added `site/`

## Helm Chart [0.6.0] - 2026-10-08

### Changed
- **No default UI JWT secret** - the chart shipped `GENIEACS_UI_JWT_SECRET: changeme`, so every install that did not override it signed UI logins with a secret anyone can read in this repository. The default is gone: `helm install`, `helm upgrade` and `helm template` now stop before touching the cluster when the secret is missing, set in two places, empty, or a placeholder such as `changeme`, and the error prints the commands to generate one. Upgrading a release that never set it fails until you set it
- **`uiJwtSecret.existingSecret`** - new: read the secret from a Kubernetes Secret you create (`uiJwtSecret.existingSecretKey` names the key, default `GENIEACS_UI_JWT_SECRET`), so it never sits in a values file or the Deployment spec. `env.GENIEACS_UI_JWT_SECRET` and an `extraEnvVars` entry keep working
- **NOTES print where the secret came from**, and how to roll the pods after rotating it

### Fixed
- **A secret supplied through `envFrom` was silently replaced by `changeme`** - the chart rendered `env` (with the default) next to `envFrom`, and Kubernetes lets `env` win. The default is gone; point `uiJwtSecret.existingSecret` at that Secret
- **Env values are YAML-quoted** - a value containing `"` or `\` no longer breaks the manifest

### CI
- **`chart` check on every pull request** - `helm lint`, the secret guard (every unsafe input must fail, every supported one must render), kubeconform, and a real install in kind that checks the secret reached the container, the UI answers, `helm test` passes and an upgrade without the secret is refused

## Helm Chart [0.5.2] - 2026-09-29

### Changed
- **GenieACS image 1.2.16.6** - the chart and `docker-compose.yml` pointed at `1.2.16.0`, six builds behind the newest image on Docker Hub. `image.tag` and `appVersion` are now `1.2.16.6`
- **Bundled MongoDB pinned by digest** - `bitnami/mongodb` publishes only `latest`, so every install pulled whatever build was current. The subchart image is now pinned to one digest (MongoDB 8.3.11); override `mongodb.image.digest` to move on
- **`helm test` image pinned** - the connection test uses `busybox:1.37.0` instead of `busybox:latest`
- **Compose profiles pinned** - the `testing` and `mcp` profile services use `genieacs-sim-container:1.0.1` and `genieacs-mcp:v0.3.3` instead of `latest`

## Helm Chart [0.5.1] - 2026-08-01

### Fixed

The `httpRoute` schema introduced in 0.5.0 diverged from the Gateway API in both
directions — it rejected valid routing configurations and accepted invalid ones.
It now mirrors the upstream `HTTPRoute` v1 contract.

- **Valid routing that the chart used to reject** — `HTTPRouteMatch` has no required fields, so `headers`, `method` and `queryParams` matches are each usable on their own; `matches` itself is optional and omitting it means "match every request"; and `path.type`/`path.value` have upstream defaults (`PathPrefix`, `/`), so `matches: [{}]` and `path: {value: /api}` are legitimate. All of these were previously blocked, and `matches: null` rendered a literal `matches: null` that the CRD refuses
- **Invalid configuration that the chart used to accept** — unknown fields are rejected rather than forwarded to the apiserver; `method`, `path.type` and the header/query `type` fields are checked against their real enums; upstream length limits, item limits and the header-name pattern are applied; and duplicate `parentRefs` entries are caught. A typo such as `method: FETCH` previously passed chart validation and failed only at apply time
- **Path values follow the upstream normalization rules** — for `Exact` and `PathPrefix` matches, values must be absolute and normalized, so `api`, `/a//b`, `/a/../b`, `/a%2fb` and `/a#b` are now caught at template time. These rules live in the CRD's CEL validations rather than its OpenAPI schema. `RegularExpression` matches are deliberately exempt
- **NOTES.txt no longer crashes on a match without a path** — the rendered hint falls back to `/`, the Gateway API default when no path match is given
- **NOTES.txt no longer crashes on an ingress host without `paths`** — pre-existing since 0.2.0; `helm install --set-json 'ingress.hosts=[{"host":"acs.example.com"}]'` failed with `index of untyped nil` instead of deploying

## Helm Chart [0.5.0] - 2026-08-01

### Added
- **Gateway API `HTTPRoute` support** — the UI service can now be exposed through a Gateway API `HTTPRoute` as an alternative to `Ingress`. Disabled by default; set `httpRoute.enabled=true` and provide `httpRoute.parentRefs`. Supports `annotations`, `parentRefs`, `hostnames`, and path `matches` (#60, thanks @mool)
- **`values.schema.json` validation for `httpRoute`** — enabling the route without `parentRefs` or `matches` now fails at template time with a clear message instead of rendering an unusable resource
- **NOTES.txt lists both access paths** — Ingress and HTTPRoute hosts are now printed separately when either is enabled

## Helm Chart [0.3.4] - 2026-03-31

### Fixed
- **Fix: URL-encode MongoDB passwords with special characters** — when `rootPassword` is set in values, the password is now percent-encoded at template time via `urlquery`, so characters like `@`, `:`, `/`, `%` no longer break the connection URI. Auto-generated passwords (empty `rootPassword`) continue to use runtime `$(VAR)` expansion (Bitnami generates alphanumeric passwords)
- **Fix: Respect `mongodb.fullnameOverride` and `mongodb.auth.existingSecret`** — the chart now resolves the correct MongoDB service name and secret name when users override the subchart's default naming
- **Fix: Remove undeclared `helm-secrets` plugin dependency from examples** — `genieacs-secrets.yaml` moved from Helmfile `secrets:` to `values:` so examples work without plugins

## Helm Chart [0.3.3] - 2026-03-31

### Fixed
- **Helm chart: Authenticated bundled MongoDB now works** — when `mongodb.auth.enabled=true`, the chart auto-constructs an authenticated URI using the root password from the Bitnami subchart secret via Kubernetes env var expansion (#48)
- **docker-compose.yml: Production auth path no longer breaks** — added commented authenticated `GENIEACS_MONGODB_CONNECTION_URL` matching the commented Mongo auth env vars, and cross-referenced the two sections
- **examples/: Updated to current chart** — removed obsolete pre-0.2.0 standalone MongoDB examples; helmfile.yaml now uses chart 0.3.x with bundled subchart; added `genieacs-secrets.yaml` for credential management
- **examples/README.md: Fixed secret name mismatch** — previously told users to create `mongodb-secret` while values expected `genieacs-mongo`
- **README.md: Fixed `master` → `main` references** — logo image URL and LICENSE badge now point to `main` branch
- **Issue templates: Fixed stale Helm chart link** — `tree/master/helm` → `tree/main/charts/genieacs`

## [1.2.16.0] - 2026-03-29

### Changed
- **Upstream GenieACS bumped to v1.2.16** (from v1.2.15)
- Helm chart version bumped to 0.3.2

### Upstream Changes (GenieACS v1.2.16)
- **Fix: Device search component broken in UI** — reverted Mithril.js from v2.3.8 back to v2.2.2 due to unresolved upstream regressions that broke device search and ID parsing
- Removed the v1.2.15 workaround for Mithril double-decoding (no longer needed after revert)

## [1.2.15.0] - 2026-03-27

### Security
- **CRITICAL: Fix RCE vulnerability in `/api/ping` endpoint** — follow-up to CVE-2021-46704; `domainToASCII` bypass allowed shell injection via crafted hostnames. Now uses `execFile` instead of `exec` with proper input validation

### Changed
- **Upstream GenieACS bumped to v1.2.15** (from v1.2.14)
- Helm chart version bumped to 0.3.1

### Upstream Changes (GenieACS v1.2.15)
- **Security: Fix RCE in `/api/ping`** — normalized host with `domainToASCII` before validation, added round-trip check with `domainToUnicode`, switched from `exec` to `execFile`, added `--` separator to ping args. Credit: JuHwiSang
- **Fix: Device IDs with special characters** (`%`) not handled correctly in UI due to Mithril 2.3.8 double-decoding regression — workaround extracts device ID directly from `window.location.hash`
- **Dependency updates** — `koa-compress`, `@types/mithril`, `yaml` patch bumps

## [1.2.14.0] - 2026-03-13

### Changed
- **Upstream GenieACS bumped to v1.2.14** (from v1.2.13)
- Helm chart version bumped to 0.3.0

### Upstream Changes (GenieACS v1.2.14)
- **Fix: Prevent UI crash when a malformed URL is sent to the server** — replaced `koa-static` with a custom `koa-send` wrapper that validates paths and catches errors
- **Fix: Edge-case bugs in `VersionedMap` (de)serialization** — prevents corrupt session state during CWMP parameter revision tracking
- **Fix: Expression evaluation `covers()` function** — corrected logic for contradictions/tautologies affecting preset precondition evaluation
- **Fix: Operator precedence bug in `ui/config-functions.ts`** — bitwise shift vs modulo
- **Dependency modernization** — replaced deprecated `koa-bodyparser`/`koa-router` with `@koa/bodyparser`/`@koa/router`, updated TypeScript to 5.9, esbuild, mithril, and other dependencies

## Helm Chart [0.2.0] - 2026-02-22

### Added
- **MongoDB subchart** (Bitnami 18.6.0) as an optional dependency, enabled by default (#33)
- **`ingressClassName`** support for clusters with multiple ingress controllers (#33)
- **`envFrom`** support for injecting env vars from Kubernetes Secrets/ConfigMaps (#33)
- **`extraEnvVars`** support for env vars with `valueFrom` (e.g. secretKeyRef) (#33)
- **`externalMongodb.url`** for bring-your-own MongoDB deployments (#33)

### Fixed
- Ingress backend now references the correct service name (`*-http`) (#33)
- `appVersion` in Chart.yaml now matches the image tag (1.2.13.4)

### Changed
- Removed redundant `restartPolicy: Always` from Deployment template

### Contributors
- Thanks to [@ggiesen](https://github.com/ggiesen) for reporting and proposing fixes (#33)

## [1.2.13.5] - 2026-02-23

### Fixed
- **Helm chart**: Fixed `capabilities.drop: ALL` preventing supervisord/gosu from switching users - now adds SETUID/SETGID (#34)
- **Helm chart**: Fixed PVC mount masking entrypoint by changing mount from `/opt` to `/opt/genieacs/ext` (#35)
- **Docker image**: Moved entrypoint.sh from `/opt/` to `/usr/local/bin/` to avoid volume mount conflicts

### Changed
- Helm chart version bumped to 0.2.1
- Persistence volume now mounts at `/opt/genieacs/ext` (extensions only) instead of entire `/opt` directory

### Migration Notes (Helm chart 0.2.0 → 0.2.1)

**Breaking change**: The persistence mount path changed from `/opt` to `/opt/genieacs/ext`.

If you have an existing deployment with `persistence.enabled: true` and custom extensions:

1. Backup your extensions:
   ```bash
   kubectl cp <namespace>/<pod-name>:/opt/genieacs/ext ./extensions-backup
   ```
2. Upgrade the Helm chart to 0.2.1
3. Restore extensions to the new mount:
   ```bash
   kubectl cp ./extensions-backup/. <namespace>/<pod-name>:/opt/genieacs/ext/
   ```

**Note**: Chart 0.2.0 with image 1.2.13.4 was non-functional due to #35, so most users won't have data to migrate.

### Contributors
- Thanks to [@ggiesen](https://github.com/ggiesen) for the detailed bug reports (#34, #35)

## [1.2.13.4] - 2026-02-20

### Added
- **Working logrotate** with cron daemon for automatic log rotation
- **gosu** for proper privilege dropping after starting cron
- **entrypoint.sh** to manage cron startup before supervisord

### Changed
- Container now starts as root to run cron, then drops to genieacs via gosu
- Logrotate config updated with `missingok` and `su genieacs genieacs` directives
- Removed unnecessary cron.daily scripts (dpkg, apt-compat) that blocked processing

### Fixed
- Fixed logrotate syntax error with brace expansion (#31)
- Fixed logrotate not running due to missing cron daemon

### Contributors
- Thanks to [@Rocket78](https://github.com/Rocket78) for implementing the working logrotate solution (#32)

## [1.2.13.2] - 2025-12-05

### Added
- **Git CLI** installed in Docker container for enhanced functionality
- **ServiceAccount** support in Helm chart with configurable creation
- **PodSecurityContext** and **SecurityContext** configurations for enhanced security
- **Liveness and Readiness probes** for better health monitoring
- **PodDisruptionBudget** support for high availability deployments
- **NodeSelector, Tolerations, and Affinity** support for advanced scheduling
- **GitHub Actions workflow** for automated Helm chart releases
- **Comprehensive documentation** with improved README and examples
- **Health checks** in docker-compose.yml for both GenieACS and MongoDB
- **Service profiles** in docker-compose.yml for optional services

### Changed
- **Version updated** to 1.2.13.2 (Docker container release)
- **Helm chart version** bumped to 0.1.1
- **Logrotate configuration** moved to `config/` directory for better organization
- **Deployment examples** reorganized from `genieacs-deploy-helmfile/` to `examples/` directory
- **Docker Compose** improved with better restart policies and health checks
- **Helm chart** enhanced with security best practices and production-ready configurations

### Fixed
- Fixed ingress template syntax error
- Fixed PVC template YAML formatting
- Fixed test-connection.yaml to use correct service name and port
- Fixed volumeMounts to only appear when persistence is enabled

### Security
- Container runs as non-root user (genieacs)
- Security contexts configured with least privilege
- Capabilities dropped to minimum required
- Read-only root filesystem option available


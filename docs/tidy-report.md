# Tidy report

Date: 2026-12-14
Repository: `GeiserX/genieacs-container`
Base commit: `f54b67d`

## Coverage

### Repository map

- Container image: [Dockerfile](../Dockerfile), [entrypoint.sh](../entrypoint.sh), [config/genieacs.logrotate](../config/genieacs.logrotate), [.hadolint.yaml](../.hadolint.yaml).
- Local stack and examples: [docker-compose.yml](../docker-compose.yml), [examples/helmfile.yaml](../examples/helmfile.yaml), [examples/genieacs.yaml](../examples/genieacs.yaml), [examples/genieacs-secrets.yaml](../examples/genieacs-secrets.yaml).
- Helm chart: [charts/genieacs/Chart.yaml](../charts/genieacs/Chart.yaml), [charts/genieacs/values.yaml](../charts/genieacs/values.yaml), [charts/genieacs/values.schema.json](../charts/genieacs/values.schema.json), and `charts/genieacs/templates/`.
- CI and release automation: `.github/workflows/*.yml`, `.github/scripts/chart-guard.sh`, `.github/scripts/chart-install.sh`, `.github/scripts/site-check.py`.
- Living documentation: [README.md](../README.md), [CLAUDE.md](../CLAUDE.md), [AGENTS.md](../AGENTS.md), [CHANGELOG.md](../CHANGELOG.md), `docs/*.md`, [zensical.toml](../zensical.toml).

### Exclusions

- `charts/genieacs/Chart.lock`: managed by `helm dependency update`.
- `.beads/`: Beads tracker metadata and shims, excluded from repo tidying.
- `.github/scripts/site-check.py`: shared template copied across GeiserX docs sites (header notes not to reformat).
- `docs/images/`: static visual assets.

### Lenses run

Correctness, Security, Dead weight, Build/CI/config, Repo hygiene, Dependencies, Naming and consistency, and Living documentation.

## Upstream version check

- Upstream GenieACS (`genieacs/genieacs`): latest release is `v1.2.16` (2026-03-29). The Dockerfile already builds `v1.2.16`.
- Base images: `node:24-bookworm` (Node 24 Active LTS, matching `debian:bookworm-slim` glibc) and `debian:bookworm-slim` with the eMudhra `ca-certificates` floor (`>= 20250419~deb12u2`).
- MongoDB: `mongo:9.0.4` in `docker-compose.yml` and `ci.yml` (required on Linux kernels 6.19 to 7.0.x per SERVER-121912 and SERVER-136848).

## Merged PRs

- PR #94 (`feat(docker): harden image, support non-root startup, fix logrotate, and add CI lint guards`): https://github.com/GeiserX/genieacs-container/pull/94. Released container image `v1.2.16.10`.
- PR #95 (`feat(helm): release chart 0.7.0, refresh docs, and add audit reports`): lands Helm chart `0.7.0`, updated `docker-compose.yml` and examples, refreshed living docs, and this report.

## Guards added and red proofs

1. **Hadolint CI job (`.github/workflows/ci.yml` + `.hadolint.yaml`)**
   - Red proof on baseline `Dockerfile`: reported `DL3015` (line 13, missing `--no-install-recommends`), `DL3059` (line 28, consecutive `RUN` layers), and `SC2015` (line 55, `A && B || C` construct).
   - After fix: `hadolint --ignore DL3008` exits `0` with zero warnings.
2. **ShellCheck CI job (`.github/workflows/ci.yml`)**
   - Guards `entrypoint.sh`, `.github/scripts/chart-guard.sh`, and `.github/scripts/chart-install.sh` on every pull request.
3. **Extended container smoke tests (`.github/workflows/ci.yml`)**
   - Added checks for CWMP (`:7547` returns `405`), FS (`:7567` responds), `logrotate -d /etc/logrotate.d/genieacs`, and non-root startup (`--user 999:999`).
   - Red proof for non-root startup: the old `entrypoint.sh` ran `service cron start` and `gosu genieacs` unconditionally and exited non-zero under `--user 999:999`.
4. **Helm chart production-knobs guard (`.github/scripts/chart-guard.sh`)**
   - Verifies `NetworkPolicy`, `startupProbe`, `ingress`, `imagePullSecrets`, `podAnnotations`, and `PodDisruptionBudget` mutual exclusion (`maxUnavailable` must not render alongside `minAvailable`) through `helm template` and `kubeconform -strict`.
   - Red proof: before the fix, setting `podDisruptionBudget.maxUnavailable=1` rendered both `minAvailable: 1` and `maxUnavailable: 1`, which Kubernetes rejects.

## Blocked units

None.

## Decisions list

1. **Bundled Bitnami MongoDB subchart image pin (`charts/genieacs/values.yaml`)**
   - Evidence: `mongodb.image.digest` pins MongoDB 8.3.11. `CLAUDE.md` marks MongoDB subchart configuration as "Ask First".
   - Acceptance criteria: owner decides whether to keep the current digest or move to a newer Bitnami MongoDB digest.
2. **Default pod `runAsUser` in Helm chart (`charts/genieacs/values.yaml`)**
   - Evidence: the chart defaults to `runAsUser: 0` so cron can run daily logrotate, while the image now supports `runAsNonRoot: true` and `runAsUser: 999`.
   - Acceptance criteria: owner decides whether a future major chart release (`1.0.0`) should switch the default to `runAsNonRoot: true` (disabling in-container cron by default).

## Contract inventory

### Before

- Exposed container ports: `7547` (CWMP), `7557` (NBI), `7567` (FS), `3000` (UI).
- Volumes: `/opt/genieacs/ext`, `/var/log/genieacs`.
- Default entrypoint behavior as root: start cron, drop to `genieacs` (uid `999`) via `gosu`, run `supervisord`.
- Required secrets: `GENIEACS_UI_JWT_SECRET` required in Compose and Helm chart (no default, placeholders refused).
- Helm chart services: `<release>-http`, `<release>-cwmp`, `<release>-nbi`, `<release>-fs`.
- Versioning: 4-part container tags (`v1.2.16.N`) and independent semver Helm chart tags (`genieacs-0.x.y`).

### After

- All ports, volumes, default root-to-gosu startup behavior, secret guards, Helm service names, and versioning rules remain unchanged.
- Additions are strictly backward-compatible: non-root startup path in `entrypoint.sh`, container `HEALTHCHECK`, `copytruncate`/`notifempty` in logrotate, and opt-in Helm values (`networkPolicy`, `startupProbe`, `imagePullSecrets`, `podAnnotations`, `podLabels`, `terminationGracePeriodSeconds`, `serviceAccount.automountServiceAccountToken`).
- Before and after contract inventories match.

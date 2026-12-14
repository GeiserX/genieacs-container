# User journey report

Date: 2026-12-14
Repository: `GeiserX/genieacs-container`
Commit walked: `d177a83` (container image) and Helm chart `0.7.0`

## Surfaces and personas

| Surface | Entry point | Origin | Personas |
| --- | --- | --- | --- |
| Docker image (`docker run`) | `docker build` / `drumsergio/genieacs:1.2.16.10` | README, Getting started | New user, self-hosting operator |
| Docker Compose | `docker-compose.yml` | README, Getting started | New user |
| GenieACS HTTP endpoints | Ports `3000` (UI), `7547` (CWMP), `7557` (NBI), `7567` (FS) | Configuration, Usage | New user, automation / agent |
| Helm chart | `charts/genieacs` (`helm lint`, `helm template`, `chart-guard.sh`, kind CI) | README, Getting started | Kubernetes operator |
| Docs site | `zensical build --strict` + `site-check.py` | README | All personas |

## Journey outcomes

| Journey | Persona | Surface | Outcome | Notes and time to first result |
| --- | --- | --- | --- | --- |
| Build image from source | Self-hosting operator | Docker build | Done | Built `genieacs:audit-test` (597 MB) on arm64 with zero Hadolint warnings. |
| Start stack with default root-to-gosu mode | New user | Docker + MongoDB 9.0.4 | Done | MongoDB ready in 2 s. UI answered HTTP `200` on `:3000` in 6 s. |
| Verify all four GenieACS services and DB persistence | Automation / agent | HTTP (UI, CWMP, NBI, FS) | Done | CWMP answered `405`, FS answered `404`, NBI `PUT /presets/sandbox-probe` returned `200`, NBI `GET` and `mongosh` confirmed persistence (`countDocuments = 1`). |
| Verify logrotate and built-in healthcheck | Self-hosting operator | Container runtime | Done | `logrotate -d /etc/logrotate.d/genieacs` succeeded. `wget --spider --quiet http://127.0.0.1:3000/` passed. |
| Graceful container shutdown | Self-hosting operator | Docker stop | Done | `docker stop -t 15` exited with code `0` in both root-to-gosu and non-root modes. |
| Run strictly non-root (`--user 999:999`) | Hardened operator | Docker + MongoDB 9.0.4 | Done | `entrypoint.sh` logged `skipping cron/logrotate`. UI ready in 4 s. CWMP (`405`), FS (`404`), and NBI readback all passed. |
| Lint and render Helm chart `0.7.0` | Kubernetes operator | `alpine/helm:3.17.3` | Done | `helm lint --strict` passed and default render refused missing secret. Production knobs (`NetworkPolicy`, `PDB` with `maxUnavailable`, `startupProbe`, `Ingress`, `imagePullSecrets`, `podAnnotations`, non-root `securityContext`) rendered cleanly. |
| Install Helm chart in kind cluster | Kubernetes operator | GitHub Actions (`chart.yml`) | Done | Verified in CI: Secret injection, UI `200`, `helm test`, and refused upgrade without secret. |

## Findings

### Fixed

1. **Non-root container execution failed (major)**
   - Evidence: `entrypoint.sh` ran `service cron start` and `exec gosu genieacs "$@"` unconditionally, failing under `--user 999:999` or Kubernetes `runAsNonRoot: true`.
   - Fix: PR #94 checks `id -u` and execs `"$@"` directly when non-root. Re-walked with `--user 999:999` and all four services passed.
2. **Logrotate did not reclaim active log files (major)**
   - Evidence: `config/genieacs.logrotate` lacked `copytruncate` and `notifempty`.
   - Fix: PR #94 added both options. Verified with `logrotate -d /etc/logrotate.d/genieacs`.
3. **PodDisruptionBudget rendered invalid dual fields (major)**
   - Evidence: setting `podDisruptionBudget.maxUnavailable=1` left default `minAvailable: 1` in the rendered manifest.
   - Fix: PR #95 makes `maxUnavailable` and `minAvailable` mutually exclusive in `poddisruptionbudget.yaml`, guarded by `chart-guard.sh`.
4. **Schema rejection of unquoted boolean annotation in `chart-guard.sh` (minor, caught during walk)**
   - Evidence: `--set 'podAnnotations.prometheus\.io/scrape=true'` parsed `true` as boolean against `values.schema.json`.
   - Fix: updated `chart-guard.sh` to use `--set-string`.

### Open / `NEEDS-FIX`

None.

## Unverified areas

- Local `docker compose` CLI was not installed on the test Mac (`docker: unknown command: docker compose`). The compose stack did not run through the compose plugin. Instead, the container runtime and MongoDB `9.0.4` were verified directly with `docker run` and a private Docker network.
- Real TR-069 hardware CPE inform (requires a physical router or ONT).

## What held

- Missing `GENIEACS_UI_JWT_SECRET` guard in the Helm chart refused rendering before touching any cluster.
- All four GenieACS services started cleanly on Node 24 + `debian:bookworm-slim` after pruning npm devDependencies.
- Clean `SIGTERM` shutdown (`exit 0`) worked in both default and non-root modes.

## What an agent cannot judge

How operators feel during first-time TR-069 setup, screen-reader accessibility of the upstream GenieACS web UI, real CPE firmware download behavior across vendor devices, and production load metrics.

## Your turn

Tell us where you paused, guessed, waited, or saw a result you did not trust.

# GenieACS Helm chart

This chart runs [GenieACS](https://genieacs.com), the open-source TR-069 (CWMP) Auto Configuration Server, on
Kubernetes. It installs the [`drumsergio/genieacs`](https://hub.docker.com/r/drumsergio/genieacs) image for
amd64 and arm64, one Service per GenieACS port, and MongoDB if you want it bundled.

The chart's `appVersion` is the image tag it installs: the GenieACS version plus a build number.

## Requirements

- A Kubernetes cluster and Helm 3.14 or newer.
- A default StorageClass, or `persistence.storageClass` (and `mongodb.persistence.storageClass`) set.
- A UI JWT secret. The chart has no default and stops with an error until you set one.
- For production, a MongoDB you run yourself. The bundled one is for evaluation.

## Install

Put the UI JWT secret in a Kubernetes Secret, then install:

```bash
helm repo add genieacs https://geiserx.github.io/genieacs-container
helm repo update

kubectl create namespace genieacs
kubectl create secret generic genieacs-ui-jwt --namespace genieacs \
  --from-literal=GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)"

helm install genieacs genieacs/genieacs --namespace genieacs \
  --set uiJwtSecret.existingSecret=genieacs-ui-jwt
```

Wait until both pods are ready, then open the console:

```bash
kubectl --namespace genieacs get pods
kubectl --namespace genieacs port-forward svc/genieacs-http 3000:3000
```

http://localhost:3000 runs a setup wizard on the first visit and creates the `admin` / `admin` login. Change
that password. `helm test genieacs --namespace genieacs` checks that the console answers.

### With your own MongoDB

Keep the connection string in a Secret:

```bash
kubectl create secret generic genieacs-mongodb --namespace genieacs \
  --from-literal=connectionString="mongodb://user:password@your-mongo-host:27017/genieacs?authSource=admin"

helm install genieacs genieacs/genieacs --namespace genieacs \
  --set uiJwtSecret.existingSecret=genieacs-ui-jwt \
  --set mongodb.enabled=false \
  --set externalMongodb.existingSecret=genieacs-mongodb
```

### Let devices reach it

Devices inform to the `genieacs-cwmp` Service on port 7547 and download files from `genieacs-fs` on port 7567.
Both are `ClusterIP` by default, so nothing outside the cluster reaches them. For example, with a load balancer:

```yaml
service_cwmp:
  type: LoadBalancer
service_fs:
  type: LoadBalancer
env:
  GENIEACS_FS_URL_PREFIX: http://<address of the genieacs-fs Service>:7567/
```

Without `GENIEACS_FS_URL_PREFIX`, GenieACS sends devices to port 7567 on the host name of the ACS URL, which is
wrong when the two Services have different addresses. Keep `genieacs-nbi` (port 7557) inside the cluster: that
API has no authentication.

## Values

Every key in `values.yaml`, with its default. The Service and pod names in this file assume a release called
`genieacs`.

### Image and pod

| Key | Default | Description |
|---|---|---|
| `image.repository` | `drumsergio/genieacs` | Image to run |
| `image.pullPolicy` | `IfNotPresent` | Pull policy |
| `image.tag` | `"1.2.16.11"` | Image tag, the same as `appVersion` |
| `imagePullSecrets` | `[]` | Pull secrets, for a private registry |
| `replicaCount` | `1` | Number of GenieACS pods. With more than one, use an access mode that several nodes can mount, or turn `persistence` off |
| `podAnnotations` | `{}` | Annotations on the pod |
| `podLabels` | `{}` | Extra labels on the pod |
| `terminationGracePeriodSeconds` | `30` | Seconds the pod gets to stop |
| `resources.limits.memory` | `4Gi` | Memory limit |
| `resources.requests.cpu` | `500m` | CPU request |
| `resources.requests.memory` | `2Gi` | Memory request |
| `nodeSelector` | `{}` | Node selector |
| `tolerations` | `[]` | Tolerations |
| `affinity` | `{}` | Affinity rules |

### Services and routes

| Key | Default | Description |
|---|---|---|
| `service_http.type` | `ClusterIP` | Service type of the web console |
| `service_http.port_http` | `3000` | Port of the web console |
| `service_cwmp.type` | `ClusterIP` | Service type of CWMP, the port devices inform to |
| `service_cwmp.port_cwmp` | `7547` | Port of CWMP |
| `service_nbi.type` | `ClusterIP` | Service type of the NBI REST API |
| `service_nbi.port_nbi` | `7557` | Port of the NBI |
| `service_fs.type` | `ClusterIP` | Service type of the file server |
| `service_fs.port_fs` | `7567` | Port of the file server |
| `ingress.enabled` | `false` | Create an Ingress for the web console |
| `ingress.className` | `""` | Ingress class |
| `ingress.annotations` | `{}` | Ingress annotations |
| `ingress.hosts` | `genieacs.local`, path `/`, `ImplementationSpecific` | Hosts and paths |
| `ingress.tls` | `[]` | TLS entries, each with `hosts` and `secretName` |
| `httpRoute.enabled` | `false` | Create a Gateway API HTTPRoute for the web console |
| `httpRoute.annotations` | `{}` | HTTPRoute annotations |
| `httpRoute.parentRefs` | `[]` | Gateways to attach to; required when enabled |
| `httpRoute.hostnames` | `[genieacs.local]` | Host names |
| `httpRoute.matches` | `PathPrefix` `/` | Request matches |

A port value sets the Service port and the port the pod is expected to listen on. GenieACS itself follows
`GENIEACS_UI_PORT`, `GENIEACS_CWMP_PORT`, `GENIEACS_NBI_PORT` and `GENIEACS_FS_PORT`, so if you change a port
value, set the matching variable under `env` to the same number, as a string: `"3001"` in a values file, or
`--set-string` on the command line.

### GenieACS settings

| Key | Default | Description |
|---|---|---|
| `uiJwtSecret.existingSecret` | `""` | Secret that holds `GENIEACS_UI_JWT_SECRET` (recommended) |
| `uiJwtSecret.existingSecretKey` | `GENIEACS_UI_JWT_SECRET` | Key in that Secret |
| `env.GENIEACS_CWMP_ACCESS_LOG_FILE` | `/var/log/genieacs/genieacs-cwmp-access.log` | CWMP access log |
| `env.GENIEACS_NBI_ACCESS_LOG_FILE` | `/var/log/genieacs/genieacs-nbi-access.log` | NBI access log |
| `env.GENIEACS_FS_ACCESS_LOG_FILE` | `/var/log/genieacs/genieacs-fs-access.log` | File server access log |
| `env.GENIEACS_UI_ACCESS_LOG_FILE` | `/var/log/genieacs/genieacs-ui-access.log` | Console access log |
| `env.GENIEACS_DEBUG_FILE` | `/var/log/genieacs/genieacs-debug.yaml` | Debug log |
| `env.GENIEACS_EXT_DIR` | `/opt/genieacs/ext` | Extension scripts directory |
| `envFrom` | `[]` | Load variables from Secrets or ConfigMaps |
| `extraEnvVars` | `[]` | Extra `env` entries, for example with `valueFrom` |

Add any other [GenieACS variable](https://docs.genieacs.com/en/latest/environment-variables.html) under `env`,
with the `GENIEACS_` prefix. The JWT secret can also be `env.GENIEACS_UI_JWT_SECRET` or an `extraEnvVars` entry.
Set it in one place only. A Secret listed under `envFrom` does not count.

### MongoDB

| Key | Default | Description |
|---|---|---|
| `mongodb.enabled` | `true` | Install the bundled MongoDB, for evaluation |
| `mongodb.image.digest` | `sha256:27749b557cac8a65cf5c271ce5061a04900f69a7bff273c33d8bd32890e5c1df` | MongoDB image, pinned because `bitnami/mongodb` publishes only `latest` |
| `mongodb.auth.enabled` | `false` | Turn on authentication in the bundled MongoDB. Set it at the first install |
| `mongodb.persistence.enabled` | `true` | Keep the database on a volume |
| `mongodb.persistence.size` | `8Gi` | Size of that volume |
| `externalMongodb.url` | `""` | Connection string, used when `mongodb.enabled` is `false` |
| `externalMongodb.existingSecret` | `""` | Secret with the connection string; wins over `url` |
| `externalMongodb.secretKey` | `connectionString` | Key in that Secret |

With authentication on, `mongodb.auth.rootPassword` sets the root password and `mongodb.auth.existingSecret`
names a Secret that has it under `mongodb-root-password`. With neither, one is generated. Other `mongodb.*`
values go to the
[Bitnami MongoDB chart](https://github.com/bitnami/charts/tree/main/bitnami/mongodb).

### Storage

| Key | Default | Description |
|---|---|---|
| `persistence.enabled` | `true` | Keep `/opt/genieacs/ext`, the extension scripts, on a volume |
| `persistence.accessModes` | `[ReadWriteOnce]` | Access modes of the volume |
| `persistence.size` | `5Gi` | Size of the volume |

`persistence.storageClass` picks a StorageClass; unset, the cluster's default is used.

### Security

| Key | Default | Description |
|---|---|---|
| `serviceAccount.create` | `true` | Create a ServiceAccount |
| `serviceAccount.annotations` | `{}` | Its annotations |
| `serviceAccount.name` | `""` | Its name; empty uses the release's name |
| `serviceAccount.automountServiceAccountToken` | `false` | Mount the API token; GenieACS does not use it |
| `podSecurityContext.fsGroup` | `999` | Group that owns the volume |
| `podSecurityContext.runAsNonRoot` | `false` | Refuse to start as root |
| `podSecurityContext.runAsUser` | `0` | User the pod starts as |
| `securityContext.allowPrivilegeEscalation` | `false` | Allow privilege escalation |
| `securityContext.capabilities.drop` | `[ALL]` | Capabilities dropped |
| `securityContext.capabilities.add` | `[SETUID, SETGID]` | Capabilities added, needed to drop from root to uid 999 |
| `securityContext.readOnlyRootFilesystem` | `false` | Read-only root filesystem |
| `securityContext.runAsNonRoot` | `false` | Refuse to start as root |
| `securityContext.runAsUser` | `0` | User the container starts as |
| `networkPolicy.enabled` | `false` | Create a NetworkPolicy: in on the four ports, out to DNS and port 27017 |
| `networkPolicy.ingress` | `[]` | Your ingress rules; they replace the default ones |
| `networkPolicy.egress` | `[]` | Your egress rules; they replace the default ones |

The container starts as root to run cron for log rotation, then runs GenieACS as uid 999. To run without root,
set `runAsNonRoot: true` and `runAsUser: 999` in both security contexts and `securityContext.capabilities.add`
to `[]`. Logs are then not rotated.

The default NetworkPolicy blocks connection requests from GenieACS to devices, and extension scripts that call
other hosts. Add those rules under `networkPolicy.egress`, together with DNS and MongoDB.

### Probes and disruption budget

| Key | Default | Description |
|---|---|---|
| `startupProbe.enabled` | `false` | Turn on the startup probe |
| `startupProbe.httpGet.path` | `/` | Path it requests |
| `startupProbe.httpGet.port` | `http` | Port it requests |
| `startupProbe.initialDelaySeconds` | `10` | Delay before the first check |
| `startupProbe.periodSeconds` | `5` | Time between checks |
| `startupProbe.timeoutSeconds` | `5` | Timeout of one check |
| `startupProbe.failureThreshold` | `30` | Failures before a restart |
| `livenessProbe.enabled` | `true` | Turn on the liveness probe |
| `livenessProbe.httpGet.path` | `/` | Path it requests |
| `livenessProbe.httpGet.port` | `http` | Port it requests |
| `livenessProbe.initialDelaySeconds` | `60` | Delay before the first check |
| `livenessProbe.periodSeconds` | `10` | Time between checks |
| `livenessProbe.timeoutSeconds` | `5` | Timeout of one check |
| `livenessProbe.failureThreshold` | `3` | Failures before a restart |
| `readinessProbe.enabled` | `true` | Turn on the readiness probe |
| `readinessProbe.httpGet.path` | `/` | Path it requests |
| `readinessProbe.httpGet.port` | `http` | Port it requests |
| `readinessProbe.initialDelaySeconds` | `30` | Delay before the first check |
| `readinessProbe.periodSeconds` | `10` | Time between checks |
| `readinessProbe.timeoutSeconds` | `5` | Timeout of one check |
| `readinessProbe.failureThreshold` | `3` | Failures before the pod stops getting traffic |
| `podDisruptionBudget.enabled` | `false` | Create a PodDisruptionBudget |
| `podDisruptionBudget.minAvailable` | `1` | Pods that must stay up. With one replica this blocks node drains |

Set `podDisruptionBudget.maxUnavailable` to use that instead of `minAvailable`.

## Upgrade

Read the [changelog](https://github.com/GeiserX/genieacs-container/blob/main/CHANGELOG.md) and back up MongoDB,
then:

```bash
helm repo update
helm upgrade genieacs genieacs/genieacs --namespace genieacs --reset-then-reuse-values
```

`--reset-then-reuse-values` takes the new chart's defaults, among them the new image tag, and keeps the values
you set. `--reuse-values` keeps the old defaults too, so the image does not move. With `--set` or `-f` and
neither flag, Helm forgets the values you do not repeat.

After you change the JWT secret in its Secret, restart the pods:
`kubectl --namespace genieacs rollout restart deployment/genieacs`.

## Uninstall

```bash
helm uninstall genieacs --namespace genieacs
```

This also deletes the volume claims of the bundled MongoDB and of the extension scripts. Back up first if you
want to keep your devices, presets and files. An external MongoDB and the Secrets you created stay.

## More

- [Documentation](https://geiserx.github.io/genieacs-container/): first device, configuration, troubleshooting
- [Source and issues](https://github.com/GeiserX/genieacs-container)

The chart is GPL-3.0-or-later. GenieACS is AGPL-3.0.

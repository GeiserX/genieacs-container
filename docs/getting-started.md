---
title: "Install GenieACS with Docker Compose or Kubernetes (Helm)"
description: "Install GenieACS and MongoDB step by step: Docker Compose, docker run with your own MongoDB, Ansible, or Helm and Helmfile on Kubernetes."
---

# Getting started

Pick the way that fits your host: [Docker Compose](#docker-compose) (GenieACS plus MongoDB on one host),
[`docker run`](#docker-run) against a MongoDB you already have, [Ansible](#ansible) to set up the Compose
stack on a server, or the [Helm chart](#kubernetes-with-helm) on Kubernetes, also through
[Helmfile](#helmfile). The image is `drumsergio/genieacs` on Docker Hub, for
amd64 and arm64.

## Docker Compose

You need Docker with the Compose plugin; `docker compose version` prints a version when it is there. On a
Linux server without Docker, Docker's own script installs both:

```bash
curl -fsSL https://get.docker.com | sh
```

The repository's `docker-compose.yml` runs GenieACS and MongoDB together. Fetch it and start the stack:

```bash
curl -fsSLO https://raw.githubusercontent.com/GeiserX/genieacs-container/main/docker-compose.yml
echo "GENIEACS_UI_JWT_SECRET=$(openssl rand -hex 32)" >> .env
docker compose up -d
```

This starts GenieACS (ports 7547, 7557, 7567 and 3000) and MongoDB (port 27017, inside the Compose network
only). GenieACS waits for MongoDB to report healthy, so the UI takes about 30 seconds to come up. What
working looks like: http://localhost:3000 opens the GenieACS UI, and `docker compose ps` shows `genieacs`
as `healthy`. The first visit shows the initialization wizard; accept its defaults, log in as `admin` / `admin`
and change the password. Then [point a device at it](first-device.md).

The `echo` line writes a random `GENIEACS_UI_JWT_SECRET`, which signs the UI login tokens, to `.env`.
The compose file has no default for it: without one, `docker compose up` stops with
`required variable GENIEACS_UI_JWT_SECRET is missing a value`.

!!! warning "Before you run it on a server that others can reach"
    The compose file publishes port 7557, the NBI, on every network interface, and that API has no
    authentication: anyone who reaches it can read and change every device. Docker's port rules also come
    before most host firewalls, `ufw` included. Change `"7557:7557"` to `"127.0.0.1:7557:7557"` in
    `docker-compose.yml`, or remove the line, then run `docker compose up -d` again. Turn on MongoDB
    authentication too; the commented lines in the file show how.

```bash
# View logs
docker compose logs -f genieacs

# Stop all services
docker compose down

# Stop and remove volumes
docker compose down -v
```

Two optional services sit behind profiles:

- `genieacs-sim`: a simulated CPE for testing, `docker compose --profile testing up -d`
- `genieacs-mcp`: the MCP server, `docker compose --profile mcp up -d`

If you write your own compose file, mount a volume on `/opt/genieacs/ext` only. A volume or bind mount on
`/opt` or `/opt/genieacs` can hide the GenieACS program files in the image, and then no service starts.

### Upgrading from `mongo:8.0`

Until November 2026 the compose file ran `mongo:8.0`. MongoDB from 8.0 on crashes on Linux kernels 6.19
through 7.0.13, so it stops at startup on them
([SERVER-121912](https://jira.mongodb.org/browse/SERVER-121912)). The 8.0 and 8.3 releases out today
(8.0.34, 8.3.13) also stop on kernels that already carry the fix but still report `7.0.0`, such as Ubuntu's
([SERVER-136848](https://jira.mongodb.org/browse/SERVER-136848)); 9.0.4 recognizes those and starts.
So the compose file now runs `mongo:9.0.4`. A kernel that really is between 6.19 and 7.0.13 has to be
upgraded to 7.0.14 or newer: no MongoDB from 8.0 on runs there.

MongoDB supports going from 8.0 straight to 9.0, and your existing volume keeps working. Going back to
7.0 does not: it refuses data written by 8.0. With MongoDB authentication on, add
`-u root -p <password> --authenticationDatabase admin` to the `mongodump` and `mongosh` commands below.

1. If `mongo:8.0` still starts on your host, back up and check the data's feature compatibility version
   (FCV):

   ```bash
   docker compose exec -T mongo mongodump --archive --db genieacs > genieacs-backup.archive
   docker compose exec mongo mongosh --quiet --eval \
     'db.adminCommand({getParameter: 1, featureCompatibilityVersion: 1})'
   ```

   It must say `8.0`. If it says `7.0` (a volume first created by `mongo:7.0`), raise it first:
   `db.adminCommand({setFeatureCompatibilityVersion: "8.0", confirm: true})`.
2. Change the `mongo` image to `mongo:9.0.4` (or fetch the new `docker-compose.yml`), then
   `docker compose up -d`. MongoDB 9.0 opens the data at FCV 8.0. Check that the console shows your
   devices and that they still inform before the next step.
3. Finish the upgrade. After this step, going back to `mongo:8.0` needs the backup.

   ```bash
   docker compose exec mongo mongosh --quiet --eval \
     'db.adminCommand({setFeatureCompatibilityVersion: "9.0", confirm: true})'
   ```

If `mongo:9.0.4` exits with `Wrong mongod version`, the data is still at FCV 7.0. Start that volume once
with `mongo:8.0` on a host whose kernel is older than 6.19 or 7.0.14 or newer, run step 1, then switch.

## Docker run

With a MongoDB you already run:

```bash
docker run -d \
  --name genieacs \
  -p 7547:7547 \
  -p 127.0.0.1:7557:7557 \
  -p 7567:7567 \
  -p 3000:3000 \
  -e GENIEACS_MONGODB_CONNECTION_URL=mongodb://your-mongo-host/genieacs \
  -e GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)" \
  -e GENIEACS_EXT_DIR=/opt/genieacs/ext \
  -v genieacs_ext:/opt/genieacs/ext \
  drumsergio/genieacs:1.2.16.11
```

Port 7557 is the NBI, which has no authentication, so this command opens it to the host itself only.

`your-mongo-host` must resolve from inside the container, so `localhost` does not work there. This command
makes a new JWT secret each time you run it, which logs everyone out; to recreate the container without
that, keep the value and pass the same one.

## Ansible

This playbook puts the same Compose stack on a server that already has Docker with the Compose plugin. It
needs the `community.docker` collection (`ansible-galaxy collection install community.docker`). Save it as
`genieacs.yml` and run `ansible-playbook -i <inventory> genieacs.yml`.

```yaml
- name: GenieACS and MongoDB with Docker Compose
  hosts: genieacs
  become: true
  tasks:
    - name: Create the project directory
      ansible.builtin.file:
        path: /opt/genieacs-compose
        state: directory
        mode: "0750"

    - name: Fetch docker-compose.yml, once
      ansible.builtin.get_url:
        url: https://raw.githubusercontent.com/GeiserX/genieacs-container/main/docker-compose.yml
        dest: /opt/genieacs-compose/docker-compose.yml
        mode: "0640"
        force: false

    - name: Keep the NBI, which has no authentication, on the host itself
      ansible.builtin.copy:
        dest: /opt/genieacs-compose/docker-compose.override.yml
        mode: "0640"
        content: |
          services:
            genieacs:
              ports: !override
                - "7547:7547"
                - "127.0.0.1:7557:7557"
                - "7567:7567"
                - "3000:3000"

    - name: Write a random UI JWT secret, once
      ansible.builtin.copy:
        content: "GENIEACS_UI_JWT_SECRET={{ lookup('ansible.builtin.password', '/dev/null', length=64, chars=['ascii_letters', 'digits']) }}\n"
        dest: /opt/genieacs-compose/.env
        mode: "0600"
        force: false
      no_log: true

    - name: Start the stack
      community.docker.docker_compose_v2:
        project_src: /opt/genieacs-compose
```

`force: false` keeps the compose file and the secret of the first run, with any change you made to them. The
override file replaces the port list of the compose file, whatever that says. `!override` needs Docker Compose
2.24.4 or newer. To move to a newer compose file, delete the one on the server and run the playbook again, then
repeat your own changes, such as MongoDB authentication.

To manage presets, provisions and devices with Ansible
once GenieACS runs, use the [genieacs-ansible](https://github.com/GeiserX/genieacs-ansible) collection.

## Kubernetes with Helm

### Install from the chart repository

Add the chart repository:

```bash
helm repo add genieacs https://geiserx.github.io/genieacs-container
helm repo update
```

Install GenieACS:

```bash
helm install genieacs genieacs/genieacs \
  --namespace genieacs \
  --create-namespace \
  --set env.GENIEACS_UI_JWT_SECRET=$(openssl rand -hex 32)
```

The chart has no default `GENIEACS_UI_JWT_SECRET`: without one, `helm install` and `helm upgrade` stop
before touching the cluster with `GENIEACS_UI_JWT_SECRET is not set` and the commands to make one. The
`--set` line above passes a random one. To keep it out of values files and the Deployment spec, put it in a
Secret and name that Secret instead:

```bash
kubectl create namespace genieacs
kubectl create secret generic genieacs-ui-jwt --namespace genieacs \
  --from-literal=GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)"

helm install genieacs genieacs/genieacs \
  --namespace genieacs \
  --set uiJwtSecret.existingSecret=genieacs-ui-jwt
```

What working looks like: `kubectl -n genieacs get pods` shows a `genieacs-...` pod and a
`genieacs-mongodb-...` pod, both `Running` and `1/1` within about two minutes (the readiness probe waits
30 s). Port-forward the console with `kubectl -n genieacs port-forward svc/genieacs-http 3000:3000` (the
chart's notes print the same command with local port 8080), then open http://localhost:3000 and run the
wizard. Devices reach the ACS through the `genieacs-cwmp` Service; expose it with a LoadBalancer or a TCP
route before a real CPE can inform.

This deploys GenieACS with a MongoDB instance included by default (no auth). To turn authentication on in
that MongoDB, set it at the first install; it does not apply to a database that already has data:

```bash
helm install genieacs genieacs/genieacs \
  --namespace genieacs \
  --create-namespace \
  --set mongodb.auth.enabled=true \
  --set mongodb.auth.rootPassword=$(openssl rand -base64 24) \
  --set env.GENIEACS_UI_JWT_SECRET=$(openssl rand -hex 32)
```

To use an external MongoDB (connection string inline):

```bash
helm install genieacs genieacs/genieacs \
  --namespace genieacs \
  --create-namespace \
  --set mongodb.enabled=false \
  --set externalMongodb.url=mongodb://your-mongo-host/genieacs \
  --set env.GENIEACS_UI_JWT_SECRET=$(openssl rand -hex 32)
```

To use an external MongoDB with the connection string sourced from a
Kubernetes Secret (recommended for production: keeps credentials out
of values files and out of the pod spec):

```bash
kubectl create namespace genieacs
kubectl create secret generic genieacs-mongodb \
  --namespace genieacs \
  --from-literal=connectionString="mongodb+srv://user:pass@cluster.example.net/genieacs?retryWrites=true"
kubectl create secret generic genieacs-ui-jwt \
  --namespace genieacs \
  --from-literal=GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)"

helm install genieacs genieacs/genieacs \
  --namespace genieacs \
  --set mongodb.enabled=false \
  --set externalMongodb.existingSecret=genieacs-mongodb \
  --set uiJwtSecret.existingSecret=genieacs-ui-jwt
```

This pattern integrates with External Secrets Operator, Sealed Secrets,
Vault, and operators that write connection details to a Kubernetes
Secret (MongoDB Atlas Operator, MongoDB Controllers for Kubernetes
(MCK), the Percona Operator).

> **Production note:** The bundled Bitnami MongoDB subchart is intended
> for development and evaluation only. For production deployments, run
> MongoDB separately — managed (MongoDB Atlas), operator-managed
> ([MCK](https://github.com/mongodb/mongodb-kubernetes),
> [Percona Operator for MongoDB](https://github.com/percona/percona-server-mongodb-operator)),
> or self-hosted — and point the chart at it using
> `externalMongodb.existingSecret`.

### Helmfile

The [examples directory](https://github.com/GeiserX/genieacs-container/tree/main/examples) has a complete
Helmfile deployment: the chart with its bundled MongoDB and MongoDB authentication on. It reads the UI JWT
secret from a Kubernetes Secret, so create that first:

```bash
git clone https://github.com/GeiserX/genieacs-container.git
cd genieacs-container

kubectl create namespace genieacs
kubectl create secret generic genieacs-ui-jwt --namespace genieacs \
  --from-literal=GENIEACS_UI_JWT_SECRET="$(openssl rand -hex 32)"

helmfile -f examples/helmfile.yaml -i apply
```

`-i` shows the changes and asks before it touches the cluster; leave it out in a pipeline. `apply` needs the
[helm-diff](https://github.com/databus23/helm-diff) plugin, which `helmfile init` installs.

`examples/genieacs-secrets.yaml` holds the MongoDB root password. Left empty, the subchart generates one. If
you set it, do not commit the real value in plain text: encrypt the file with
[helm-secrets](https://github.com/jkroepke/helm-secrets), and in `examples/helmfile.yaml` move it from
`values:` to a `secrets:` list. Helmfile decrypts only the files under `secrets:`.

### Upgrade and uninstall

```bash
helm repo update
helm upgrade genieacs genieacs/genieacs --namespace genieacs --reset-then-reuse-values
```

`--reset-then-reuse-values` (Helm 3.14 or newer) takes the new chart's defaults, among them the new image
tag, and keeps the values you set. `--reuse-values` keeps the old chart's defaults too, so the image does not
move. With `--set` or `-f` and neither flag, Helm forgets the values you do not repeat.

```bash
helm uninstall genieacs --namespace genieacs
```

This also deletes the volume claims of the bundled MongoDB and of the extension scripts, so the devices,
presets and files are gone with it. Back up first. An external MongoDB and the Secrets you created stay.

### Chart values

The chart values that matter are on [Configuration](configuration.md#helm-chart-values). The
[chart README](https://github.com/GeiserX/genieacs-container/blob/main/charts/genieacs/README.md) lists every
value with its default; the file itself is
[values.yaml](https://github.com/GeiserX/genieacs-container/blob/main/charts/genieacs/values.yaml).

---
title: "GenieACS default login, ports and URLs"
description: "The GenieACS default username and password are admin / admin, and the web UI is on port 3000. See every port, change the password or reset a lost one."
---

# Default login and ports

- **Web UI:** `http://<host>:3000`
- **Default username and password:** `admin` / `admin`, once you have run the setup wizard
- **ACS URL for your devices:** `http://<host>:7547/`

`<host>` is the machine that runs GenieACS, or `localhost` in a browser on that machine.

## Ports and addresses

| Port | Service | Address | Who connects | Login by default |
|---|---|---|---|---|
| 3000 | Web UI (`genieacs-ui`) | `http://<host>:3000` | You, in a browser | `admin` / `admin` after the wizard |
| 7547 | TR-069, also called CWMP (`genieacs-cwmp`) | `http://<host>:7547/` | Your routers and ONTs | None, any device is accepted |
| 7557 | REST API, the NBI (`genieacs-nbi`) | `http://<host>:7557/devices` | Your scripts and tools | None, and GenieACS has no setting to add one |
| 7567 | File server (`genieacs-fs`) | `http://<host>:7567/<file name>` | Devices that download firmware | None |

These are GenieACS's own defaults, and the image, the compose file and the Helm chart keep them. All four are
plain HTTP over TCP.

A browser is only useful on port 3000. Port 7547 answers it with `405 Method Not Allowed`, and port 7567
with 404 until you ask for a file that exists. Both answers mean that the service is running.

!!! warning "Keep port 7557 private"
    Anyone who reaches the NBI can read and change every device. They can also read the user list with its
    password hashes at `/users`. [Getting started](getting-started.md#docker-compose) shows how to open the
    port to the host only.

To use another port on the host, change the left number in `docker-compose.yml`. For example,
`"8080:3000"` puts the web UI on `http://<host>:8080`.

On Kubernetes, the four Services are reachable only inside the cluster by default.
`kubectl -n genieacs port-forward svc/genieacs-http 3000:3000` opens the web UI on `http://localhost:3000`.

## The first login

A new installation has no users, so `admin` / `admin` fails until you run the wizard:

1. Open `http://<host>:3000`. The initialization wizard appears.
2. Leave "Users, roles and permissions" ticked and click ABRACADABRA!. This creates the `admin` user.
3. Log in as `admin` / `admin`, then change the password.

Do this right after you start GenieACS. Until a user exists, anyone who opens port 3000 can run the wizard.

## Change the password

Log out, then click Change password on the login page. It asks for the username, the current password and the
new one. An administrator can also change any user's password under Admin > Users.

A new password does not end sessions that are already open. To log everyone out, change
`GENIEACS_UI_JWT_SECRET` in `.env` and run `docker compose up -d`.

If you use the MCP server from the compose file, put the new password in its `ACS_PASS` too.

## Reset a lost password

If another administrator can still log in, they can set a new password under Admin > Users. If not, write one
into MongoDB. Run this in the folder of `docker-compose.yml`. Type the new password after the first line and
press Enter. The terminal does not show it:

```bash
read -rs NEW_PASSWORD
```

```bash
docker compose exec -T -e NEW_PASSWORD="$NEW_PASSWORD" mongo mongosh --quiet genieacs --eval '
const c = require("crypto");
const salt = c.randomBytes(64).toString("hex");
const password = c.pbkdf2Sync(process.env.NEW_PASSWORD, salt, 10000, 128, "sha512").toString("hex");
const r = db.users.updateOne({_id: "admin"}, {$set: {salt, password}});
db.cache.deleteOne({_id: "ui-local-cache-hash"});
print(r.matchedCount ? "password changed" : "there is no user called admin");
' < /dev/null
unset NEW_PASSWORD
```

The new password works within five seconds. The command changes only that user's password, so roles, other
users and devices stay as they are. With MongoDB authentication on, add
`-u root -p <password> --authenticationDatabase admin` after `--quiet`.

If it prints `there is no user called admin`, list the usernames, then put the right one in place of `admin`:

```bash
docker compose exec -T mongo mongosh --quiet genieacs --eval 'db.users.find({}, {roles: 1})'
```

## When the login fails

| What you see | Why | What to do |
|---|---|---|
| `Incorrect username or password` with `admin` / `admin` | The wizard has not run, or somebody changed the password | Open `http://<host>:3000` again. If the wizard appears, run it. If not, [reset the password](#reset-a-lost-password) |
| `UI_JWT_SECRET is not set` | The container started without `GENIEACS_UI_JWT_SECRET` | Set it, as [Getting started](getting-started.md#docker-run) shows, and create the container again |
| You are logged out each time you recreate the container | The secret changes each time | Keep one value in `.env` or in a Kubernetes Secret |
| Port 3000 does not answer | GenieACS is still starting, or cannot reach MongoDB | See [Troubleshooting](troubleshooting.md#the-console-does-not-open) |

## The username and password on the router

The TR-069 page of a router often asks for an ACS username and password. These are not the web UI login.
GenieACS accepts any device by default, so leave both empty. To make devices log in, set `cwmp.auth` under
Admin > Config, as the
[GenieACS documentation](https://docs.genieacs.com/en/latest/cpe-authentication.html) describes.

Next: [connect your first device](first-device.md).

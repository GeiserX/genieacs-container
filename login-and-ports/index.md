# Default login and ports

- **Web UI:** `http://<host>:3000`
- **Default username and password:** `admin` / `admin`, once you have run the setup wizard
- **ACS URL for your devices:** `http://<host>:7547/`

`<host>` is the machine that runs GenieACS, or `localhost` in a browser on that machine.

## Ports and addresses

| Port | Service | Address | Who connects | Login by default |
| --- | --- | --- | --- | --- |
| 3000 | Web UI (`genieacs-ui`) | `http://<host>:3000` | You, in a browser | `admin` / `admin` after the wizard |
| 7547 | TR-069, also called CWMP (`genieacs-cwmp`) | `http://<host>:7547/` | Your routers and ONTs | None, any device is accepted |
| 7557 | REST API, the NBI (`genieacs-nbi`) | `http://<host>:7557/devices` | Your scripts and tools | None, and GenieACS has no setting to add one |
| 7567 | File server (`genieacs-fs`) | `http://<host>:7567/<file name>` | Devices that download firmware | None |

These are GenieACS's own defaults, and the image, the compose file and the Helm chart keep them. All four are plain HTTP over TCP.

A browser is only useful on port 3000. Port 7547 answers it with `405 Method Not Allowed`, and port 7567 with 404 until you ask for a file that exists. Both answers mean that the service is running.

> [!WARNING]
>
> **Keep port 7557 private**
>
> Anyone who reaches the NBI can read and change every device. They can also read the user list with its password hashes at `/users`. [Getting started](<https://geiserx.github.io/genieacs-container/getting-started/index.md#docker-compose>) shows how to open the port to the host only.

To use another port on the host, change the left number in `docker-compose.yml`. For example, `"8080:3000"` puts the web UI on `http://<host>:8080`.

On Kubernetes, the four Services are reachable only inside the cluster by default. `kubectl -n genieacs port-forward svc/genieacs-http 3000:3000` opens the web UI on `http://localhost:3000`.

## The first login

A new installation has no users, so `admin` / `admin` fails until you run the wizard. Until then, anyone who opens port 3000 can run it. The web UI is also plain HTTP, so others on the network can read a password that you type.

If people you do not trust can reach the server, open port 3000 to the server only, before you start GenieACS. Change `"3000:3000"` to `"127.0.0.1:3000:3000"` in `docker-compose.yml`. If you use the [Ansible playbook](<https://geiserx.github.io/genieacs-container/getting-started/index.md#ansible>), change that line in the playbook, because its override file replaces the port list. Then open an SSH tunnel from your computer, and use `localhost` as the `<host>` below:

```
ssh -L 3000:127.0.0.1:3000 <user>@<server>
```

1. Open `http://<host>:3000`. The initialization wizard appears.
2. Leave "Users, roles and permissions" ticked and click ABRACADABRA!. This creates the `admin` user.
3. Log in as `admin` / `admin`, then change the password.

For daily use from other computers, put a reverse proxy with HTTPS in front of the web UI.

## Change the password

Log out, then click Change password on the login page. It asks for the username, the current password and the new one. An administrator can also change any user's password under Admin \> Users.

A new password does not end sessions that are already open. To log everyone out, change `GENIEACS_UI_JWT_SECRET` in `.env`. Stay logged in with one browser, to check the result. A value in your shell wins over `.env`, so clear it before you start GenieACS again:

```
unset GENIEACS_UI_JWT_SECRET
docker compose up -d
```

Then reload the page in that browser. If it asks you to log in, the old sessions have ended.

If you use the MCP server from the compose file, put the new password in its `ACS_PASS` too.

## Reset a lost password

If another administrator can still log in, they can set a new password under Admin \> Users. If not, write one into MongoDB. Run this in the folder of `docker-compose.yml`. It asks for the new password and does not show it:

```
docker compose exec mongo mongosh --quiet genieacs --eval '
const c = require("crypto");
const text = passwordPrompt();
const salt = c.randomBytes(64).toString("hex");
const password = c.pbkdf2Sync(text, salt, 10000, 128, "sha512").toString("hex");
const r = db.users.updateOne({_id: "admin"}, {$set: {salt, password}});
db.cache.deleteOne({_id: "ui-local-cache-hash"});
print(r.matchedCount ? "password changed" : "there is no user called admin");
'
```

The new password works within five seconds. The command changes only that user's password, so roles, other users and devices stay as they are. With MongoDB authentication on, add `-u root --authenticationDatabase admin` after `--quiet`. It then asks for the MongoDB password first, and for the new GenieACS password second.

If it prints `there is no user called admin`, list the usernames, then put the right one in place of `admin`:

```
docker compose exec -T mongo mongosh --quiet genieacs --eval 'db.users.find({}, {roles: 1})'
```

## When the login fails

| What you see | Why | What to do |
| --- | --- | --- |
| `Incorrect username or password` with `admin` / `admin` | The wizard has not run, or somebody changed the password | Open the web UI again. If the wizard appears, run it as in [The first login](<#the-first-login>). If not, [reset the password](<#reset-a-lost-password>) |
| `UI_JWT_SECRET is not set` | The container started without `GENIEACS_UI_JWT_SECRET` | Set it, as [Getting started](<https://geiserx.github.io/genieacs-container/getting-started/index.md#docker-run>) shows, and create the container again |
| You are logged out each time you recreate the container | The secret changes each time | Keep one value in `.env` or in a Kubernetes Secret |
| Port 3000 does not answer | GenieACS is still starting, or cannot reach MongoDB | See [Troubleshooting](<https://geiserx.github.io/genieacs-container/troubleshooting/index.md#the-console-does-not-open>) |

## The username and password on the router

The TR-069 page of a router often asks for an ACS username and password. These are not the web UI login. GenieACS accepts any device by default, so leave both empty. To make devices log in, set `cwmp.auth` under Admin \> Config, as the [GenieACS documentation](<https://docs.genieacs.com/en/latest/cpe-authentication.html>) describes.

Next: [connect your first device](<https://geiserx.github.io/genieacs-container/first-device/index.md>).

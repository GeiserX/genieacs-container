---
title: "Build the GenieACS Docker image from source"
description: "Build the GenieACS image yourself with docker build or buildx for amd64 and arm64, see how releases are made, and send a pull request."
---

# Development

## Building the image

To build the Docker image locally:

```bash
docker build -t genieacs:dev .
```

For a multi-architecture build:

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t genieacs:dev .
```

A multi-platform build is not loaded into the local image store; it stays in the BuildKit cache unless you
add `--push` with a tag in your own registry.

Releases are not built by hand. When `Dockerfile`, `entrypoint.sh` or `config/` change on `main`, the
`CI, Release & Docker Publish` workflow builds amd64 and arm64, pushes `drumsergio/genieacs:<version>`
(the upstream version plus a build number, for example `1.2.16.11`) and creates the GitHub release. A
manual run (`workflow_dispatch`) can set `version_override`, which replaces that version.

## Contributing

Pull requests are welcome. Fork the repo, create a branch, make your change, and open a PR against `main`. CI runs ShellCheck, Hadolint, a container smoke test (default and non-root modes), Helm chart validation, and a strict docs build on every PR. A chart change releases when it lands on `main`. Report bugs on the
[issue tracker](https://github.com/GeiserX/genieacs-container/issues). Security problems follow the
[security policy](https://github.com/GeiserX/genieacs-container/blob/main/SECURITY.md).

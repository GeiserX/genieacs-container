---
title: "Hosting, hardware and monitoring for a GenieACS server"
description: "Compare VPS hosts, homelab hardware and uptime monitoring that suit a GenieACS and MongoDB server, with the discount codes that apply."
---

# Useful tools & discounts

Tools and discounts that pair well with genieacs-container, from a server for the ACS and MongoDB to the homelab hardware and uptime monitoring around it.

## Hosting and hardware

| Tool | How it helps | Discount / code |
|---|---|---|
| [Hostinger VPS](https://www.hostinger.com/vps-hosting?REFERRALCODE=ZETQINFOOMAB) | A Docker-ready Linux VPS to run GenieACS and MongoDB with the [compose file](getting-started.md) | **Up to 20% off** your first 12+ month plan for new customers (code `ZETQINFOOMAB`) |
| [Webdock](https://webdock.io/?via=d447af) | A European Linux VPS for Docker stacks, a second choice for hosting the ACS | — |
| [Unraid](https://unraid.net/pricing?via=b4de8c) | NAS and Docker/VM OS to host the ACS and MongoDB on your own homelab server; GenieACS installs from the Community Applications tab via `GeiserX/docker-templates` | — |
| [Seeed Studio](https://www.seeedstudio.com/?ref=z9chjIn) | Homelab networking hardware: mini PCs and single-board computers to host the ACS at home, Home Assistant Green for [genieacs-ha](https://github.com/GeiserX/genieacs-ha), and sensors | Seeed's current promotions |
| [Better Stack](https://betterstack.com/?ref=b-kcns) | Uptime monitoring for the ACS endpoints (CWMP, NBI, UI), with alerts and a status page | — |

> **VPS security note:** The GenieACS NBI (port `7557`) has no built-in authentication. Before starting Compose on a public VPS, bind port `7557` to host loopback (`127.0.0.1:7557:7557`) and reach it over an SSH tunnel, or bind it to the VPS's private-network interface and restrict access to trusted clients with a firewall.

## Companion projects

- **[CashPilot](https://github.com/GeiserX/CashPilot)**: another GeiserX project, a self-hosted dashboard that puts idle homelab hardware to work.
- All curated tools and discounts across GeiserX projects: **[geiserx.github.io/referrals](https://geiserx.github.io/referrals/)**.

## Support

If genieacs-container saved you time, a star on [GitHub](https://github.com/GeiserX/genieacs-container) helps other people find the project. You can also back the work directly on [GitHub Sponsors](https://github.com/sponsors/geiserx) or [Buy Me a Coffee](https://www.buymeacoffee.com/geiser).

<sub>Some links on this page may be affiliate links — if you use them, the author may earn a small commission at no extra cost to you, which helps keep genieacs-container maintained.</sub>

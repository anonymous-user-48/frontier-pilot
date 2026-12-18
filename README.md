# Frontier Pilot — Early Access

A Titanfall-inspired mobile FPS built in **Godot 4.5.2**: wall-running,
sliding, double-jumping pilot movement, a loadout system with attachments,
four selectable pilot skins, wave-based enemy AI, and multiplayer.

## Multiplayer

- **Online lobbies (Epic Online Services)** — create a lobby and share the
  6-character join code, join by code, or browse open lobbies. Up to 8
  players, anonymous device-ID login (no Epic account needed for players),
  NAT traversal with relay fallback via the EOSG plugin.
- **LAN / IP fallback** — host or join by IP on the same Wi-Fi (ENet,
  UDP 24565).

Matches are player-hosted: the host phone is authoritative for health,
death, and respawn.

## Controls

- **Touch** — dual-stick with on-screen buttons; layout is customizable.
- **Controller** — Titanfall 2-style layout with remapping (tested with an
  EasySMX X05).

## Building

Open the project in Godot 4.5.2 and export for Android (arm64, Gradle build).

Online play needs Epic Online Services credentials from your own product in
the [Epic Developer Portal](https://dev.epicgames.com/portal). The Product,
Sandbox, Deployment, and Client IDs in `scripts/eos_config.gd` /
`project.godot` belong to the original product; the **Client Secret is a
placeholder** (`PASTE_CLIENT_SECRET_HERE`) and must be filled in from the
portal (Product Settings → Clients) before online lobbies will work. LAN/IP
play works without it.

## Credits

See [CREDITS.md](CREDITS.md).

Note: the EOSG Linux desktop libraries
(`addons/epic-online-services-godot/bin/linux/`) are not in this repo
(they exceed GitHub's web upload size limit) and are not needed for
Android builds. To run the project on Linux desktop, re-download the
EOSG 3.1.0 plugin release and restore that folder.

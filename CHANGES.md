# Changes from upstream

Based on [lharries/whatsapp-mcp](https://github.com/lharries/whatsapp-mcp) at commit `7d6a06d` (MIT, see `LICENSE`).

## whatsapp-bridge

- **Updated `go.mau.fi/whatsmeow` to the latest version.** The pinned March 2025
  version is rejected by WhatsApp with `Client outdated (405)`. Calls whose
  signature changed now pass a `context.Context`.
- **Contact names for individual chats.**
  - Name is picked from full name, first name, business name, then push name
    (upstream used full name only).
  - `@lid` addresses are mapped to phone numbers (and back) to find the contact.
  - When no name is known, `@lid` chats show `+<phone>` instead of the raw ID.
  - Chats stored with only a number/ID as name are refreshed on connect, after
    app-state sync, and on contact/push-name/business-name events.
- **Sent messages are stored.** Messages sent through the bridge API (text and
  media) are saved as outgoing messages and bump the chat's last activity.
  WhatsApp doesn't echo them back as events, so upstream never stored them.
  Messages sent to a phone number go into the contact's existing `@lid` chat.
- **REST API listens on `127.0.0.1:8080` by default** (upstream: all
  interfaces, no auth). Override with `BRIDGE_ADDR`.
- **QR as PNG.** If `QR_PNG_PATH` is set, the login QR is also written to that
  file as a PNG (useful when the terminal QR can't be scanned).

## whatsapp-mcp-server

- `WHATSAPP_DB_PATH` and `WHATSAPP_API_BASE_URL` env vars override the database
  path and bridge URL.

## Deployment

- `deploy/whatsapp-bridge.service` and `deploy/install.sh` run the bridge as a
  systemd service. Guide (Indonesian): `docs/DEPLOY-VPS.md`.
- `deploy/server-setup.sh`: first-boot setup for a fresh Ubuntu server, used as
  Oracle Cloud cloud-init or Google Cloud startup script (arm64 or amd64; runs
  once, then a marker file makes later boots skip it).

## Network hosts needed

When running behind an allowlist: `web.whatsapp.com`, `mmg.whatsapp.net` and the
media CDN hosts (`*.cdn.whatsapp.net`, e.g. `media-iad3-1.cdn.whatsapp.net`).

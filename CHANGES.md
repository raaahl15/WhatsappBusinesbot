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
- **QR as PNG.** If `QR_PNG_PATH` is set, the login QR is also written to that
  file as a PNG (useful when the terminal QR can't be scanned).

## Network hosts needed

When running behind an allowlist: `web.whatsapp.com`, `mmg.whatsapp.net` and the
media CDN hosts (`*.cdn.whatsapp.net`, e.g. `media-iad3-1.cdn.whatsapp.net`).

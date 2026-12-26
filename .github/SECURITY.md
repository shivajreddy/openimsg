# Security

openimsg handles private messages and credentials, so please report security problems privately.

[Report a vulnerability](https://github.com/shivajreddy/openimsg/security/advisories/new) and include the version, what an attacker could do, and the steps to reproduce it. Use made-up messages and accounts. Please don't open a public issue until a fix is available.

Fixes go into the latest release.

## How openimsg protects your data

- **Windows app:** server addresses and credentials stay in memory until you disconnect. Messages are never written to disk in the BlueBubbles and relay modes. Connections use HTTPS with Windows certificate checks, or `127.0.0.1` for an SSH tunnel. Redirects are refused, so credentials can't be forwarded to another server.
- **Mac relay:** it listens only on the Mac itself, needs a random token that only your Mac user can read, and rejects requests from browsers. It accepts four kinds of request (list chats, read recent messages, check for changes, send text to an existing chat) and can't run commands or read files for a client.
- **Direct:** account keys stay in the helper process and the profile folder you chose. The helper opens no network port.

## Outside openimsg's control

Problems in [BlueBubbles](https://github.com/BlueBubblesApp), [openclaw/imsg](https://github.com/openclaw/imsg) or [ehmo/imsg](https://github.com/ehmo/imsg) belong with those projects. If you're not sure where a problem lies, report it here.

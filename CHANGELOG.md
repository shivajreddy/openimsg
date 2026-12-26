# Changelog

## 0.1.0

The first release of openimsg, a small, native iMessage client for Windows.

- **Read and reply** to your recent chats, including groups, from a 1 MB app with no browser engine.
- **Connect your way:** through a BlueBubbles server, the included Mac relay, or directly from your PC.
- **Try it first** with the offline demo. It needs no account and sends nothing.
- **Work from the keyboard:** Ctrl+F searches, Enter sends, F5 refreshes, and F6 shows plain text for copying and screen readers.
- **Keep your draft** when a send can't be confirmed, so you can check before you try again.

### Downloads

| File | For |
| --- | --- |
| `openimsg-windows-x64.zip` | 64-bit Windows 10 (version 1809) or later, and Arm PCs with Windows 11. Extract it all and open `openimsg.exe`. |
| `openimsg-relay-macos-arm64.tar.gz` | The optional relay, for Apple Silicon Macs. |
| `openimsg-relay-macos-intel.tar.gz` | The optional relay, for Intel Macs. |

New here? Start with the [README](https://github.com/shivajreddy/openimsg#readme).

### Good to know

- openimsg handles text in existing chats. It doesn't start new chats, send photos or files, add reactions, or show notifications.
- The Windows app isn't code-signed and the relay isn't notarized. The guides explain what you'll see and how to verify the files.
- Automated tests can't send real iMessages. If a real send doesn't work with your setup, please [open an issue](https://github.com/shivajreddy/openimsg/issues/new/choose).
- Direct mode carries a risk to your Apple Account. Read [the guide](https://github.com/shivajreddy/openimsg/blob/main/docs/direct.md) before you use it.

<p align="center"><img src="assets/open-imsg.png" alt="" width="112" height="112"></p>
<h1 align="center">openimsg</h1>

A lightweight, experimental iMessage client for Windows. The native UI and connection adapters are written in [Blood](https://github.com/anomalyco/blood) using Win32, GDI and WinHTTP.

| Connection | What you need |
| --- | --- |
| **BlueBubbles** | An existing BlueBubbles server on a Mac and its server password. |
| **[openimsg relay](#run-the-openimsg-relay-on-a-mac)** | The included Go server on a Mac. Multiple Windows clients can share one signed-in Messages account. |
| **Direct** | An authorized `ehmo/imsg` profile for live use, or just the bundled sample for offline preview. |

A Mac relay reads conversations from Messages and sends replies on your behalf. Both relay modes require the Mac to stay awake, online and signed in. Direct runs an independent iMessage client on Windows.

## Try it on Windows

[Build the client](#build-and-verify) and run `dist\openimsg.exe`. If you have the `openimsg-win64.zip` package, extract the whole archive so that `direct\` stays next to `openimsg.exe`. **Try offline demo** simulates replies in the UI and discards changes when you leave a conversation.

### Direct · experimental Windows backend

1. Select **Direct**, leave the profile folder blank and click **Preview offline**. This opens two synthetic chats through the actual `ehmo/imsg` store reader. Sending is disabled. **F6** opens a selectable transcript.
2. If you already have an authorized [ehmo/imsg v0.1.1](https://github.com/ehmo/imsg/releases/tag/v0.1.1) test profile, enter its **local folder path** containing `store.json`. **Preview offline** reads a snapshot without connecting to Apple or writing to the profile. Pressing Enter in the folder field also previews it.
3. **Connect live** starts the Windows helper's network session. It requires an existing registration and a default handle in the profile's `config.json`. It can update the profile and store messages on disk. Use a private folder accessible only to you. Keep other instances of `imsg` closed while connected; the profile lock only coordinates openimsg and its earlier versions.

**Account risk:** BlueBubbles credentials cannot activate Direct. The app does not register Apple accounts or renew registrations. [Upstream reports](https://github.com/ehmo/imsg/tree/v0.1.1#hardware-trust-requirement) that registration needs Apple hardware periodically (roughly every 90 days) and can trigger account blocks. Keep device security protections enabled. If you don't have a trusted test profile, use the preview or your existing BlueBubbles server. Never share the profile or its keys.

The [Blood backend](client/direct.blood) manages `direct\openimsg-direct.exe` over private stdin/stdout pipes. The [Rust driver](direct/driver.rs) uses the upstream `LocalStore` and messaging APIs. The client passes message text over the pipe, keeps the helper out of the other modes and opens no listening port. The profile contains sensitive account state, which stays in the helper. Upstream publishes Linux and macOS builds; this Windows build is experimental.

Direct displays local history and checks for incoming events every second while live. Text replies are limited to existing, unambiguous one-to-one `mailto:` and `tel:+` chats. Groups and other identifiers are read-only. It doesn't import iCloud or Mac history, send carrier SMS, or confirm final delivery. If the session fails, check delivery before reconnecting or retrying. The helper loads the entire local store into memory; it rejects stores larger than 32 MiB at startup.

### BlueBubbles or openimsg relay

Select **BlueBubbles**, enter the Mac server's HTTPS origin (for example `https://mac.example.com:1234`) and the **BlueBubbles server password**. This is separate from your Apple Account password. In relay modes, openimsg doesn't import credentials, read the installed client's database or save conversation history to disk. Enter the connection details again on each launch.

For both relay modes, only HTTPS and `http://127.0.0.1:port` are accepted. Use a trusted certificate or forward a local port through SSH. For example, if BlueBubbles serves plain HTTP on port 1234 on the Mac, run `ssh.exe -N -L 127.0.0.1:1234:127.0.0.1:1234 user@mac.local` and enter `http://127.0.0.1:1234`. Verify the Mac's SSH host key on first use. BlueBubbles [requires a query parameter](https://github.com/BlueBubblesApp/bluebubbles-server/blob/v1.9.12/packages/server/src/server/api/http/api/v1/middleware/authMiddleware.ts) for its password. Avoid proxies that log query strings. The client disables redirects and uses Windows certificate verification.

### Controls and limits

- **Ctrl+F** filters the loaded conversations. In a narrow window, **Chats** returns to the list. **Enter** sends a single-line reply. **F5** refreshes.
- Scroll with the mouse wheel or **Page Up / Page Down**. **F6** toggles a selectable, read-only text view for copying, keyboard navigation and screen readers.
- The client keeps up to 80 conversations and the latest 60 messages of the open conversation. BlueBubbles mode combines chats from the 100 latest messages with the server's first 80 chat records. An older thread outside both sets won't appear. The openimsg relay uses the Mac's 80 most recent chats.
- Both Mac relay modes support text replies to existing chats, including groups. The Mac controls delivery and service selection; an existing SMS thread can send carrier messages. No new chats, media transfer, reactions, notifications, read receipts or older-history paging. Empty or non-text messages get a placeholder.
- The client checks for changes every 2.5 seconds on BlueBubbles and every second on the openimsg relay. It also refreshes periodically to reconcile edits or missed events. Network I/O runs off the UI thread. Responses are capped at 4 MiB.
- If a send is unconfirmed, the draft remains. Check Messages before retrying to avoid a duplicate. Closing openimsg discards drafts.

## Run the openimsg relay on a Mac

This is optional if BlueBubbles already works. `openimsgd` uses the [openclaw/imsg JSON-RPC interface](https://github.com/openclaw/imsg/blob/v0.22.3/docs/rpc.md) for read-only database access, change notifications and Messages.app automation. This is a separate project from `ehmo/imsg`. Use macOS 14+ with Messages signed in. Leave System Integrity Protection enabled.

1. [Build from source](#build-and-verify) or extract `openimsgd-macos-arm64.tar.gz` (Apple Silicon) or `openimsgd-macos-intel.tar.gz` (Intel) on the Mac. Each package contains `openimsg/openimsgd` and `openimsg/Start openimsg.command`. These builds aren't notarized.
2. Install [imsg](https://github.com/openclaw/imsg/releases/tag/v0.22.3) (`brew install steipete/tap/imsg`). The interface was checked against 0.22.3. Give the terminal running the relay **Full Disk Access** under System Settings → Privacy & Security, then quit and reopen the terminal. This is a broad permission; use a trusted terminal. Allow Automation → Messages on the first send. Contacts is optional. [Permission details](https://github.com/openclaw/imsg/blob/v0.22.3/docs/permissions.md).
3. Open **Start openimsg.command** in the extracted folder. It checks `imsg` and database access without sending a message or printing conversations, then starts `openimsgd`. If you built from source, run `./openimsgd` from your build directory.
4. Leave the relay running. It binds to `127.0.0.1:8787` only and prints the path to its private bearer token (mode `0600`). For a fresh install, copy the token in another Mac terminal with `pbcopy < "$HOME/Library/Application Support/openimsg/token"`. Upgrades reuse `~/Library/Application Support/Wisp/token` if the new configuration folder doesn't exist. Use the path printed at startup. Anyone with the token **and** access to the relay can read and send messages for this account. To revoke all clients, stop the relay, remove the active token file and restart.
5. For SSH access enable Remote Login for the intended Mac user. In Windows PowerShell, substitute the actual Mac user and hostname, then leave the tunnel open:

   ```powershell
   ssh.exe -N -L 127.0.0.1:8787:127.0.0.1:8787 user@mac.local
   ```

6. In the Windows app select **openimsg relay**, keep `http://127.0.0.1:8787`, paste the token and connect. Repeat the tunnel and connection steps for each Windows PC. The Mac must remain awake, online and signed in. Stop the relay with Ctrl+C. If `imsg` exits, restart the relay.

The server accepts only authenticated POSTs for chat lists, bounded message history, change checks and text replies. It verifies a chat's identity before sending. It does not expose the underlying RPC interface or accept arbitrary file paths. Its API is a small subset for openimsg; the official BlueBubbles client still needs its own server.

## Windows project research · 26 December 2026

This comparison uses published releases, distribution files and upstream documentation. Third-party clients were not benchmarked under identical conditions.

| Project | Evidence and fit |
| --- | --- |
| **[BlueBubbles desktop 2.1.6](https://github.com/BlueBubblesApp/bluebubbles-app/releases/tag/v2.1.6%2Bdesktop.96)** · Nov 3 | The [1.9.12 Mac server](https://github.com/BlueBubblesApp/bluebubbles-server/releases/tag/v1.9.12) offers the REST operations openimsg needs. Keep the full client available for media and advanced features. |
| **[ehmo/imsg 0.1.1](https://github.com/ehmo/imsg/releases/tag/v0.1.1)** · Dec 23 | Independent Rust protocol client used by Direct. Built from the pinned source on Windows and tested against synthetic local stores. Live registration and messaging remain unverified. |
| **[BluePill 1.3.1](https://github.com/nertwork/bluepill/releases/tag/v1.3.1)** · Dec 24 | Most interesting lightweight alternative to try. It ships a Win64 installer and [describes](https://github.com/nertwork/bluepill) a Qt 6 client compatible with BlueBubbles 1.9.x. Its approximately 48 MB RSS figure is a project claim, unverified on this PC. |
| **[LiveBubbles 0.3.4.0a](https://github.com/RetiredLake/LiveBubbles/releases/tag/v0.3.4.0a)** · Sep 9 | Native UWP beta for Windows PCs and Windows phones. Supports the existing BlueBubbles server, media and group messaging. Some actions require the Mac private API. |
| **[Microsoft Phone Link](https://support.microsoft.com/en-us/windows/apps/phonelink/send-and-receive-text-messages-from-your-pc)** | Good for basic replies with a nearby iPhone. Microsoft documents that Bluetooth disconnection clears history and iOS group replies and media are unavailable. |
| **[OpenBubbles](https://openbubbles.app/)** / **[AirMessage](https://github.com/airmessage/airmessage-server/releases/tag/v4.1.4)** | OpenBubbles takes a different activation path and its [latest stable GitHub release](https://github.com/OpenBubbles/openbubbles-app/releases/tag/v1.15.0%2B205) did not include a Windows installer. AirMessage's latest published Mac server release dates to October 2022. Neither is a direct upgrade for this setup. |

### Local measurements

The Windows executable is 973.5 KiB including the icon. Direct adds a 2,446 KiB helper while connected. These are single observations on one PC. The relay fixtures had 80 synthetic chats, 60 messages and one Unicode send attempt per launch. Direct preview used the small bundled sample, with two chats and three messages.

| Connection | Working set | Private bytes | Launch to input idle | Connect to readable history |
| --- | ---: | ---: | ---: | ---: |
| Direct preview, client + helper | 22.83 MiB | 11.42 MiB | 795 ms | 112 ms |
| openimsg relay fixture | 19.14 MiB | 11.02 MiB | 1,979 ms | 91 ms |
| BlueBubbles fixture | 19.13 MiB | 11.04 MiB | 351 ms | 92 ms |
| Unconfirmed send fixture | 19.05 MiB | 10.99 MiB | 994 ms | 147 ms |

Launch includes Windows process creation, window discovery and test automation, and varied by several seconds during builds. The history timer starts at Connect or Preview and includes opening the selectable text view. Direct totals sum two processes and can count shared pages twice. None of these measurements includes Apple delivery, a real Mac or a TLS handshake. The running BlueBubbles 2.1.6 process used about 396–398 MiB of private memory during a different workload.

## Build and verify

The Windows client needs the Microsoft Visual C++ x64 runtime and a recent x64 CPU. [Blood on Windows](https://github.com/anomalyco/blood/blob/v0.0.23/docs/windows-bootstrap.md) is experimental. The compiler is pinned to [0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23). Use Clang 16+, `lld-link`, Visual Studio C++ build tools and a Windows SDK with `rc.exe`. The build script prefers the workspace-local tools under `.tools` if present. Run from PowerShell 7:

```powershell
.\build.ps1 check
.\build.ps1 lint
.\build.ps1 test
.\build.ps1
.\tests\window.ps1
```

To build Direct, also install Git, the Rust MSVC toolchain (1.89+; tested with 1.99.1) and `protoc` (tested with 37.1, on PATH or in `.tools\protoc\bin`). From PowerShell 7:

```powershell
.\direct\build.ps1
.\tests\direct.ps1
.\tests\window.ps1 -Direct
tar.exe -a -cf dist/openimsg-win64.zip -C dist openimsg.exe direct/openimsg-direct.exe direct/LICENSE direct/NOTICE direct/sample/store.json
```

The driver build verifies the pinned `ehmo/imsg` revision and uses its locked Cargo dependencies. It adds a pipe interface in place of the interactive CLI and [patches Windows store writes](direct/win-store.patch) to replace the file only after flushing a temporary file. Upstream's [MITNC-1.0 license](https://github.com/ehmo/imsg/blob/v0.1.1/LICENSE) and [notices](https://github.com/ehmo/imsg/blob/v0.1.1/NOTICE) accompany the helper. The Direct tests check synthetic history, privacy filtering, blocked sends, missing authorization and helper shutdown. They never contact Apple.

From `server/` with Go 1.24+:

```sh
go test ./...
go vet ./...
go build -trimpath -ldflags="-s -w" -o openimsgd .
```

On Windows, run `bash server/package.sh` from the project root in Git Bash to cross-compile and package both Mac versions. For Windows integration tests, use PowerShell 7 in `server/`:

```powershell
$env:OPENIMSG_SMOKE = '1'
go test -count=1 -v ./...
```

The relay tests launch the real Windows executable against loopback fixtures with 80 synthetic chats and 60 messages, check history and filtering, verify exactly one Unicode text send per mode and check that an uncertain send preserves the draft without retrying. They do not call Apple, run `imsg` or access BlueBubbles data. The Mac binaries were cross-compiled on Windows; live Messages access and delivery still require Mac testing.

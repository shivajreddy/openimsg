# Build openimsg

## What's where

| Folder | What it is |
| --- | --- |
| `client/` | The Windows app, written in [Blood](https://github.com/anomalyco/blood) with Win32, GDI and WinHTTP. |
| `direct/` | The Rust helper behind Direct mode, built on [ehmo/imsg](https://github.com/ehmo/imsg). |
| `relay/` | The Go server that runs on a Mac. |
| `tests/` | Tests that drive the finished programs. |
| `assets/` | Logo, icon and version details. |

Inside `client/src`, `frame.blood` is the window and title bar, `view.blood` draws the interface, and `main.blood` responds to input. `http.blood` and `direct.blood` talk to the servers and the Direct helper, `protocol.blood` holds the message formats, and `win.blood` declares the Windows functions.

## Windows app

You need PowerShell 7, [LLVM](https://github.com/llvm/llvm-project/releases) 16 or later, and Visual Studio or its Build Tools with the C++ workload and a Windows SDK.

```powershell
git clone https://github.com/shivajreddy/openimsg.git
cd openimsg
.\build.ps1 setup    # downloads the pinned Blood compiler and protoc into .tools
.\build.ps1          # builds dist\openimsg.exe
```

The linker warns about a duplicate `VERSIONINFO`. That's expected: Blood adds its own, and openimsg's replaces it.

Direct mode also needs [Rust](https://rustup.rs) 1.89 or later:

```powershell
.\build.ps1 direct   # tests the helper and builds it into dist\direct
.\build.ps1 package  # creates dist\openimsg-windows-x64.zip
```

## Mac relay

You need [Go](https://go.dev/dl/) 1.24 or later. On the Mac:

```sh
cd relay
go build -o openimsgd .
"./Start openimsg.command"
```

`relay/package.sh` builds both Mac packages. It runs on Linux, or in Git Bash on Windows.

## Tests

| Command | What it checks |
| --- | --- |
| `.\build.ps1 check`, `lint` and `test` | The client's code and unit tests. |
| `.\tests\window.ps1` | The real app: dragging, resizing, minimize, close, search and replies. Add `-Direct` for the Direct preview. |
| `.\tests\direct.ps1` | The Direct helper: reading a profile, hiding private fields and refusing to send. |
| `go test ./...` in `relay` | The relay's requests, permissions and errors. Set `OPENIMSG_SMOKE=1` on Windows to also run the app against relay and BlueBubbles test servers. |
| `tests/relay.sh arm64` or `intel` | The packaged relay on a Mac, with the real imsg and a made-up Messages database. |

[CI](../.github/workflows/ci.yml) runs all of them on every change. No test contacts Apple, opens Messages or sends a message. That also means none of them can prove that a real message arrives, so try that yourself when you change how sending works.

## Release

1. Set the new version in `client/package.blood`, `assets/openimsg.rc` and `direct/Cargo.toml`, then run `cargo update --workspace` in `direct` to match its lock file.
2. Add a section for it at the top of [CHANGELOG.md](../CHANGELOG.md). It becomes the release notes.
3. Push a tag such as `v0.2.0`. The [release workflow](../.github/workflows/release.yml) builds, tests and publishes the packages.

## Verify a download

Each release lists SHA-256 checksums in `SHA256SUMS.txt`. GitHub also signs a record of the commit and workflow that built each file. To check it with the [GitHub CLI](https://cli.github.com):

```powershell
gh attestation verify openimsg-windows-x64.zip --repo shivajreddy/openimsg
```

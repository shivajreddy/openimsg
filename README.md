<p align="center"><img src="assets/open-imsg.png" alt="" width="112" height="112"></p>
<h1 align="center">openimsg</h1>
<p align="center">A small, fast, native iMessage client for Windows.</p>
<p align="center">
  <a href="https://github.com/shivajreddy/openimsg/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/shivajreddy/openimsg"></a>
  <a href="https://github.com/shivajreddy/openimsg/actions/workflows/ci.yml"><img alt="CI status" src="https://github.com/shivajreddy/openimsg/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-blue"></a>
</p>

<p align="center"><img src="assets/screenshot.png" alt="openimsg with a list of chats on the left and an open conversation on the right" width="820"></p>

Read and answer your iMessages from your PC, in a 1 MB app that uses about 20 MB of memory.

- **Native and light.** A real Windows program, with no browser engine and nothing left running after you close it.
- **Three ways to connect.** Use your BlueBubbles server, the included Mac relay, or connect directly from your PC.
- **Private.** Your messages go only to the server you choose. There are no analytics and no openimsg account.
- **Quick from the keyboard.** Search, read, reply and copy without touching the mouse.

## Install

1. Download **[openimsg-windows-x64.zip](https://github.com/shivajreddy/openimsg/releases/latest/download/openimsg-windows-x64.zip)** and extract all of it.
2. Open `openimsg.exe` and click **Try offline demo** to look around without connecting to anything.

It runs on 64-bit Windows 10 (version 1809) or later, and on Arm PCs with Windows 11. There's nothing else to install. The app isn't code-signed, so Windows may ask you to confirm the first time: choose **More info → Run anyway**. You can [verify the download](docs/building.md#verify-a-download) first.

## Connect

| Mode | What you need | Guide |
| --- | --- | --- |
| **BlueBubbles** | A Mac that already runs a [BlueBubbles](https://bluebubbles.app) server. | [Connect to BlueBubbles](docs/bluebubbles.md) |
| **openimsg relay** | Any Mac on macOS 14 or later that's signed in to Messages. | [Run the relay](docs/relay.md) |
| **Direct** | A registered [ehmo/imsg](https://github.com/ehmo/imsg) profile, and no Mac. Apple may restrict accounts that do this, so read the guide first. | [Use Direct mode](docs/direct.md) |

With BlueBubbles or the relay, the Mac has to stay awake and online. Several PCs can use the same one.

## What it can do

| | BlueBubbles | openimsg relay | Direct |
| --- | :---: | :---: | :---: |
| Read recent chats, including groups | ✓ | ✓ | ✓ |
| Reply to one person | ✓ | ✓ | ✓ |
| Reply to a group | ✓ | ✓ | |
| Work while your Mac is off | | | ✓ |

openimsg handles text in existing chats. It doesn't start new chats, show or send photos and files, add reactions, or show notifications. It shows your 80 most recent chats and the latest 60 messages in each. If you need more, here are [other ways to use iMessage on Windows](docs/alternatives.md).

If openimsg can't confirm that a message was sent, it says so and keeps your draft. Check Messages on another device before you send it again.

| Key | Action |
| --- | --- |
| **Ctrl+F** | Search your chats |
| **Enter** | Send |
| **Page Up / Page Down** | Scroll the conversation |
| **F5** | Refresh |
| **F6** | Switch to plain text, for copying and screen readers |

## Is it reliable?

Every change is [built and tested automatically](https://github.com/shivajreddy/openimsg/actions/workflows/ci.yml). The tests drive the finished Windows app against relay and BlueBubbles test servers, and run the packaged relay on Apple Silicon and Intel Macs with a made-up Messages database. They can't use a real Apple Account, so they don't prove that a message reaches someone's phone. If something doesn't work with your setup, [tell us](https://github.com/shivajreddy/openimsg/issues/new/choose).

Curious about speed? See the [measurements](docs/performance.md).

## Contribute

Bug reports, ideas and pull requests are welcome. Start with the [contributing guide](.github/CONTRIBUTING.md) and [how to build openimsg](docs/building.md), or ask in [Discussions](https://github.com/shivajreddy/openimsg/discussions). Please report security problems [privately](.github/SECURITY.md).

If openimsg is useful to you, a star helps other people find it.

## License

openimsg is available under the [MIT license](LICENSE). The Direct helper is built on ehmo/imsg and keeps [that project's license](direct/LICENSE).

openimsg isn't affiliated with Apple. iMessage is a trademark of Apple Inc.

# Run the openimsg relay on a Mac

The relay is a small server that shares one Mac's Messages conversations with your Windows PCs. Use it if you don't already have a BlueBubbles server.

You need a Mac with macOS 14 or later that stays awake, online and signed in to Messages. Leave System Integrity Protection on.

## 1. Install

The relay reads and sends messages through [imsg](https://github.com/openclaw/imsg), so install that first. In Terminal on the Mac:

```sh
brew install steipete/tap/imsg
```

Then download the relay. For Apple Silicon:

```sh
curl -L https://github.com/shivajreddy/openimsg/releases/latest/download/openimsg-relay-macos-arm64.tar.gz | tar xz
```

For an Intel Mac, use `openimsg-relay-macos-intel.tar.gz` instead. The relay isn't notarized by Apple. macOS blocks it if you download it with a browser, but not when you use the command above.

## 2. Give Terminal access to Messages

Open **System Settings → Privacy & Security → Full Disk Access**, turn on your terminal app, then quit and reopen it. imsg needs this to read the Messages database.

This permission covers everything the terminal runs, so use a terminal you trust. The [imsg permission guide](https://github.com/openclaw/imsg/blob/v0.22.3/docs/permissions.md) has the details.

## 3. Start it

```sh
"./openimsg/Start openimsg.command"
```

It checks that Messages is readable, starts the relay and prints where its access token is. Copy the token in a second Terminal window:

```sh
pbcopy < "$HOME/Library/Application Support/openimsg/token"
```

Leave the relay running. **Ctrl+C** stops it. The first time you send a message, macOS asks whether the terminal may control Messages. Allow it.

## 4. Connect from Windows

The relay only listens on the Mac itself, so forward its port through SSH. Turn on **Remote Login** in the Mac's Sharing settings, then run this in PowerShell with your own Mac user and hostname, and leave it open:

```powershell
ssh.exe -N -L 127.0.0.1:8787:127.0.0.1:8787 user@mac.local
```

In openimsg, select **openimsg relay**, keep `http://127.0.0.1:8787`, paste the token and click **Connect**. Repeat this step on each PC you want to use.

## Security

- Anyone with the token **and** a way to reach the relay can read and send messages from your account. The token file is readable only by your Mac user.
- To disconnect every PC, stop the relay, delete the token file and start it again. It creates a new token.
- The relay can list chats, read recent messages, report changes and send text to an existing chat. It rejects everything else, including browser requests, and checks a chat's identity before sending.

## Troubleshooting

| Problem | Try this |
| --- | --- |
| "Sign in to Messages, give Terminal Full Disk Access" | Finish step 2, then quit the terminal completely and reopen it. |
| "Can't reach the server" in openimsg | Check that the relay and the SSH command are both still running. |
| "Restart openimsg on your Mac" | imsg stopped. Press Ctrl+C on the Mac and start the relay again. |
| The relay doesn't start after an update to imsg | openimsg is tested with imsg 0.22.3. Try that version and [open an issue](https://github.com/shivajreddy/openimsg/issues). |

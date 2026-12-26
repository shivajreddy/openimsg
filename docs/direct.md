# Use Direct mode

Direct connects your PC to iMessage without a Mac in between. It uses [ehmo/imsg](https://github.com/ehmo/imsg), an independent implementation of Apple's protocol.

> [!WARNING]
> **Direct can get an Apple Account restricted.** Apple doesn't support third-party clients, and [ehmo/imsg reports](https://github.com/ehmo/imsg/tree/v0.1.1#hardware-trust-requirement) that registering one can lead to account blocks. Don't use an account you can't afford to lose access to. BlueBubbles and the openimsg relay go through Apple's own Messages app instead.

## Look around first

Select **Direct**, leave the folder blank and click **Preview offline**. This opens two sample chats from the package. It doesn't connect to Apple, and sending is off.

## Connect with your own profile

openimsg can't register an Apple Account. You need a profile that [ehmo/imsg v0.1.1](https://github.com/ehmo/imsg/releases/tag/v0.1.1) has already registered, with a default handle in its `config.json`. Registration needs Apple hardware and has to be renewed periodically, roughly every 90 days.

1. Close any other program that's using the profile.
2. Select **Direct** and enter the full path of the profile folder, the one that contains `store.json`.
3. To check it without connecting, click **Preview offline**. This only reads the folder.
4. Click **Connect live**.

While you're connected, openimsg updates the profile and saves new messages in it. The folder holds the keys to your account: keep it private, and never share it.

## What to expect

- You can reply in existing one-to-one chats. Groups are read-only.
- openimsg checks for new messages every second.
- It shows what's in the profile. It doesn't import history from iCloud or a Mac, and it can't send carrier SMS.
- "Submitted" means Apple's servers took the message, not that it was delivered. If the connection drops while you're sending, check on another device before you send it again.
- Profiles over 32 MiB won't open.

The automated tests cover reading profiles, saving them, and refusing to send when it shouldn't. They can't cover live messaging, which needs a real registered account. If you use it, [tell us how it went](https://github.com/shivajreddy/openimsg/discussions).

## How it works

openimsg starts `direct\openimsg-direct.exe` and talks to it over a private pipe. The helper opens no network port, and it never passes keys or raw errors back to the app. It only runs while Direct is connected.

The helper is built on ehmo/imsg and keeps that project's [MITNC-1.0 license](../direct/LICENSE). This isn't the standard MIT license that covers the rest of openimsg: it also excludes one company, Anthropic, and you have to keep that condition if you redistribute the helper.

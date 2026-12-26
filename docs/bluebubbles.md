# Connect to BlueBubbles

Use this if a Mac already runs a [BlueBubbles server](https://bluebubbles.app). openimsg works alongside the BlueBubbles app, so you can keep using both.

1. Open openimsg and select **BlueBubbles**.
2. Enter the server's address, such as `https://mac.example.com:1234`.
3. Enter the **server password** from the BlueBubbles server settings. This is not your Apple Account password.
4. Click **Connect**.

openimsg keeps the address and password in memory only, so you enter them again each time you start it.

## If your server only has an HTTP address

openimsg accepts HTTPS addresses, and plain HTTP only from your own PC (`http://127.0.0.1:port`). That keeps your password and messages off the network in readable form. To reach an HTTP server on another machine, forward its port through SSH and leave this running:

```powershell
ssh.exe -N -L 127.0.0.1:1234:127.0.0.1:1234 user@mac.local
```

Then connect to `http://127.0.0.1:1234`. SSH needs **Remote Login** turned on in the Mac's Sharing settings. Check the Mac's host key the first time you connect.

## Good to know

- BlueBubbles [takes its password in the web address](https://github.com/BlueBubblesApp/bluebubbles-server/blob/v1.9.12/packages/server/src/server/api/http/api/v1/middleware/authMiddleware.ts) of each request. If you use a proxy, make sure it doesn't log query strings.
- The chat list combines the chats behind the server's 100 latest messages with the first 80 chats it returns. A thread that's in neither won't appear.
- openimsg checks for new messages every 2.5 seconds.
- The Mac decides how a reply is delivered. Replying in an existing SMS thread can send a carrier text.
- This mode follows the API of BlueBubbles server 1.9.12.

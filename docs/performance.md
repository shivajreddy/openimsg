# Performance

Measured with openimsg 0.1.0. As in Task Manager, 1 MB is 1,048,576 bytes.

| | BlueBubbles | openimsg relay | Direct preview |
| --- | ---: | ---: | ---: |
| Memory in use | 18.9 MB | 19.0 MB | 22.7 MB |
| Private memory | 10.9 MB | 11.0 MB | 11.4 MB |
| Launch to ready | 295 ms | 262 ms | 148 ms |
| Connect to a readable chat | 74 ms | 74 ms | 142 ms |

`openimsg.exe` is 1.0 MB. The Direct helper is 2.5 MB and only runs while Direct is connected. The whole download is 1.7 MB.

## What the numbers mean

- These are single runs on one PC: Core Ultra 7 355, 32 GB of memory, Windows 11 26H2. Expect yours to differ.
- BlueBubbles and the relay were test servers on the same PC, with 80 chats and 60 messages. The times leave out your network, your Mac and Apple's delivery.
- Direct used the bundled sample, with two chats. Its memory adds up two programs, so memory they share is counted twice.
- "Memory in use" is the working set. "Ready" is when Windows reports that the app is waiting for input.

## Why it's small

openimsg is a single native program. It draws with the graphics built into Windows (GDI), connects with the networking built into Windows (WinHTTP), and keeps only 80 chats and 60 messages in memory.

## Measure it yourself

[Build openimsg](building.md), then run these in PowerShell 7. The tests print the same figures.

```powershell
.\tests\window.ps1 -Direct

$env:OPENIMSG_SMOKE = '1'
cd relay
go test -count=1 -v -run TestWindowsClient ./...
```

[CI](https://github.com/shivajreddy/openimsg/actions/workflows/ci.yml) prints them for every change too, under **Test the finished app**.

#!/bin/sh
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if ! command -v imsg >/dev/null; then
    echo "Install imsg with 'brew install steipete/tap/imsg' and open this file again." >&2
    exit 1
fi

if ! imsg database-check --db "$HOME/Library/Messages/chat.db" --json; then
    echo "Sign in to Messages, give Terminal Full Disk Access, then quit and reopen Terminal." >&2
    exit 1
fi
echo "Messages database accessible. Starting openimsg on this Mac only."
exec ./openimsgd

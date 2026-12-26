#!/bin/sh
# Run the packaged relay on a Mac with the real imsg and a made-up Messages database.
# It never opens Messages, needs no Apple Account and sends nothing.
# Usage: tests/relay.sh arm64|intel
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
home="$dir/home"
db="$home/Library/Messages/chat.db"
token="$home/Library/Application Support/openimsg/token"
relay=
trap '[ -z "$relay" ] || kill "$relay" || true; rm -rf "$dir"' EXIT

fail() { echo "FAILED: $1" >&2; exit 1; }
want() { case $1 in *"$2"*) ;; *) fail "expected $2 in $1" ;; esac; }
ask() { curl -fsS --retry 20 --retry-delay 1 --retry-connrefused -H "Authorization: Bearer $(cat "$token")" -d "$2" "http://127.0.0.1:8787/api/v1/$1"; }
history() { ask message/query '{"chatGuid":"iMessage;-;+15550100","limit":60}'; }

curl -fsSLo "$dir/imsg.zip" https://github.com/openclaw/imsg/releases/download/v0.22.3/imsg-macos.zip
echo "cf86f2f56e1c5a16579718ae56d9b5837c801ea1ee6bb149557705dfdddb2af1  $dir/imsg.zip" | shasum -a 256 -c -
unzip -q "$dir/imsg.zip" -d "$dir/imsg"
mkdir -p "$dir/bin" "${db%/*}"
cat >"$dir/bin/imsg" <<'EOF'
#!/bin/sh
[ "$1" != rpc ] || set -- rpc --db "$HOME/Library/Messages/chat.db"
exec "$(dirname "$0")/../imsg/imsg" "$@"
EOF
chmod +x "$dir/bin/imsg"

sqlite3 "$db" <<'EOF'
CREATE TABLE message (ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, date INTEGER, is_from_me INTEGER, service TEXT);
CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT, guid TEXT, display_name TEXT, service_name TEXT, account_id TEXT, account_login TEXT, last_addressed_handle TEXT);
CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
CREATE TABLE chat_handle_join (chat_id INTEGER, handle_id INTEGER);
CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
CREATE TABLE message_attachment_join (message_id INTEGER, attachment_id INTEGER);
CREATE TABLE attachment (ROWID INTEGER PRIMARY KEY, filename TEXT, transfer_name TEXT, uti TEXT, mime_type TEXT, total_bytes INTEGER, is_sticker INTEGER);
INSERT INTO chat VALUES (1, '+15550100', 'iMessage;-;+15550100', 'Mira Chen', 'iMessage', '', '', '');
INSERT INTO handle VALUES (1, '+15550100');
INSERT INTO chat_handle_join VALUES (1, 1);
INSERT INTO message VALUES (1, 'first', 1, 'What time are we hiking? ☕', 788918400000000000, 0, 'iMessage');
INSERT INTO chat_message_join VALUES (1, 1);
EOF

tar -xzf "dist/openimsg-relay-macos-$1.tar.gz" -C "$dir"
HOME="$home" PATH="$dir/bin:$PATH" "$dir/openimsg/Start openimsg.command" &
relay=$!
tries=0
until [ -s "$token" ]; do
    tries=$((tries + 1))
    if [ $tries -gt 100 ]; then fail 'the relay did not start'; fi
    sleep 0.2
done
if [ "$(stat -f %Lp "$token")" != 600 ]; then fail 'the token is readable by other users'; fi

want "$(ask chat/query '{}')" '"displayName":"Mira Chen"'
want "$(history)" 'What time are we hiking? ☕'
want "$(lsof -nP -iTCP:8787 -sTCP:LISTEN)" '127.0.0.1:8787'
want "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer wrong' -d '{}' http://127.0.0.1:8787/api/v1/chat/query)" 401

before=$(ask changes '{}')
sqlite3 "$db" "INSERT INTO message VALUES (2, 'second', 1, 'See you at the trailhead!', 788918460000000000, 0, 'iMessage'); INSERT INTO chat_message_join VALUES (1, 2);"
tries=0
while [ "$(ask changes '{}')" = "$before" ]; do
    tries=$((tries + 1))
    if [ $tries -gt 100 ]; then fail 'the relay missed a new message'; fi
    sleep 0.2
done
want "$(history)" 'See you at the trailhead!'
echo "Passed: the $1 package started, listed the chat, read its history and noticed a new message."

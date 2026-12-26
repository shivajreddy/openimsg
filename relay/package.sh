#!/bin/sh
# Build both Mac packages into ../dist. Runs on Linux, or in Git Bash on Windows.
set -eu
cd "$(dirname "$0")"
mkdir -p ../dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/openimsg"
cp 'Start openimsg.command' ../LICENSE "$stage/openimsg/"
for arch in arm64 intel; do
    target=$arch
    if [ "$arch" = intel ]; then target=amd64; fi
    CGO_ENABLED=0 GOOS=darwin GOARCH="$target" go build -trimpath -ldflags='-s -w' -o "$stage/openimsg/openimsgd" .
    tar --mode=755 -czf "../dist/openimsg-relay-macos-$arch.tar.gz" -C "$stage" openimsg
done

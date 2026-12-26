#!/bin/sh
# Run with Git Bash on the Windows build machine.
set -eu
cd "$(dirname "$0")"
mkdir -p ../dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/openimsg"
cp 'Start openimsg.command' "$stage/openimsg/"
for arch in arm64 intel; do
    target=$arch
    if [ "$arch" = intel ]; then target=amd64; fi
    name="openimsgd-macos-$arch"
    CGO_ENABLED=0 GOOS=darwin GOARCH="$target" go build -trimpath -ldflags='-s -w' -o "../dist/$name" .
    cp "../dist/$name" "$stage/openimsg/openimsgd"
    tar --mode=755 -czf "../dist/$name.tar.gz" -C "$stage" openimsg
done

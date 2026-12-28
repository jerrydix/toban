#!/usr/bin/env bash
# Builds the server into pocketbase/bin: PocketBase with what server/ adds to it.
# Needs Go. The versions of everything are in server/go.mod, and the checksums in
# server/go.sum.
#
# To upgrade PocketBase: read the changelog (nothing is guaranteed before 1.0),
# compare server/main.go with its examples/base/main.go, then
#   go -C pocketbase/server get ganigeorgiev.com/pocketbase/pocketbase@vX.Y.Z
#   go -C pocketbase/server mod tidy
# and run the tests. The Docker image uses this script as well.
set -euo pipefail
cd "$(dirname "$0")/server"

POCKETBASE=ganigeorgiev.com/pocketbase/pocketbase
VERSION="$(go list -m -f '{{.Version}}' "$POCKETBASE")"
CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X $POCKETBASE.Version=${VERSION#v}" -o ../bin/pocketbase .
echo "PocketBase ${VERSION#v} is in pocketbase/bin"

#!/usr/bin/env bash
# Downloads the pinned PocketBase into pocketbase/bin and checks it.
#
# To upgrade: read the changelog (nothing is guaranteed before 1.0), change the
# version and the checksums (published next to each release), run the tests.
# The Docker image uses this script as well.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=0.43.3
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)  P=darwin_arm64; SUM=e8adbd86a6cbd5893dab691979d7dd1884746b25a12666c90703f9fc3398271d ;;
  Linux-x86_64)  P=linux_amd64;  SUM=9e34bd66faa6fbb972d17964f980a47947c1f1e8175edaecc9ad02845f07f607 ;;
  Linux-aarch64) P=linux_arm64;  SUM=003b7f6a7046bd6643df71cb9f467e452b64c0a57294ba84f71966e409a7e366 ;;
  *) echo "No checksum for this kind of computer yet, add it to fetch.sh" >&2; exit 1 ;;
esac

if [ -x bin/pocketbase ] && bin/pocketbase --version | grep -qF "$VERSION"; then
  exit 0
fi
mkdir -p bin
ZIP=bin/pocketbase.zip
trap 'rm -f "$ZIP"' EXIT
curl -fsSL -o "$ZIP" \
  "https://ganigeorgiev.com/meta/pocketbase/pocketbase/download/v$VERSION/pocketbase_${VERSION}_$P.zip"
echo "$SUM  $ZIP" | shasum -a 256 -c - >/dev/null
unzip -qo "$ZIP" pocketbase -d bin
echo "PocketBase $VERSION is in pocketbase/bin"

#!/usr/bin/env bash
# Builds the web app into build/web so that it loads nothing from Google.
#
# Plain `flutter build web` makes every visitor's browser fetch the renderer and
# the fonts from Google's servers, which tells Google their IP address. The
# privacy policy (web/privacy.html) says that this does not happen.
set -euo pipefail
cd "$(dirname "$0")/.."

# Icons are tree-shaken here, unlike in the Android patch, which has to match
# its release: the complete icon font is 430 KB that everybody would download
# before seeing anything.
flutter build web --wasm --no-web-resources-cdn

# Roboto, and the Noto fonts Flutter falls back on for characters Roboto lacks,
# like Chinese or emoji. The compiled app holds the list, so it always fits the
# Flutter version. web/flutter_bootstrap.js points the app at the copies.
LIST=$(grep -oE '[a-z0-9]+/v[0-9]+/[A-Za-z0-9_.-]+\.(woff2|ttf|otf)' build/web/main.dart.js | sort -u)
COUNT=$(wc -l <<< "$LIST" | tr -d ' ')
if [ "$COUNT" -lt 500 ] || ! grep -q '^roboto/' <<< "$LIST"; then
  echo "Found only $COUNT fonts in main.dart.js. Has Flutter changed how it lists them?" >&2
  exit 1
fi
rm -rf build/web/fonts
while read -r font; do
  printf 'url = "https://fonts.gstatic.com/s/%s"\noutput = "build/web/fonts/%s"\n' "$font" "$font"
done <<< "$LIST" |
  curl -fsS --parallel --parallel-max 20 --retry 3 --create-dirs -K -
# curl lets nobody else into the folders it creates, but in the Docker image the
# server runs as another user than the one who owns them.
chmod -R a+rX build/web/fonts
GOT=$(find build/web/fonts -type f -size +0 | wc -l | tr -d ' ')
if [ "$GOT" != "$COUNT" ]; then
  echo "Only $GOT of $COUNT fonts arrived" >&2
  exit 1
fi
echo "$COUNT fonts are in build/web/fonts"

#!/bin/sh
# Restore card art and the app icon from art-b64/.
set -e
cd "$(dirname "$0")/.."
for f in art-b64/*.b64; do
  name=$(basename "$f" .b64)
  dest=$(echo "$name" | sed 's#__#/#g')
  mkdir -p "$(dirname "$dest")"
  base64 -d "$f" > "$dest"
  echo "wrote $dest"
done

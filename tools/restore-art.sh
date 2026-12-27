#!/bin/sh
# Restore card art and the app icon from art-b64/.
set -e
cd "$(dirname "$0")/.."
for f in art-b64/*.b64; do
  name=$(basename "$f" .b64)
  dest=$(echo "$name" | sed 's#__#/#g')
  mkdir -p "$(dirname "$dest")"
  if base64 --decode "$f" > "$dest" 2>/dev/null; then
    :
  elif base64 -D -i "$f" -o "$dest" 2>/dev/null; then
    :
  else
    base64 -d -i "$f" > "$dest"
  fi
  echo "wrote $dest"
done

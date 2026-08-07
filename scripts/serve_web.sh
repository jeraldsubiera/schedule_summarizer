#!/usr/bin/env bash
set -euo pipefail

# Load environment variables if .env exists
if [ -f .env ]; then
  echo "Loading environment variables from .env..."
  export $(grep -v '^#' .env | xargs)
fi

echo "Building Flutter web..."
if [ -n "${GOOGLE_CLIENT_ID:-}" ]; then
  echo "Compiling with GOOGLE_CLIENT_ID defined."
  flutter build web --dart-define=GOOGLE_CLIENT_ID="$GOOGLE_CLIENT_ID"
else
  flutter build web
fi

PORT=8080
DIR="build/web"

if [ ! -d "$DIR" ]; then
  echo "Error: $DIR not found. Did the build fail?"
  exit 1
fi

echo "Serving $DIR at http://localhost:$PORT"
python3 -m http.server --directory "$DIR" $PORT

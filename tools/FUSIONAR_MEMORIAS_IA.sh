#!/bin/sh
set -eu
DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
if ! command -v python3 >/dev/null 2>&1; then
  echo "Necesitas Python 3.10 o posterior. Para abrir ventanas, instala tambien Tcl/Tk." >&2
  exit 1
fi
exec python3 "$DIR/merge_ai_memories.py" "$@"

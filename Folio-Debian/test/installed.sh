#!/bin/sh
set -eu
export HOME="$(mktemp -d)"
export XDG_DATA_HOME="$HOME/data" XDG_CACHE_HOME="$HOME/cache" XDG_CONFIG_HOME="$HOME/config"
export XDG_RUNTIME_DIR="$HOME/runtime"
mkdir -p "$XDG_RUNTIME_DIR" "$HOME/Downloads"
chmod 700 "$XDG_RUNTIME_DIR"
export GDK_BACKEND=x11 GTK_USE_PORTAL=0 NO_AT_BRIDGE=1
export LIBGL_ALWAYS_SOFTWARE=1
sample="$PWD/test-results/Offline lecture.pdf"
cp "$sample" "$HOME/"
folio --version
# Use two processes so persistence cannot be supplied by a running editor.
for phase in import reopen; do
  timeout 75 dbus-run-session -- xvfb-run -a -s "-screen 0 1440x960x24" /usr/bin/python3 -u test/desktop.py "$HOME" "$phase"
done
/usr/bin/python3 - "$HOME" <<'PY'
import json
import sys
import zipfile
from pathlib import Path
folder = Path(sys.argv[1])
data = (folder/"Linux class.pdf").read_bytes()
assert data.startswith(b"%PDF-") and len(data) > 5000
with zipfile.ZipFile(next(folder.glob("Folio-Linux-*.zip"))) as backup:
    assert backup.testzip() is None
    lib = json.loads(backup.read("library.json"))
    note = next(n for n in lib["notes"] if n["title"] == "Linux class")
    assert len(note["pages"]) == 2
    assert note["pages"][1]["marks"][0]["src"] == "sun"
    assert backup.read("files/" + note["pages"][0]["pdf"]["id"]) == (folder/"Offline lecture.pdf").read_bytes()
print("PASS exported PDF, annotation and exact original PDF in backup")
PY

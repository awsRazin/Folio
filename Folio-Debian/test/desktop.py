"""Run against the system-installed Folio under an isolated XDG profile."""

import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("folio", "/usr/share/folio/folio.py")
folio = importlib.util.module_from_spec(spec)
spec.loader.exec_module(folio)
GLib = folio.GLib
folder = Path(sys.argv[1]).resolve()
phase = sys.argv[2]
sample = folder / "Offline lecture.pdf"


class TestApp(folio.Folio):
    passed = False

    def notice(self, text, detail=""):
        print("Unexpected dialog", text, detail, flush=True)
        self.quit()

    def choose_destination(self, name):
        print("Save", name, flush=True)
        return str(folder / name)

    def do_activate(self):
        super().do_activate()
        self.view.connect("load-failed", lambda v, evt, url, err: print("Load failed", url, err, flush=True))
        self.view.connect("load-changed", lambda v, evt: print("Load", evt.value_nick, v.get_uri(), flush=True))
        GLib.timeout_add_seconds(55, self.timeout)
        GLib.timeout_add_seconds(8, self.progress)

    def progress(self):
        self.evaluate("document.body.innerText.slice(-300)", self.trace)
        return True

    def trace(self, view, result, _):
        try:
            print("Screen", view.evaluate_javascript_finish(result).to_string(), flush=True)
        except Exception as ex:
            print("Screen error", ex, flush=True)

    def timeout(self):
        print("Timeout during", phase, self.window.get_title(), flush=True)
        self.quit()
        return False

    def message(self, manager, result):
        value = result.get_js_value().to_string()
        print("Renderer", value, flush=True)
        if value.startswith("ERROR "):
            self.quit()
            return
        if value == "done":
            GLib.timeout_add(100, self.finish_test)
            return
        if value == "saved":
            self.passed = True
        super().message(manager, result)
        if value == ("opened" if phase == "import" else "ready"):
            code = (Path(__file__).parent / "desktop.js").read_text()
            self.evaluate("void (" + code + ")('" + phase + "')")

    def finish_test(self):
        if self.downloads:
            return True
        if phase == "import":
            if not (folder / "Linux class.pdf").exists() or not list(folder.glob("Folio-Linux-*.zip")):
                return True
        self.window.close()
        return False


app = TestApp()
args = ["folio-test"]
if phase == "import":
    args.append(str(sample))
app.run(args)
if not app.passed:
    raise SystemExit("Desktop check failed")
print("PASS", phase, flush=True)

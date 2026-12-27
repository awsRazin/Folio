#!/usr/bin/python3
"""Folio for Debian. All editor assets are read from the installed package."""

import json
import mimetypes
import os
import sys
import uuid
from pathlib import Path
from urllib.parse import unquote, urlsplit

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import Gdk, Gio, GLib, Gtk, WebKit2 as WebKit

APP_ID = "io.github.awsRazin.Folio"
ROOT = Path("/usr/share/folio/editor")
ORIGIN = "folio://notebook.localhost"
HOME = ORIGIN + "/index.html"
VERSION = "1.3.0"
TYPES = {".js": "text/javascript", ".wasm": "application/wasm",
         ".html": "text/html", ".css": "text/css", ".bcmap": "application/octet-stream"}


def directory(base):
    path = Path(base) / "folio"
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    return str(path)


class Folio(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_OPEN)
        self.window = None
        self.ready = False
        self.closing = False
        self.fullscreen = False
        self.queue = []
        self.incoming = {}
        self.downloads = set()

    def do_activate(self):
        if self.window is not None:
            self.window.present()
            return
        self.window = Gtk.ApplicationWindow(application=self, title="Folio")
        self.window.set_icon_name(APP_ID)
        display = self.window.get_display()
        monitor = display.get_primary_monitor() or display.get_monitor(0)
        area = monitor.get_workarea()
        self.window.set_default_size(min(1400, int(area.width * .92)), min(940, int(area.height * .9)))
        self.window.connect("delete-event", self.close_requested)
        self.window.connect("key-press-event", self.key)
        self.window.connect("window-state-event", self.window_state)

        manager = WebKit.WebsiteDataManager(
            base_data_directory=directory(GLib.get_user_data_dir()),
            base_cache_directory=directory(GLib.get_user_cache_dir()))
        context = WebKit.WebContext.new_with_website_data_manager(manager)
        context.register_uri_scheme("folio", self.resource)
        security = context.get_security_manager()
        security.register_uri_scheme_as_secure("folio")
        security.register_uri_scheme_as_cors_enabled("folio")
        security.register_uri_scheme_as_display_isolated("folio")
        context.connect("download-started", self.on_download)

        self.view = WebKit.WebView.new_with_context(context)
        settings = self.view.get_settings()
        settings.set_enable_developer_extras(False)
        settings.set_allow_file_access_from_file_urls(False)
        settings.set_allow_universal_access_from_file_urls(False)
        settings.set_enable_write_console_messages_to_stdout(True)
        settings.set_enable_page_cache(False)
        handler = self.view.get_user_content_manager()
        handler.connect("script-message-received::folio", self.message)
        handler.register_script_message_handler("folio")
        self.view.connect("notify::title", self.set_title)
        self.view.connect("decide-policy", self.allow_navigation)
        self.view.connect("web-process-terminated", self.crashed)
        self.view.connect("permission-request", self.deny_permission)
        self.window.add(self.view)
        self.window.show_all()
        self.view.load_uri(HOME)

    def resource(self, request, *_):
        # No arbitrary file paths, network server, or persistent file grants.
        url = urlsplit(request.get_uri())
        try:
            if url.netloc != "notebook.localhost" or url.query:
                raise ValueError()
            if url.path in self.incoming:
                file = self.incoming[url.path]
                mime = "application/pdf"
            else:
                file = (ROOT / unquote(url.path).lstrip("/")).resolve()
                if not file.is_relative_to(ROOT):
                    raise ValueError()
                mime = TYPES.get(file.suffix) or mimetypes.guess_type(file.name)[0] or "application/octet-stream"
            if not file.is_file():
                raise ValueError()
            stream = Gio.File.new_for_path(str(file)).read(None)
            request.finish(stream, file.stat().st_size, mime)
        except (ValueError, OSError, GLib.Error):
            request.finish_error(GLib.Error.new_literal(
                Gio.io_error_quark(), "File unavailable", int(Gio.IOErrorEnum.NOT_FOUND)))

    def do_open(self, files, count, hint):
        self.activate()
        for item in files:
            path = item.get_path()
            if path and Path(path).suffix.lower() == ".pdf" and Path(path).is_file():
                self.queue.append(Path(path).absolute())
            else:
                self.notice("Open a local PDF file with Folio.")
        self.next_pdf()

    def next_pdf(self):
        if self.ready and self.queue and not self.incoming:
            file = self.queue.pop(0)
            route = "/open/" + uuid.uuid4().hex
            self.incoming[route] = file
            self.evaluate("window.folioOpenPDF(" + json.dumps(route) + "," + json.dumps(file.name) + ")")

    def evaluate(self, source, callback=None):
        self.view.evaluate_javascript(source, -1, None, HOME, None, callback, None)

    def message(self, manager, result):
        value = result.get_js_value().to_string()
        if value == "ready":
            self.ready = True
            self.next_pdf()
        elif value == "opened":
            self.incoming.clear()
            self.next_pdf()
        elif self.closing:
            if value == "saved":
                self.window.destroy()
            elif value == "failed":
                self.closing = False
                self.unsaved()
            elif value == "busy":
                self.closing = False
                self.notice("Please wait for the current operation to finish before closing Folio.")

    def allow_navigation(self, view, decision, kind):
        if kind == WebKit.PolicyDecisionType.NEW_WINDOW_ACTION:
            decision.ignore()
            return True
        if kind == WebKit.PolicyDecisionType.NAVIGATION_ACTION:
            address = decision.get_navigation_action().get_request().get_uri()
            if address != HOME and not address.startswith("blob:"):
                decision.ignore()
                return True
        return False

    @staticmethod
    def deny_permission(view, request):
        request.deny()
        return True

    def set_title(self, view, _):
        self.window.set_title(view.get_title() or "Folio")

    def key(self, window, event):
        if event.keyval == Gdk.KEY_F11:
            if self.fullscreen:
                window.unfullscreen()
            else:
                window.fullscreen()
            return True
        if event.state & Gdk.ModifierType.CONTROL_MASK and event.keyval == Gdk.KEY_q:
            window.close()
            return True
        return False

    def window_state(self, window, event):
        self.fullscreen = bool(event.new_window_state & Gdk.WindowState.FULLSCREEN)
        return False

    def close_requested(self, window, event):
        if self.downloads or self.incoming:
            self.notice("Please wait for your file operation to finish.")
            return True
        if not self.ready:
            return False
        if not self.closing:
            self.closing = True
            self.evaluate("void window.folioRequestClose()")
            GLib.timeout_add_seconds(12, self.close_timeout)
        return True

    def close_timeout(self):
        if self.closing and self.window.get_visible():
            self.closing = False
            self.evaluate("document.body.inert = false")
            self.unsaved()
        return False

    def unsaved(self):
        dialog = Gtk.MessageDialog(transient_for=self.window, modal=True,
                                   message_type=Gtk.MessageType.WARNING,
                                   text="Folio could not confirm your last save.")
        dialog.format_secondary_text("Keep the window open to back up your notes. Quitting may lose recent edits.")
        dialog.add_button("Quit anyway", Gtk.ResponseType.REJECT)
        dialog.add_button("Keep editing", Gtk.ResponseType.CANCEL)
        dialog.set_default_response(Gtk.ResponseType.CANCEL)
        result = dialog.run()
        dialog.destroy()
        if result == Gtk.ResponseType.REJECT:
            self.window.destroy()

    def choose_destination(self, name):
        chooser = Gtk.FileChooserNative.new("Save from Folio", self.window,
                                            Gtk.FileChooserAction.SAVE, "_Save", "_Cancel")
        chooser.set_do_overwrite_confirmation(True)
        folder = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD)
        if folder and Path(folder).is_dir():
            chooser.set_current_folder(folder)
        chooser.set_current_name(Path(name).name or "Folio")
        path = chooser.get_filename() if chooser.run() == Gtk.ResponseType.ACCEPT else None
        chooser.destroy()
        return path

    def on_download(self, context, download):
        self.downloads.add(download)
        download.connect("decide-destination", self.destination)
        download.connect("failed", self.download_error)
        download.connect("finished", lambda item: self.downloads.discard(item))

    def destination(self, download, name):
        path = self.choose_destination(name)
        if not path:
            download.cancel()
        else:
            download.set_allow_overwrite(True)
            download.set_destination(Path(path).as_uri())
        return True

    def download_error(self, download, error):
        if not error.matches(WebKit.download_error_quark(), WebKit.DownloadError.CANCELLED_BY_USER):
            self.notice("Folio could not save this file.", error.message)

    def notice(self, text, detail=""):
        dialog = Gtk.MessageDialog(transient_for=self.window, modal=True, text=text,
                                   buttons=Gtk.ButtonsType.OK, message_type=Gtk.MessageType.INFO)
        if detail:
            dialog.format_secondary_text(detail)
        dialog.run()
        dialog.destroy()

    def crashed(self, view, reason):
        self.ready = False
        self.incoming.clear()
        self.notice("The editor stopped unexpectedly.", "Folio will reopen your last saved library.")
        view.load_uri(HOME)


def main():
    if len(sys.argv) == 2 and sys.argv[1] == "--version":
        print("Folio", VERSION)
        return 0
    GLib.set_application_name("Folio")
    GLib.set_prgname(APP_ID)
    return Folio().run(sys.argv)


if __name__ == "__main__":
    sys.exit(main())

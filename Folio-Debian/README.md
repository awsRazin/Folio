# Folio for Debian Linux

Write, draw, annotate PDF slides and teach with a fading laser pointer. The desktop app includes its editor, artwork, PDF renderer and fonts. It runs offline from the first launch and keeps its own library under your Linux account.

## Install

On a Debian or Ubuntu desktop with GTK 3 and WebKitGTK 4.1 (2.42 or newer) available, download [Folio-Debian.deb](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb) and its [SHA-256 checksum](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb.sha256). The package uses the system’s Python and WebKitGTK, so the same file serves Intel, AMD and ARM machines with those dependencies. APT may need an internet connection to install missing libraries.

Open a terminal in the folder containing both files. Check the download before installing.

```sh
sha256sum -c Folio-Debian.deb.sha256 && sudo apt install ./Folio-Debian.deb
```

Open **Folio** from Applications or run `folio` from the terminal as your regular user. To open slides from a terminal, run `folio "Lecture 1.pdf"`. You can also choose **Open With → Folio** in your file manager.

## Use Folio

- **Ctrl+N** starts a note. Type a title and press Enter. Add headings, checklists, images, shapes and stickers. Search with **Ctrl+F**, pin important notes or organize them into folders.
- Choose **Draw** or press **Ctrl+Shift+K** for the canvas. Use the pen, highlighter or eraser. The wand recognizes lines, circles, ellipses, squares, rectangles, diamonds, triangles and sine waves. Choose **Keep sketch** to preserve the rough stroke.
- Use **V** to move and resize objects, **T** for text boxes, and **L** for the laser. Drag a rectangle around several objects to move them together. Zoom with Ctrl and the mouse wheel. Tablet pressure depends on the input driver.
- Use **Ctrl+O** for a new PDF note or the import tool below a drawing to insert PDF pages. Press **F11** for full screen and **Ctrl+Shift+F** to hide the sidebars. Change slides with Page Up and Page Down. Export an annotated PDF to share a flattened copy. The laser leaves no permanent marks. Export typed text separately as TXT, RTF or zipped RTFD.

## Back up or restore

Use **⋯ → Back up & restore → Save backup**. Save the ZIP to a separate drive. It includes notes, folders, drawings, pictures, original PDFs and Trash. It is unencrypted. The limit is 512 MiB of uncompressed data. Keep the original photos because Folio scales large pictures when importing.

Choose **Restore ZIP** to transfer a Folio Linux or Folio Web library. **Merge** imports copies. **Replace** asks for confirmation and keeps the previous library available under **Undo last restore**. Undo returns to the state before the restore, including reverting any more recent edits.

Folio saves locally in `$XDG_DATA_HOME/folio`, usually `~/.local/share/folio`. The web app and the desktop app have separate libraries. There is no automatic sync. Keep regular external backups.

## Update or remove

Back up first. To update, download the newer package and checksum, then repeat the install command. To uninstall, run `sudo apt remove folio-notes`. Your personal library stays under your user account.

## Build from source

Use a Debian or Ubuntu environment with Node.js 24, npm, dpkg, desktop-file-utils, and the desktop runtime packages in [linux/control](linux/control).

```sh
npm ci --ignore-scripts
npm test
npm run package
```

The package and checksum are written to `out/`. The [Linux workflow](../.github/workflows/debian.yml) exercises the installed editor, PDF handling, offline startup, autosave and exports. The desktop shell uses GTK and a private WebKitGTK data directory. Its local URL handler serves files from the installed package and PDFs explicitly opened by the user. It needs no HTTP server. Third-party notices are installed in `/usr/share/doc/folio-notes/copyright`.

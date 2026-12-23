# Folio for Windows

Folio keeps writing, sketches and annotated slides in the same notebook. This standalone Flutter project uses PDFium to render slides and native Windows file dialogs and clipboard integration. It runs on x64 Windows 10 (version 1809 or later) or Windows 11.

## Install

Run **Folio-Windows-Setup.exe** and open Folio from Start. Installation is per user. The installer is unsigned, so Windows may show an unknown publisher warning. Verify the download against the SHA-256 file on the Folio release page before opening it.

## Take notes and teach

- Press **Ctrl+N** to start a note. Use the formatting bar for headings, checklists and colors. Organize notes in folders, pin or favorite them, or search with **Ctrl+F**.
- Press **Ctrl+Shift+K** to switch between typing and drawing. Use the pen, highlighter, eraser, shapes, photos, text boxes and stickers. Drag along a toolbar to reach more tools.
- Use the wand to recognize lines, circles, ellipses, squares, rectangles, triangles, diamonds and sine waves. Click **Keep sketch** to restore your stroke.
- Press **V** to select and move objects, **T** to add text or **L** for the laser. Use the selection handles to resize a picture or group. Stylus pressure depends on your hardware and driver.
- Press **Ctrl+O** to open an unlocked PDF or drop one from File Explorer. Use the PDF control under a drawing to insert slides. Write over slides, then use **Ctrl+Shift+F** for focus mode and **Page Up** or **Page Down** to present. The laser trail fades and stays out of exports.
- Use the share menu to export a flattened PDF of the drawing pages. Export typed notes separately as RTF or plain text.

## Storage

Folio saves the notebook and imported files in `%LOCALAPPDATA%\Folio`. Close Folio before backing up that entire folder. The library is local to this Windows account. It does not sync with the Mac or Android editions.

## Build on Windows

Install Flutter 3.38.9, Visual Studio 2022 with Desktop development with C++ and the Windows SDK, and Inno Setup 6. Enable Developer Mode for Flutter plugin symlinks. From this folder, run

```powershell
flutter pub get --enforce-lockfile
flutter analyze lib test
flutter test
flutter build windows --release
```

CMake downloads a checksum-pinned x64 PDFium build with its licenses. The [Windows workflow](https://github.com/awsRazin/Folio/blob/main/.github/workflows/windows.yml) copies the x64 Visual C++ runtime into the build, runs Inno Setup and tests the installed app with a PDF round trip. The installer is written to `dist`.

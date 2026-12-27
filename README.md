<p align="center">
  <img src="Resources/Folio.png" width="96" alt="Folio app icon">
</p>

<h1 align="center">Folio</h1>

<p align="center">
  An offline notebook for the web, Mac, Windows, Linux, iPad and Android tablets.<br>
  Type notes, sketch ideas, annotate PDFs and teach with a laser pointer.
</p>

<p align="center">
  <a href="https://awsrazin.github.io/Folio/"><strong>Open Folio Web</strong></a> ·
  <a href="#install-folio-on-ipad"><strong>Install on iPad</strong></a> ·
  <a href="#install-folio-on-debian-or-ubuntu"><strong>Install on Linux</strong></a>
</p>

<p align="center">
  <a href="https://github.com/awsRazin/Folio/releases/latest/download/Folio.dmg"><strong>Download for Mac</strong></a> ·
  <a href="https://github.com/awsRazin/Folio/releases/latest/download/Folio-Windows-Setup.exe"><strong>Download for Windows</strong></a> ·
  <a href="https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb"><strong>Download Linux DEB</strong></a> ·
  <a href="https://github.com/awsRazin/Folio/releases/latest/download/Folio-Android.apk"><strong>Download Android APK</strong></a>
</p>

<a name="ipad"></a>

## Install Folio on iPad

Install Folio directly from Safari without a Mac or an Apple developer account. The web app works without weekly renewals.

1. On your iPad, open [**Folio Web**](https://awsrazin.github.io/Folio/) in **Safari**.
2. Tap **Share** (the square with an upward arrow), then **Add to Home Screen**. If the option is hidden, tap **View More** first.
3. Turn on **Open as Web App** if shown, then tap **Add**.
4. Open **Folio** from your Home Screen while still online. Wait for **Offline ready** below the text editor or in the sidebar. You can now use Folio offline.

**Keep your notes safe.** Safari and the Home Screen app can have separate libraries. Use the Home Screen icon each time. In a note, tap **⋯ → Back up & restore → Save backup** and save the ZIP to Files. Choose **Restore ZIP** in the same menu to bring your notes into another copy of Folio Web.

[Apple’s Safari guide](https://support.apple.com/guide/ipad/ipad8f1f7a29/ipados) · [Optional native iPad app](#native-ipad-app)

![Folio in Draw mode with a mountain sketch, a highlighted river, and stickers on dotted paper](docs/images/drawing.png)

## Get Folio 1.3

| Platform | Open or download | Requirements |
| --- | --- | --- |
| Web and iPad | [Open Folio Web](https://awsrazin.github.io/Folio/) | Connect once for offline setup. [Install on iPad](#install-folio-on-ipad) |
| Mac | [Folio.dmg](https://github.com/awsRazin/Folio/releases/latest/download/Folio.dmg) | macOS 14 or later, Apple silicon or Intel |
| Windows | [Folio-Windows-Setup.exe](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Windows-Setup.exe) | Windows 10 version 1809 or later, or Windows 11, x64 |
| Debian Linux | [Folio-Debian.deb](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb) | Debian 13, Ubuntu 24.04 or a compatible desktop with WebKitGTK 4.1. [Install guide](#install-folio-on-debian-or-ubuntu) |
| iPad (native) | [Folio-iPad.ipa](https://github.com/awsRazin/Folio/releases/latest/download/Folio-iPad.ipa) | iPadOS 16 or later. [Personal signing required](#native-ipad-app) |
| Android | [Folio-Android.apk](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Android.apk) | Android 7.0 or later, ARM or x86-64 |

Each device keeps its own library. Once installed, Folio works offline without a Folio account. Notes do not sync across devices. Export a marked-up PDF to share slides, or save typed notes as RTF or plain text.

### Install Folio on Debian or Ubuntu

1. Download [**Folio-Debian.deb**](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb) and its [SHA-256 checksum](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Debian.deb.sha256) into the same folder.
2. Open that folder in your file manager, right-click an empty area and choose **Open in Terminal**.
3. Run this command to check the download and install Folio if the checksum matches.

   ```sh
   sha256sum --check Folio-Debian.deb.sha256 && sudo apt install ./Folio-Debian.deb
   ```

4. Open **Folio** from Applications or run `folio` as your regular user. APT may need internet access to fetch missing libraries. Folio works offline from the first launch.

Press **Ctrl+O** to import PDF slides, **F11** for full screen and **L** in Draw mode to toggle the laser. Use **⋯ → Back up & restore → Save backup** to save your library as a ZIP. Choose **Restore ZIP** to merge notes or replace the library.

[Linux guide, source and uninstall instructions](Folio-Debian/README.md)

### Windows

1. Download the installer and its [SHA-256 checksum](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Windows-Setup.exe.sha256). This installer is unsigned, so Windows may show an unknown publisher warning.
2. In PowerShell, run `Get-FileHash "$HOME\Downloads\Folio-Windows-Setup.exe"`. Compare the hash with the checksum before opening the file. Stop if they differ.
3. Run **Folio-Windows-Setup.exe** and open **Folio** from Start. To back up your notes, close the app and copy the entire `%LOCALAPPDATA%\Folio` folder.

See the [Windows guide and source](https://github.com/awsRazin/Folio/tree/main/Folio-Windows) for keyboard shortcuts and build instructions.

### Native iPad app

For the simplest setup, [install Folio Web from Safari](#install-folio-on-ipad).

**The IPA requires personal signing.** Downloading it in Safari saves the file. To run it, use [the iPad installation guide](https://github.com/awsRazin/Folio/tree/main/Folio-iPad#install-with-a-mac-and-altstore-classic) with AltStore Classic and a Mac, or build and sign the source with Xcode.

Once AltStore Classic is set up, download [Folio-iPad.ipa](https://github.com/awsRazin/Folio/releases/latest/download/Folio-iPad.ipa) to Files, open **AltStore → My Apps → +** and choose the IPA. Keep AltServer available and refresh within seven days when using a free Apple Account. [Verify the IPA](https://github.com/awsRazin/Folio/releases/latest/download/Folio-iPad.ipa.sha256).

Use **Apple Pencil only for ink** to rest your hand on the page. Drag a picture or PDF from Files, add handwritten notes and use the laser while presenting. Choose **Export → Back up library** before removing the app.

### Android tablets

Download the APK on the tablet, open it from **Downloads** and tap **Install**. If prompted, allow that file manager to install apps for this installation. You can turn the permission off afterward. [Check the Android download](https://github.com/awsRazin/Folio/releases/latest/download/Folio-Android.apk.sha256). Export important notes before uninstalling the app.

### Your first class on iPad, Windows or Android

1. Choose **Import PDF** to open slides in a new note. In Folio Web, tap the sidebar icon if the notes list is hidden. In the native apps, use **⌘O** on iPad or **Ctrl+O** on Windows.
2. Write or highlight over the slides. Use the wand to turn a rough stroke into a line, shape or sine wave. Add pictures, stickers or text, then use **Select** to move and resize them.
3. Switch to focus mode and use the laser to point things out. The trail fades as you present. Use the share menu to save an **Annotated PDF** with your marks. The original slides stay unchanged.

## Mac guide

The screenshots and shortcuts below show the Mac edition.

### Install on macOS

Folio runs on **macOS 14 Sonoma or later** on Apple silicon and Intel Macs.

1. [Download Folio.dmg](https://github.com/awsRazin/Folio/releases/latest/download/Folio.dmg) and double-click it in Downloads.
2. Drag **Folio** onto the **Applications** folder in the window that opens.
3. Eject the disk image in Finder and open **Folio** from Applications.

Folio 1.3 is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. See the [installation guide](INSTALL.md) for download verification, first launch, updates, and building from source.

<details>
<summary>Build from source with Git and Swift 6</summary>

```sh
git clone https://github.com/awsRazin/Folio.git
cd Folio
./scripts/build-app
open Folio.app
```

</details>

## Your first note

1. Press **⌘N**, give your note a title, and press **Return**. If you skip the title, Folio uses the first line in the notes list.
2. Type a few ideas or press **⇧⌘L** to start a checklist. Click a checkbox to tick it off. Press Return on an empty item to finish the list.
3. Choose **Draw** to sketch in the same note. Choose **Text** to return to your writing. Folio saves both together.

The welcome note and three starter templates are editable. Duplicate the weekly plan, project ideas, or meeting notes template to reuse it.

![Folio in Text mode showing folders, a pinned welcome note, a checklist, and keyboard shortcuts](docs/images/notes.png)

### Organize and find notes

- **Folders** — Drag a note onto a folder. Deleting a folder keeps its notes in All Notes.
- **Pins and favorites** — Pin a note to keep it at the top, or star it to find it in Favorites.
- **Search** — Press **⌘F** to search titles, typed notes, and drawing text boxes in the current collection. Select **All Notes** to search across folders. Handwriting is not indexed.
- **Trash** — Select a deleted note and choose **Restore** to bring it back.
- **Focus mode** — Press **⇧⌘F** to hide both sidebars. Use the half-filled circle next to Folio to choose light, dark, or system appearance.

## Handwriting and drawing

Use a graphics tablet, trackpad, or mouse. The pen responds to pressure when your tablet driver sends pressure data to macOS. Pick a color and click the dot beside it to adjust thickness.

| Tool | What you can do |
| --- | --- |
| Pen, highlighter, and eraser | Write and annotate over pictures. Erasing ink leaves the underlying picture intact. |
| Paper and pages | Choose blank, lined, dotted, or grid paper from the page menu. Use the **+** page button below the canvas to add a page. |
| Photos and stickers | Paste an image, drag one in from Finder, or choose from 16 stickers. Folio embeds images so you can move the originals. |
| Shapes | Click to place a shape or drag to size it. Hold **Shift** while drawing a line or arrow to make it horizontal or vertical. |
| Select (V) | Click a stroke or object, or drag a box around several. Shift-click to add or remove items. Drag the selection to move it, or use the arrow keys to nudge it. |
| Text box (T) | Click on the drawing and type. Choose a color, size, and bold weight. Return adds another line. Press **⌘Return** to finish or **Esc** to cancel. Double-click a box with Select to edit it again. |
| Laser (L) | Point at the page or drag to leave a fading trail. Pick a color and a short, medium, or long trail. Press **L** or **Esc** to return to the previous tool. The pointer stays out of saved drawings and exports. |

**Auto Shapes** works on a single pen stroke. Draw a straight line, circle, ellipse, square, rectangle, triangle, diamond, or sine wave. For a wave, draw at least one full cycle across the page in either direction. To set an exact number of cycles, select the wave and use **Cycles**. Choose **Keep Sketch** to recover the original stroke, or switch off the wand when writing by hand.

**Selecting a group** works with handwriting, highlighter marks, images, stickers, shapes, and text boxes together. Enclose entire strokes and objects. Hold **Option** while dragging to start a selection box over an image. Use **⌘A** to select the whole page. Duplicate or delete a selection with the toolbar. Select a single object to resize it with the corner handles, or drag either end of an arrow to change its direction.

In **Text**, pictures, stickers, and shapes sit inline with the writing. In **Draw**, you can position them freely. Folio scales large photos down to 1,800 pixels on the longest side, so keep your originals if you need full resolution.

## Teaching with a PDF

1. Choose **File → Import PDF…** (**⌘O**) to open your slides as a new note. To add a PDF to an existing note, choose **Draw → Import PDF** below the canvas or drag a PDF from Finder onto the drawing. Folio inserts the pages after the current page, replacing the initial empty sheet in a new drawing.
2. Write with the pen, highlight important text, draw shapes, or press **T** to add a text box. The PDF stays fixed beneath your work. The eraser and selection tools only affect the annotations you add in Folio.
3. Press **L** and drag to point while teaching. Use **←** and **→** with no selection to turn pages, or **Page Up** and **Page Down** with any tool. Click the page number to jump to a slide. The laser stays active as you change pages. Press **Esc** to return to the previous tool.
4. Press **⇧⌘F** for focus mode. PDF pages fit the window automatically. Click the zoom percentage for full width or **Fit Page** to see the entire slide again.
5. Choose **File → Export Drawings as PDF…** to make an annotated copy. Laser trails are temporary and stay out of exports.

Folio keeps a separate copy for each import, so you can move the original file. Use an unlocked PDF that allows copying and annotations.

## Export and back up

Use the **File** menu to share a note. For a note with both text and drawings, export each part separately.

| Menu item | Output | Includes |
| --- | --- | --- |
| Export as Plain Text | `.txt` | Title and typed text |
| Export as Rich Text | `.rtf` or `.rtfd` | Formatted text, with inline images, shapes, and stickers preserved in RTFD |
| Export Drawings as PDF | `.pdf` | All drawing pages, including imported PDF pages, ink, paper, text boxes, images, shapes, and stickers |

Folio keeps your library in `~/Library/Application Support/Folio/`. Include the `PDFs` subfolder in every backup. It holds the original pages for PDF notes. The current file is `Library.json`. The previous saved version is `Library.backup.json`. Folio can recover from that copy if the current file is missing or damaged.

Folio has no account requirement, cloud sync, or app-level encryption. To make an independent backup, quit Folio, press **⇧⌘G** in Finder, enter the folder path above, and copy the entire folder to your backup location.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘N / ⇧⌘N | Create a note / folder |
| ⌘O | Import a PDF as a new note |
| ⌘F | Search the current collection |
| Page Up / Page Down | Previous / next drawing page |
| ⇧⌘K | Switch between Text and Draw |
| V / T / L | Select, add text, or toggle the laser while the drawing canvas has focus |
| Shift + arrow key | Move a selection by ten paper points |
| ⌘Return / Esc | Finish or cancel a drawing text edit |
| ⇧⌘F | Toggle focus mode |
| ⌘B / ⌘I / ⌘U | Bold / italic / underline |
| ⇧⌘X | Strikethrough |
| ⌘0 / ⌘1 / ⌘2 | Body / heading / subheading |
| ⇧⌘L | Checklist |
| ⌘D | Duplicate the note |
| ⇧⌘P / ⇧⌘D | Toggle pin / favorite |
| ⌘Delete | Move to Trash or restore from Trash |
| ⇧⌘E | Export rich text |

## Development

The Mac app uses SwiftUI, AppKit, and Core Graphics. The Swift package has no third-party dependencies. Run the test suite from the project root.

```sh
./scripts/swiftpm test
```

- [Sources/Folio](Sources/Folio) contains the Mac interface, rich-text editor, drawing canvas, and exporters.
- [Sources/FolioCore](Sources/FolioCore) contains the note and page models, search, storage, and shape recognition.
- [Tests/FolioCoreTests](Tests/FolioCoreTests) covers persistence, recovery, search, drawing, and page objects.
- [Tests/FolioTests](Tests/FolioTests) covers PDF insertion, presentation mode, and annotated exports.
- [Artwork](Artwork) contains the scripts for the app icon and sidebar landscape. Regenerate them with `swift Artwork/DrawIcon.swift` and `swift Artwork/DrawLandscape.swift`.

Found a bug? [Open an issue](https://github.com/awsRazin/Folio/issues/new) with your operating system and version, steps to reproduce it, and what you expected. Use sample notes in any screenshots.

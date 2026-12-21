<p align="center">
  <img src="Resources/Folio.png" width="96" alt="Folio app icon">
</p>

<h1 align="center">Folio</h1>

<p align="center">
  A native Mac notebook for typed notes, handwriting, and sketches.<br>
  Works offline and saves everything on your Mac.
</p>

<p align="center">
  <a href="INSTALL.md"><strong>Install Folio</strong></a> ·
  <a href="https://github.com/awsRazin/Folio/archive/refs/heads/main.zip">Download source ZIP</a> ·
  <a href="#your-first-note">First note</a> ·
  <a href="#handwriting-and-drawing">Drawing tools</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a>
</p>

![Folio in Draw mode with a mountain sketch, a highlighted river, and stickers on dotted paper](docs/images/drawing.png)

## Install on macOS

Folio runs on **macOS 14 Sonoma or later**. This repository ships source code. Build the app on your Mac with Apple's Command Line Tools or Xcode and a Swift 6 toolchain.

**New to Terminal?** Follow the [step-by-step installation guide](INSTALL.md). It covers downloading the ZIP, building the app, and moving it into Applications.

If you already have Git and Swift 6, run these commands in Terminal.

```sh
git clone https://github.com/awsRazin/Folio.git
cd Folio
./scripts/build-app
open Folio.app
```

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

## Export and back up

Use the **File** menu to share a note. For a note with both text and drawings, export each part separately.

| Menu item | Output | Includes |
| --- | --- | --- |
| Export as Plain Text | `.txt` | Title and typed text |
| Export as Rich Text | `.rtf` or `.rtfd` | Formatted text, with inline images, shapes, and stickers preserved in RTFD |
| Export Drawings as PDF | `.pdf` | All drawing pages, including ink, paper, text boxes, images, shapes, and stickers |

Folio keeps your library in `~/Library/Application Support/Folio/`. The current file is `Library.json`. The previous saved version is `Library.backup.json`. Folio can recover from that copy if the current file is missing or damaged.

Folio has no account requirement, cloud sync, or app-level encryption. To make an independent backup, quit Folio, press **⇧⌘G** in Finder, enter the folder path above, and copy the entire folder to your backup location.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘N / ⇧⌘N | Create a note / folder |
| ⌘F | Search the current collection |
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

Folio uses SwiftUI, AppKit, and Core Graphics. The Swift package has no third-party dependencies. Run the test suite from the project root.

```sh
./scripts/swiftpm test
```

- [Sources/Folio](Sources/Folio) contains the Mac interface, rich-text editor, drawing canvas, and exporters.
- [Sources/FolioCore](Sources/FolioCore) contains the note and page models, search, storage, and shape recognition.
- [Tests/FolioCoreTests](Tests/FolioCoreTests) covers persistence, recovery, search, drawing, and page objects.
- [Artwork](Artwork) contains the scripts for the app icon and sidebar landscape. Regenerate them with `swift Artwork/DrawIcon.swift` and `swift Artwork/DrawLandscape.swift`.

Found a bug? [Open an issue](https://github.com/awsRazin/Folio/issues/new) with your macOS version, steps to reproduce it, and what you expected. Use sample notes in any screenshots.

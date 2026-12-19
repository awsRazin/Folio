# Folio

Open **Folio.app** to start writing. The included build runs on Apple silicon Macs with macOS 14 or later. Folio works offline without an account.

Press **⌘N** for a note. Enter a title and press **Return** to start writing. You can leave the title empty and Folio will use your first line in the notes list. The welcome note and three templates are ordinary notes. Edit them, duplicate them, or move them to Trash.

## Everyday shortcuts

| Keys | Action |
| --- | --- |
| ⌘N | Create a note in the current collection |
| ⇧⌘N | Create a folder |
| ⌘F | Search titles and text in the current collection |
| ⇧⌘F | Hide or show both sidebars |
| ⇧⌘K | Switch between typing and drawing |
| ⌘B, ⌘I, ⌘U | Toggle bold, italics, or underline |
| ⇧⌘L | Make a checklist |
| ⌘D | Duplicate a note |
| ⇧⌘P | Pin or unpin |
| ⇧⌘D | Add to or remove from Favorites |
| ⌘Delete | Move a note to Trash or restore it in Trash |
| ⇧⌘E | Export the selected note as rich text |

Click a checkbox to mark it done. Return continues a list, and Return on an empty item ends it. Drag a note onto a folder to move it. Right-click a note or folder for more actions. Use the half-filled circle beside Folio to change the appearance.

## Images, stickers and shapes

Choose the photo, smiling face, or overlapping shapes in the toolbar. You can also paste a copied image or drag an image file from Finder. Folio embeds the image so moving the original file won't break the note. Imported photos are scaled down to a maximum of 1,800 pixels on the longer side.

In **Text**, the 16 stickers and nine shapes are inline pictures. Choose **Export as Rich Text** to keep them in an RTFD document. Plain text omits pictures.

In **Draw**, choose a shape and click to place it, or drag to set its size. Circles and squares keep equal sides. Hold Shift while drawing a line or arrow to make it horizontal or vertical.

Use the arrow tool to select an object, drag it to move it, or drag a corner to resize. Drag either end of a line or arrow to change its direction. The second toolbar row lets you change a shape's color, thickness and fill, duplicate an item, put it in front of or behind other objects, or delete it. Ink stays above objects so you can annotate and erase without damaging a photo.

**Auto Shapes** is on by default. With the pen, draw a circle, square, rectangle, ellipse, triangle or diamond in one near-closed stroke. Lift the pen to straighten it. Click **Keep Sketch** to restore the original stroke. If you're writing large letters, you can switch off Auto Shapes using the wand.

## Handwriting and drawing

Open a note and choose **Draw**. Draw on the page with a graphics tablet, mouse, or trackpad. Folio varies pen width when the tablet driver reports pressure to macOS. Select **Text** to return to your typed note. Both parts autosave together.

Choose a pen, highlighter, or eraser on the toolbar. Select a color and click the dot beside it to adjust thickness. Use the page menu at the right to choose lined, blank, dotted, or grid paper. Add pages with the **+** page button below the canvas. Use **⇧⌘F** for more room.

Choose **File → Export Drawings as PDF** to share the drawn pages, including their images, stickers and shapes. The rich text and plain text exports contain only the typed portion.

## Where your notes live

Folio saves automatically to `~/Library/Application Support/Folio/Library.json`. It keeps the previous saved version as `Library.backup.json`. The files contain readable text and formatted data. There is no cloud sync or app-specific encryption.

To make a separate backup, quit Folio and copy the whole Folio data folder. In Finder press **⇧⌘G** and paste `~/Library/Application Support/Folio/` to find it. To share one note, use **File → Export as Rich Text** or **Export as Plain Text**.

## Build from source

Install Apple's Swift 6 Command Line Tools or Xcode. No third-party packages are required. From this folder run the following commands.

```sh
./scripts/swiftpm test
./scripts/build-app
open Folio.app
```

The build script packages the executable with its artwork and signs it locally. Quit Folio before rebuilding the app. The signature is intended for local use on this Mac.

SwiftUI views and the AppKit text editor are in `Sources/Folio`. Models, search, and file storage are in `Sources/FolioCore`. To regenerate the bundled artwork, run `swift Artwork/DrawIcon.swift` and `swift Artwork/DrawLandscape.swift`.

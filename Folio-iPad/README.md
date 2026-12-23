# Folio for iPad

An offline notebook for iPadOS 16 or later. Use a finger, Apple Pencil or a hardware keyboard to take notes, illustrate a lesson and present a marked-up PDF. The iPad keeps a separate local library. It does not sync with other Folio editions.

## Install with a Mac and AltStore Classic

The [Folio iPad download](https://github.com/awsRazin/Folio/releases/download/v1.3/Folio-iPad.ipa) is an unsigned device IPA. iPadOS requires a valid signature and provisioning before it will launch. Safari can save the IPA to Files. Opening the file in Files alone will not install the app.

1. On the Mac, follow the [AltStore Classic instructions](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) to install and open AltServer. This is a third-party signing tool. Use it only if you trust it.
2. Connect the unlocked iPad by USB, trust your Mac and enable **Show this iPad when on Wi-Fi** in Finder. Click **Apply**. From the AltServer menu, choose **Install AltStore** and select your iPad. Complete the Apple Account prompts privately.
3. On iPad, open **Settings → General → VPN & Device Management** and trust your own developer profile. If prompted, enable **Settings → Privacy & Security → Developer Mode**, restart and confirm.
4. Download **Folio-iPad.ipa** on the iPad and save it in Files. With AltServer running and your iPad connected by USB or the same Wi-Fi, open **AltStore Classic → My Apps → +** and select the IPA. Finish signing and launch Folio from the Home Screen.
5. With a free Apple Account, [refresh your apps](https://faq.altstore.io/altstore-classic/your-altstore) within seven days. Keep AltServer available for background refresh or use **Refresh All**. Refresh in place to retain your notes. Export important work before deleting or reinstalling Folio.

The [SHA-256 file](https://github.com/awsRazin/Folio/releases/download/v1.3/Folio-iPad.ipa.sha256) lets you check the original download before personal signing. On macOS, save both files to Downloads and run `cd ~/Downloads && shasum -a 256 -c Folio-iPad.ipa.sha256`.

## Take notes

- Tap the pencil beside Folio to start a note. Organize notes with folders, pins, favorites, search and Trash. Long-press a note and drag it onto a folder. Use the appearance menu for light, dark or system colors.
- Format text, checklists, headings and lists. Use **Insert** for photos, files, pasted images, shapes or stickers. Choose **Draw** for freely movable objects, pen strokes, highlights and text boxes. Swipe along a toolbar to see more controls.
- Turn on **Apple Pencil only for ink** to ignore finger strokes. Pressure sensitivity depends on the Pencil model. Use **Pan** for moving and pinching the paper.
- Draw a line, circle, ellipse, square, rectangle, triangle, diamond or sine wave with the wand enabled. Choose **Keep sketch** to undo recognition. Adjust wave cycles or add an arrow or star from Shapes.
- Choose **Select** to move, resize, duplicate or delete items. Draw a box around a group. Double-tap selected text to edit it.
- Use **Import PDF** for a new note, or import from the page toolbar to insert slides into a drawing. You can also drop a PDF or picture from Files. Use an unlocked PDF that permits copying and commenting.
- Write over the slides, enter focus mode and choose the laser. Turn pages without leaving laser mode. The trail fades and stays out of exports.
- Export drawing pages as a flattened annotated PDF. Export typed notes separately as plain text, RTF or RTFD with attached images. The original PDF stays unchanged.
- Choose **Export → Back up library** to save the full library folder to Files. Keep that folder intact. This is a file backup. Folio does not currently offer a one-tap restore.

## Keyboard

| Keys | Action |
| --- | --- |
| ⌘N / ⇧⌘N | New note / folder |
| ⌘O / ⌘F | Import PDF / search |
| ⇧⌘K / ⇧⌘F | Switch Text and Draw / focus mode |
| ⌘D / ⇧⌘D / ⇧⌘P | Duplicate / favorite / pin |
| ⌘0 / ⌘1 / ⌘2 | Body / heading / subheading |
| ⇧⌘L / ⇧⌘X | Checklist / strikethrough |
| ⌘Return / Esc | Finish / cancel a text box |
| V / T / L | Select / text box / laser on the canvas |
| ⌘A / ⌘Z / ⇧⌘Z | Select all / undo / redo in Draw |
| Page Up / Page Down | Turn pages |
| Arrows / Shift + arrows | Nudge a selection by one / ten points |
| ⇧⌘E | Export rich text |

## Build and sign in Xcode

Use macOS with full Xcode, CocoaPods and Flutter 3.38.9. From this folder run

```sh
flutter pub get --enforce-lockfile
flutter test
(cd ios && pod install)
open ios/Runner.xcworkspace
```

Select the Runner target, enable automatic signing and select your team under **Signing & Capabilities**. If needed, use your own unique bundle identifier. Choose the connected iPad and run the app. [Apple’s account guide](https://developer.apple.com/help/account/basics/about-your-developer-account/) explains personal signing.

Use `bash build-ipad.sh` for a device IPA without a provisioning profile. The [GitHub workflow](https://github.com/awsRazin/Folio/blob/main/.github/workflows/ipad.yml) also builds the simulator app and checks PDF import and annotated export.

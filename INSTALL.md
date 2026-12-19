# Install Folio on your Mac

[← Back to Folio](README.md)

You need **macOS 14 Sonoma or later** and **Swift 6 or later**. This guide uses the source ZIP from GitHub. You can download it without a GitHub account and build the app without using Git.

The ZIP contains the code for Folio. The steps below turn that code into **Folio.app** on your Mac. You only need Terminal for setup and updates.

## 1. Set up Apple's developer tools

Open **Terminal** with Spotlight by pressing **⌘Space**, typing **Terminal**, and pressing **Return**.

If you already have Xcode or Apple's Command Line Tools, skip to the version check. Otherwise, paste this command into Terminal and press **Return**.

```sh
xcode-select --install
```

Choose **Install** in the macOS dialog and wait for it to finish. The standalone tools are enough to build Folio. See [Apple's installation instructions](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) for help.

Check the Swift version.

```sh
swift --version
```

Look for **Apple Swift version 6** or later in the output. If you see an older version, check **System Settings → General → Software Update** for developer tool updates.

## 2. Download Folio

1. [Download the Folio source ZIP](https://github.com/awsRazin/Folio/archive/refs/heads/main.zip).
2. Open **Downloads** in Finder. Double-click `Folio-main.zip` if your browser hasn’t already extracted it.
3. Open the **Folio-main** folder. You should see `Package.swift`, `Sources`, and `scripts`.

## 3. Build the app

In Terminal, type `cd` followed by a space. Drag the **Folio-main** folder from Finder into Terminal and press **Return**. This works even if the folder was renamed or saved somewhere else.

If the folder is in Downloads with its original name, you can use this command instead.

```sh
cd ~/Downloads/Folio-main
```

Now run the build command.

```sh
./scripts/build-app
```

The first build can take a few minutes. Wait for **Ready at** followed by the path to `Folio.app`. The build script packages Folio with its artwork, signs it for local use, and checks the signature.

## 4. Move Folio to Applications

1. Return to the **Folio-main** folder in Finder. Look for the orange **Folio** icon. Finder may hide the `.app` extension.
2. Drag **Folio** into **Applications** in the Finder sidebar.
3. Open **Applications** and double-click **Folio**.

You should see the welcome note. Press **⌘N** to make a new note. For handwriting, connect your graphics tablet and choose **Draw** at the top of a note.

After you’ve moved the app, you can open it from Applications or Spotlight. Your notes are stored separately from the source folder.

## Update Folio

1. Quit Folio with **⌘Q**. [Back up your notes](README.md#export-and-back-up) before replacing the app.
2. Download a fresh ZIP and repeat steps 2 and 3 in the newly extracted folder.
3. Drag the new **Folio.app** into Applications and choose **Replace** for the previous Folio app. Reopen it and check your notes.

## Troubleshooting

| What you see | What to try |
| --- | --- |
| `No such file or directory` | Repeat the drag-to-Terminal step using the extracted folder containing `Package.swift`. Run `ls` to check that `scripts` is there. |
| `Permission denied` when running the script | From the extracted folder, run `chmod +x scripts/build-app scripts/swiftpm` and retry the build. |
| A message about an unsupported Swift tools version | Run `swift --version` and update Apple's Command Line Tools or Xcode to a version with Swift 6 or later. |
| The app opens but the pen has a constant width | Select the pen, check that your tablet driver reports pressure to macOS, and test another stroke. The highlighter and eraser use fixed widths. |
| The build stops before **Ready at** | Copy the first error, your macOS version, and the output of `swift --version` into a [GitHub issue](https://github.com/awsRazin/Folio/issues/new). Remove personal paths and note contents first. |

## Uninstall

Quit Folio and move **Folio.app** from Applications to the Trash. Your note library remains in `~/Library/Application Support/Folio/` so you can reinstall later.

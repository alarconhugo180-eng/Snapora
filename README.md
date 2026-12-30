![Snapora for Windows - Capture, annotate, and share](docs/snapora.svg)

<p align="center">
  <a href="https://github.com/alarconhugo180-eng/Snapora/releases/latest/download/SnaporaSetup.exe"><strong>Download for Windows x64</strong></a> &nbsp; · &nbsp;
  <a href="https://github.com/alarconhugo180-eng/Snapora/releases">Release notes</a> &nbsp; · &nbsp;
  <a href="#editor">Shortcuts</a> &nbsp; · &nbsp;
  <a href="#build-from-source">Build from source</a>
</p>

Snapora is a Windows x64 screenshot tool built with Flutter. Press **Print Screen**, drag around the area you want, and add arrows, labels, or numbered steps. Copy the result straight into a chat, save it to a file, or upload it and share a link.

## Get started

Run `SnaporaSetup.exe` to install Snapora for your Windows account. On the final screen, choose whether to create a desktop shortcut and launch Snapora. You can also open it from the Start menu.

1. Press **Print Screen** or click the Snapora tray icon. If Windows has reserved the key, use **Ctrl+Shift+4**. The capture button in Settings shows the active shortcut.
2. Drag to select an area across one or more monitors. Use the handles to resize it or the move tool to reposition it. The size appears above the selection in pixels.
3. Pick a tool on the right to draw, add text, or blur part of the image. Use the bottom toolbar to finish, or press **Ctrl+C** to copy the selection.

Already have an image? Press **Ctrl+O** in Settings to open a PNG, JPEG, or WebP file.

## Editor

- Draw freehand or add arrows, lines, rectangles, squares, ellipses, and numbered markers.
- Drag a text label by its mint outline to reposition it before export. Saved images have the annotations baked in.
- Click the color dot to adjust stroke width or pick a color. Enter a HEX value such as `#12ABEF` or use the color picker. Snapora remembers your eight most recent custom colors.

**Check sensitive details before sharing.** Blurred text can still be readable. Leave private information outside the selection whenever possible.

| Shortcut | Action |
| --- | --- |
| Print Screen or Ctrl+Shift+4 | Start a capture |
| Ctrl+O | Open an image from Settings |
| Ctrl+Z / Ctrl+Y | Undo or redo an edit |
| Ctrl+C | Copy the annotated selection |
| Ctrl+S | Save as PNG, JPG, or WebP |
| Ctrl+U | Upload a PNG and copy its link |
| Esc | Close the editor without exporting |

## History and sharing

Snapora keeps your last 30 exports as PNG files in `%LOCALAPPDATA%\Snapora\History`. You can reopen a screenshot from History or delete its local copy. Exporting the same result twice in a row creates only one history entry.

Uploading is optional. **Anyone with the link can view the uploaded image.** Deleting a local copy leaves the uploaded file online. If an upload fails, Snapora never retries with another provider.

| Provider | Retention | API key |
| --- | --- | --- |
| [TmpFiles](https://tmpfiles.org/api) | 1 minute to 48 hours | None |
| [Catbox](https://catbox.moe/faq.php) | Removed after 2 years without views | None |
| [ImgBB](https://api.imgbb.com/) | 1 minute to 180 days, or no automatic deletion | Required |

## Settings

Right-click the tray icon to open Settings. Snapora starts in English with TmpFiles selected and a one-hour expiry. You can switch to Russian, change the upload provider, and adjust the expiry. Snapora saves your preferences locally and stores the ImgBB key using `flutter_secure_storage`. Clear the key field to remove it.

Closing the window keeps Snapora in the tray. Launching it again brings back the existing window. Choose **Quit** to quit. Enable startup with Windows from the installed copy to apply it to your current Windows account.

## Build from source

The development setup uses Flutter 3.50.4 with Dart 3.14.4 and Visual Studio Build Tools 2022 with C++, CMake, the Windows SDK, and ATL for x64/x86 (`Microsoft.VisualStudio.Component.VC.ATL`).

Run these commands in PowerShell from the project root.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build windows --release
```

Start `build\windows\x64\runner\Release\Snapora.exe`. To run the build on another computer, copy the entire `Release` directory.

### Optional installer

With Inno Setup 7 installed, run the following command after building the app.

```powershell
& "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe" installer\Snapora.iss
```

This produces `build\installer\SnaporaSetup.exe`.

### Dependency compatibility

The lockfile pins the resolved versions. `screen_capturer_windows` 0.2.2 requires `win32` below 6. Check compatibility across that package, `win32` 5.x, and `flutter_secure_storage` 10.x before upgrading.

## License

Snapora is available under the [MIT License](LICENSE).

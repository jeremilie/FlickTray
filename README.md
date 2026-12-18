# With rust · FlickTray

Shake files while dragging to keep them in a floating tray as you switch folders.

[![Illustrated demo of shaking files, collecting them in FlickTray and dropping the pair into a folder](docs/demo.webp)](https://jeremilie.github.io/FlickTray/)

[Watch the 60 fps demo](https://jeremilie.github.io/FlickTray/)

[**Download for macOS**](https://github.com/jeremilie/FlickTray/releases/latest/download/FlickTray-macOS-arm64.zip) · [**Download for Windows**](https://github.com/jeremilie/FlickTray/releases/latest/download/FlickTray-Windows-x64.zip) · [Release notes](CHANGELOG.md)

## Get started

| Platform | Setup | Right-click shortcut |
| --- | --- | --- |
| macOS 26, Apple silicon | Unzip, move FlickTray.app to Applications and open it. | Finder → Services → Add to FlickTray |
| Windows 10 22H2 or 11, x64 | Extract the ZIP into a permanent folder and open FlickTray.exe. | File Explorer → Show more options → Send to → FlickTray |

The tray starts hidden. Look for its icon in the menu bar or notification area. The Mac app is locally signed and unnotarized. The Windows build is unsigned and still needs testing on Windows.

## Quick Actions and multiple trays

Shake another file while a tray contains items to open a separate tray. To add to the current collection, drop directly onto it. Drag the header to move a tray. Closing one clears only that tray. No tray history is saved.

Click **Actions** in the header for the whole tray or right-click one row. **Copy to Folder** leaves originals in place. **Move to Folder** relocates the originals after you choose a destination and click Move. These actions skip existing names. Only successful transfers leave the tray. Normal drag-out still requests a copy.

**Create ZIP** writes an archive into the chosen folder. Select a destination outside the folders being compressed. **Convert to PNG** and **Convert to JPEG** export still images. For a mixed collection, right-click an individual image. Exports leave source files and tray entries intact. Previews depend on local thumbnail support, with file icons as a fallback.

Mac users can also choose **Quick Look**, **Show in Finder**, **Share** or **AirDrop**. On Windows, right-click a single row for Explorer actions. Available sharing options depend on the system.

## Try it with two files

| 1 · Open Downloads | 2 · Shake and collect | 3 · Open Project |
| --- | --- | --- |
| ![Two files selected in Downloads](docs/shake.png) | ![Brief and cover in the tray](docs/collect.png) | ![Both files in the Project folder](docs/drop.png) |
| Open Downloads and select Brief.pdf and Cover.png. | Shake the selection left, right and left again. Release over FlickTray. | Open Project and drag each file from its tray row into the folder. |

The pictures illustrate the workflow. [Play the walkthrough](https://jeremilie.github.io/FlickTray/) and use the buttons to jump between folders.

- Drag a single row to copy just that item. Cancel a drag to keep the item in the tray.
- Scroll past four items using the indicator on the right to track your position.
- Close with **×** to forget the collection. The next shake starts fresh. The original files stay on disk.

## Build from source

Rust handles the shared shake detector, tray geometry, click targets, file lists and Windows rendering. Keep the shared folder alongside both platform folders when building. The [macOS app](macos/README.md) uses AppKit and the [Windows app](windows/README.md) uses Win32 and OLE. Each folder contains its own Rust crate and build script.

With the platform prerequisites installed, run `./macos/build.sh` on macOS or `windows\build.cmd` on Windows from the repository root.

## License

FlickTray is available under the [MIT License](LICENSE). Third-party components retain their own licenses, including the [LLVM license](windows/LLVM-LICENSE.txt).

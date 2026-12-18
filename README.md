# With rust · FlickTray

Shake files while dragging to keep them in a floating tray as you switch folders.

[![Illustrated demo of shaking files, collecting them in FlickTray and dropping the pair into a folder](docs/demo.webp)](docs/demo.mp4)

[Watch the 60 fps demo](https://github.com/jeremilie/FlickTray/releases/latest/download/FlickTray-60fps.mp4)

[**Download for macOS**](https://github.com/jeremilie/FlickTray/releases/latest/download/FlickTray-macOS-arm64.zip) · [**Download for Windows**](https://github.com/jeremilie/FlickTray/releases/latest/download/FlickTray-Windows-x64.zip) · [Release notes](CHANGELOG.md)

## Get started

| Platform | Setup | Right-click shortcut |
| --- | --- | --- |
| macOS 26, Apple silicon | Unzip, move FlickTray.app to Applications and open it. | Finder → Services → Add to FlickTray |
| Windows 10 22H2 or 11, x64 | Extract the ZIP into a permanent folder and open FlickTray.exe. | File Explorer → Show more options → Send to → FlickTray |

The tray starts hidden. Look for its icon in the menu bar or notification area. The Mac app is locally signed and unnotarized. The Windows build is unsigned and still needs testing on Windows.

## Try it with two files

| 1 · Open Downloads | 2 · Shake and collect | 3 · Open Project |
| --- | --- | --- |
| ![Two files selected in Downloads](docs/shake.png) | ![Brief and cover in the tray](docs/collect.png) | ![Both files in the Project folder](docs/drop.png) |
| Open Downloads and select Brief.pdf and Cover.png. | Shake the selection left, right and left again. Release over FlickTray. | Open Project and drag each file from its tray row into the folder. |

The pictures illustrate the workflow. [Open the walkthrough source](docs/index.html) to run the step-by-step demo locally in a browser.

- Drag a single row to copy just that item. Cancel a drag to keep the item in the tray.
- Scroll past four items using the indicator on the right to track your position.
- Close with **×** to forget the collection. The next shake starts fresh. The original files stay on disk.

## Build and contribute

Rust handles the shared shake detector, tray geometry, click targets, file lists and Windows rendering. Keep the shared folder alongside both platform folders when building. The [macOS app](macos/README.md) uses AppKit and the [Windows app](windows/README.md) uses Win32 and OLE. Each folder contains its own Rust crate and build script.

With the platform prerequisites installed, run `./macos/build.sh` on macOS or `windows\build.cmd` on Windows from the repository root.

See the [contributing guide](CONTRIBUTING.md) or [report a problem](https://github.com/jeremilie/FlickTray/issues/new/choose).

## License

FlickTray is available under the [MIT License](LICENSE). Third-party components retain their own licenses, including the [LLVM license](windows/LLVM-LICENSE.txt).

# v2.1.0 · Search files and folders

When a tray has five or more items, type part of a file or folder name, or an extension like `.pdf`, in **Search files and folders**. Results update as you type and ignore capitalization. Each tray has its own search. **Actions** and **Drag results** apply only to matches. Clear the search field to see the full tray again.

# v2.0.1 · Actions button alignment

The dropdown arrow now sits level with the Actions label on macOS and Windows.

# v2.0.0 · Independent trays and Quick Actions

Shake another file to open a separate floating tray. Use Actions for the whole collection or right-click one row. Choose Copy to Folder, Move to Folder, Create ZIP, or export a PNG or JPEG. Ordinary drag-out keeps its copy behavior.

Supported files now show thumbnails. macOS adds Quick Look, Finder, Share and AirDrop. Windows offers the Explorer menu for a single item. Windows desktop interaction still needs hands-on testing.

# v1.1.1 · From Downloads to Project

The new 60 fps walkthrough shows how to open Downloads, shake two selected files into FlickTray, open Project and drag each file into the destination. The macOS and Windows applications are unchanged from v1.1.0.

# v1.1.0 · Shared Rust tray controls

The two builds now share gesture recognition, panel geometry and click targets in Rust. Windows also uses Rust for drawing and pointer input. The tray keeps the same gestures, sizing, four visible rows and copy behavior.

The new illustrated demo runs at 60 fps in 1080p. The source archive includes the Remotion composition. Windows desktop interaction still needs hands-on testing.

# v1.0.1 · Windows build fix

The Windows build now links the synchronization library explicitly when using MinGW. The packaged executables are unchanged.


# v1.0.0 · First combined release

- Shake a file in Finder or Explorer to open a temporary shelf.
- Add files through Finder Services or the Windows Send to menu.
- Scroll through collections and drag out one file or the whole group.
- Close the tray to forget the collection. Originals stay in place.

This release pairs Mac build 1.0.5 with Windows build 1.0.0. The Mac build targets Apple silicon and macOS 26. The Windows x64 build is experimental. It was cross-compiled on a Mac and needs hands-on Windows testing. Neither download has a publisher signature.

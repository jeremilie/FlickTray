# FlickTray for Windows x64

Extract the ZIP into a folder you plan to keep, then double-click FlickTray.exe. Look for the blue tray icon in the notification area or its hidden icons menu. The main window stays hidden until you need it. The executable is unsigned and targets Windows 10 22H2 and Windows 11 on x64 PCs.

## Collect and drop files

1. Drag a file or folder in File Explorer or on the desktop. Keep the left button down and make a quick left-right-left motion. Vertical shakes work too. Release over the tray.
2. Alternatively, right-click the selection in Explorer and choose **Send to → FlickTray**. On Windows 11, open **Show more options** first if needed. The first launch creates this shortcut for your account.
3. Drag a row or **Drag all** into a folder or another app that accepts files. FlickTray requests a copy. A successful drop removes the transferred entries from the tray. A cancelled drop keeps them.
4. Scroll when there are more than four items. The right edge shows your position. Drag the header to reposition the tray. The × on a row removes one entry. The top × clears the whole tray and hides it. Original files stay on disk.

The tray holds paths in memory. Moving or renaming an original may invalidate the entry. Shake detection uses the starting window and pointer motion, so a quick selection gesture can also open an empty tray. It closes after release. Only filesystem items are supported. The window uses translucency with rounded corners.

Right-click the notification icon to pause detection, manage the Send to shortcut or quit. To remove FlickTray, remove the shortcut from this menu, quit and delete the extracted folder. The preference for the shortcut is stored under HKCU\Software\FlickTray.

## Search a tray

When a tray has five or more items, type part of a file or folder name, or an extension like `.pdf`, in **Search files and folders**. Results update as you type and ignore capitalization. Each tray has its own search. **Actions** and **Drag results** apply only to matches. Clear the search field to see the full tray again.

## Quick Actions and multiple trays

Shake another file while a tray contains items to open a separate tray. To add to the current collection, drop directly onto it. Drag the header to move a tray. Closing one clears only that tray. No tray history is saved.

Click **Actions** in the header for all matching items or right-click one row. **Copy to Folder** leaves originals in place. **Move to Folder** relocates the originals after you choose a destination and click Move. These actions skip existing names. Only successful transfers leave the tray. Normal drag-out still requests a copy.

**Create ZIP** writes an archive into the chosen folder. Select a destination outside the folders being compressed. **Convert to PNG** and **Convert to JPEG** export still images. For a mixed collection, right-click an individual image. Exports leave source files and tray entries intact. Previews depend on local thumbnail support, with file icons as a fallback.

Right-click a single row and choose **Explorer actions and sharing** to open its shell menu. Available commands depend on installed apps and Windows settings.

## Build from source

Install Rust with the x86_64-pc-windows-gnu target and LLVM-MinGW with its bin folder on PATH. Run build.cmd from the source folder on Windows. The Rust library owns gesture recognition, file entries and scroll position. Rust also draws the Win32 interface and processes input. C++ handles startup, OLE drag and drop, and Explorer shortcuts. Keep the shared folder beside windows.

The included binary was cross-compiled on macOS. Rust unit tests ran on the build host. Native Windows interaction testing is pending.

# FlickTray

A compact Liquid Glass file shelf for macOS 26. Open FlickTray from your Applications folder. Its tray icon stays in the menu bar. The window stays hidden until you shake a file or add one through Finder. **Show Tray** reopens a hidden collection only when it contains items.

- Start dragging files or folders in Finder. While holding the mouse or trackpad down, shake left, right, then left again in under a second. Vertical shakes also work. An empty tray disappears shortly after you release outside it. Move into the tray and release when it says **Release to add**.
- Alternatively, select files, right-click and choose **Services → Add to FlickTray**. If hidden, check System Settings → Keyboard → Keyboard Shortcuts → Services → Files and Folders.
- Drag any row or **Drag all** into a folder or file-aware app. Finder receives a copy operation. Successful drops remove those entries from the shelf. Cancelled drops leave them there. The window hides when the last entry leaves. Scroll to browse more than four entries. A persistent indicator on the right shows the current position and how much of the collection is visible.
- Drag the title to move the window. The top × clears the collection and closes the tray. The next shake opens an empty tray. A row's × removes that reference. None of these commands delete files.
- The shelf keeps paths in memory. Moving or renaming originals can invalidate those paths. Quit clears the collection. Shake detection can be paused from the menu bar.

## Search a tray

When a tray has five or more items, type part of a file or folder name, or an extension like `.pdf`, in **Search files and folders**. Results update as you type and ignore capitalization. Each tray has its own search. **Actions** and **Drag results** apply only to matches. Clear the search field to see the full tray again.

## Quick Actions and multiple trays

Shake another file while a tray contains items to open a separate tray. To add to the current collection, drop directly onto it. Drag the header to move a tray. Closing one clears only that tray. No tray history is saved.

Click **Actions** in the header for all matching items or right-click one row. **Copy to Folder** leaves originals in place. **Move to Folder** relocates the originals after you choose a destination and click Move. These actions skip existing names. Only successful transfers leave the tray. Normal drag-out still requests a copy.

**Create ZIP** writes an archive into the chosen folder. Select a destination outside the folders being compressed. **Convert to PNG** and **Convert to JPEG** export still images. For a mixed collection, right-click an individual image. Exports leave source files and tray entries intact. Previews depend on local thumbnail support, with file icons as a fallback.

Choose **Quick Look** to preview, **Show in Finder** to reveal, or **Share** and **AirDrop** to send a selection.

## Build on macOS

Install Rust with Cargo and Xcode command line tools. Run `./build.sh` here. The script tests the Rust code, compiles the Objective-C AppKit bridge and creates a locally signed `target/FlickTray.app`. The first build downloads the locked Rust dependencies. Keep the shared directory alongside macos. Run `target/FlickTray.app/Contents/MacOS/FlickTray --check` from a graphical session to check the panel and private pasteboard import.

The supplied app was built on Apple silicon for this Mac and is ad hoc signed. It is not notarized for distribution.

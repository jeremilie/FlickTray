# FlickTray

A compact Liquid Glass file shelf for macOS 26. Open FlickTray from your Applications folder. Its tray icon stays in the menu bar. The window stays hidden until you shake a file or add one through Finder. **Show Tray** reopens a hidden collection only when it contains items.

- Start dragging files or folders in Finder. While holding the mouse or trackpad down, shake left, right, then left again in under a second. Vertical shakes also work. An empty tray disappears shortly after you release outside it. Move into the tray and release when it says **Release to add**.
- Alternatively, select files, right-click and choose **Services → Add to FlickTray**. If hidden, check System Settings → Keyboard → Keyboard Shortcuts → Services → Files and Folders.
- Drag any row or **Drag all** into a folder or file-aware app. Finder receives a copy operation. Successful drops remove those entries from the shelf. Cancelled drops leave them there. The window hides when the last entry leaves. Scroll to browse more than four entries. A persistent indicator on the right shows the current position and how much of the collection is visible.
- Drag the title to move the window. The top × clears the collection and closes the tray. The next shake opens an empty tray. A row's × removes that reference. None of these commands delete files.
- The shelf keeps paths in memory. Moving or renaming originals can invalidate those paths. Quit clears the collection. Shake detection can be paused from the menu bar.

## Build on macOS

Install Rust with Cargo and Xcode command line tools. Run `./build.sh` here. The script tests the Rust code, compiles the Objective-C AppKit bridge and creates a locally signed `target/FlickTray.app`. No third-party crates are needed. Run `target/FlickTray.app/Contents/MacOS/FlickTray --check` from a graphical session to check the panel and private pasteboard import.

The supplied app was built on Apple silicon for this Mac and is ad hoc signed. It is not notarized for distribution.

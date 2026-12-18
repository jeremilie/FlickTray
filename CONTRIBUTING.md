# Contributing to FlickTray

Start with a small change you can verify on your machine. For ideas, browse [good first issues](https://github.com/jeremilie/FlickTray/labels/good%20first%20issue).

- Follow the [Mac](macos/README.md) or [Windows](windows/README.md) build guide.
- On any Rust development machine, run `cargo test --manifest-path windows/Cargo.toml` to check gestures and collection behavior.
- Open `docs/index.html` locally to check the illustrated walkthrough.

For a tray change, use disposable sample files. Check an ordinary drag, a shake, a cancelled drop and a successful drop. Add at least five files, scroll both ways, close the tray and confirm the next shake opens it empty. Check that all originals remain in place.

Keep each pull request focused. Describe how to reproduce the problem, what changed and which operating systems you tested. Include a screenshot for visual changes with private paths hidden. Leave generated binaries out of the pull request.

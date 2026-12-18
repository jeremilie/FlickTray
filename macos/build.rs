use std::{env, process::Command};
fn main() {
    let out = env::var("OUT_DIR").unwrap();
    assert!(Command::new("xcrun")
        .args([
            "clang",
            "-fobjc-arc",
            "-Wall",
            "-O2",
            "-c",
            "src/App.m",
            "-o",
            &format!("{out}/App.o")
        ])
        .status()
        .unwrap()
        .success());
    println!("cargo:rerun-if-changed=src/App.m");
    println!("cargo:rustc-link-arg={out}/App.o");
    println!("cargo:rustc-link-lib=framework=AppKit");
    println!("cargo:rustc-link-lib=framework=Foundation");
    println!("cargo:rustc-link-lib=framework=QuickLookThumbnailing");
    println!("cargo:rustc-link-lib=objc");
}

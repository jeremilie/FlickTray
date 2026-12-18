@echo off
setlocal
cd /d "%~dp0"
cargo test || exit /b 1
cargo build --release --target x86_64-pc-windows-gnu || exit /b 1
x86_64-w64-mingw32-windres tray.rc -o target\res.o || exit /b 1
x86_64-w64-mingw32-clang++ -std=c++17 -O2 -DUNICODE -D_UNICODE -municode -mwindows -static -s src\window.cpp target\res.o target\x86_64-pc-windows-gnu\release\libflicktray_core.a -lole32 -lshell32 -luuid -lgdi32 -ladvapi32 -luserenv -lws2_32 -lntdll -lbcrypt -lsynchronization -o FlickTray.exe || exit /b 1

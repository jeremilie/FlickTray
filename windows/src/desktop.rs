// Win32 delivers messages synchronously, including nested messages during OLE drags.
// Copy handles and input state before calling the OS so no Rust borrow spans a callback.
use super::*;
use std::{
    cell::Cell,
    mem::{size_of, zeroed},
    ptr::{null, null_mut},
};
use windows_sys::{
    core::w,
    Win32::{
        Foundation::*,
        Graphics::Gdi::*,
        Storage::FileSystem::{GetFileAttributesW, INVALID_FILE_ATTRIBUTES},
        System::{DataExchange::COPYDATASTRUCT, Registry::*, SystemInformation::GetTickCount64},
        UI::{Input::KeyboardAndMouse::*, Shell::*, WindowsAndMessaging::*},
    },
};
extern "C" {
    fn position_search(visible: bool, scale: f64);
    fn reset_search();
    fn run_extra();
    fn pick_folder(buffer: *mut u16, capacity: usize, moving: bool) -> bool;
    fn transfer(src: *const u16, dest: *const u16, moving: bool) -> bool;
    fn thumbnail(dc: HDC, path: *const u16, x: i32, y: i32, side: i32) -> bool;
    fn shell_options(path: *const u16);
    fn shortcut(install: bool) -> bool;
    fn dragOut(selection: i32);
    fn is_dragging() -> bool;
    fn is_over() -> bool;
    fn reset_hover();
    fn restore_icon();
}
thread_local! {
 static EXTRA:Cell<bool>=const{Cell::new(false)};
 static BUSY:Cell<bool>=const{Cell::new(false)};
 static WINDOW:Cell<HWND>=const{Cell::new(null_mut())};
 static ICON:Cell<HICON>=const{Cell::new(null_mut())};
 static DPI:Cell<f64>=const{Cell::new(1.)};
 static PAUSED:Cell<bool>=const{Cell::new(false)};
 static LINKED:Cell<bool>=const{Cell::new(false)};
 static GESTURE_SOURCE:Cell<Option<bool>>=const{Cell::new(None)};
 static RELEASE:Cell<Option<u64>>=const{Cell::new(None)};
 static WHEEL:Cell<i32>=const{Cell::new(0)};
 static PRESS:Cell<Option<(i32,POINT)>>=const{Cell::new(None)};
 static TASKBAR:u32=unsafe{RegisterWindowMessageW(w!("TaskbarCreated"))};
}
#[no_mangle]
extern "C" fn init_ui(window: HWND, icon: HICON, scale: f64, linked: bool) {
    WINDOW.set(window);
    ICON.set(icon);
    DPI.set(scale);
    LINKED.set(linked);
}
fn offset() -> i32 {
    STATE.with_borrow(|s| if s.files.show_search() { 36 } else { 0 })
}
fn filtered() -> bool {
    STATE.with_borrow(|s| s.files.filtered())
}
unsafe fn query_changed(edit: HWND) {
    let mut buf = vec![0u16; GetWindowTextLengthW(edit) as usize + 1];
    let n = GetWindowTextW(edit, buf.as_mut_ptr(), buf.len() as i32);
    STATE.with_borrow_mut(|s| s.search(&String::from_utf16_lossy(&buf[..n as usize])));
    WHEEL.set(0);
    PRESS.set(None);
    if total_count() > 0 {
        layout(false)
    }
}
fn px(v: i32) -> i32 {
    (v as f64 * DPI.get() + 0.5) as i32
}
unsafe fn cursor() -> POINT {
    let mut pt = POINT::default();
    GetCursorPos(&mut pt);
    pt
}
unsafe fn redraw() {
    InvalidateRect(WINDOW.get(), null(), 0);
}
#[no_mangle]
unsafe extern "C" fn layout(center: bool) {
    let hwnd = WINDOW.get();
    let mut pt = cursor();
    if !center {
        let mut rect = RECT::default();
        GetWindowRect(hwnd, &mut rect);
        pt = POINT {
            x: rect.left,
            y: rect.top,
        };
    }
    let mut monitor: MONITORINFO = zeroed();
    monitor.cbSize = size_of::<MONITORINFO>() as u32;
    GetMonitorInfoW(MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST), &mut monitor);
    let area = monitor.rcWork;
    let width = px(268);
    let height = px(crate::geometry::height(file_count()) + offset());
    let x = (pt.x - if center { width / 2 } else { 0 })
        .min(area.right - width)
        .max(area.left);
    let y = (pt.y - if center { height / 2 - 12 } else { 0 })
        .min(area.bottom - height)
        .max(area.top);
    let region = CreateRoundRectRgn(0, 0, width + 1, height + 1, px(34), px(34));
    if SetWindowRgn(hwnd, region, 0) == 0 {
        DeleteObject(region);
    }
    SetWindowPos(
        hwnd,
        HWND_TOPMOST,
        x,
        y,
        width,
        height,
        SWP_NOACTIVATE | SWP_SHOWWINDOW,
    );
    position_search(offset() > 0, DPI.get());
    redraw();
}
#[no_mangle]
unsafe extern "C" fn closeTray() {
    dismiss();
    reset_search();
    position_search(false, DPI.get());
    reset_hover();
    PRESS.set(None);
    WHEEL.set(0);
    ShowWindow(WINDOW.get(), SW_HIDE);
    if EXTRA.get() {
        PostQuitMessage(0);
    }
}
#[no_mangle]
unsafe extern "C" fn add(path: *const u16) {
    if GetFileAttributesW(path) != INVALID_FILE_ATTRIBUTES {
        let mut len = 0;
        while *path.add(len) != 0 {
            len += 1;
        }
        if filtered() {
            reset_search();
        }
        push_file(path, len + 1);
    }
}
const fn rgb(r: u32, g: u32, b: u32) -> u32 {
    r | (g << 8) | (b << 16)
}
const WHITE: u32 = rgb(249, 250, 255);
const MUTED: u32 = rgb(197, 206, 223);
const BLUE: u32 = rgb(81, 108, 235);
struct Canvas(HDC);
impl Canvas {
    unsafe fn rect(&self, [x, y, w, h]: [i32; 4], radius: i32, color: u32) {
        let brush = CreateSolidBrush(color);
        let old = SelectObject(self.0, brush);
        let pen = SelectObject(self.0, GetStockObject(NULL_PEN));
        RoundRect(
            self.0,
            px(x),
            px(y),
            px(x + w),
            px(y + h),
            px(radius * 2),
            px(radius * 2),
        );
        SelectObject(self.0, pen);
        SelectObject(self.0, old);
        DeleteObject(brush);
    }
    unsafe fn label(
        &self,
        s: &str,
        [x, y, w, h]: [i32; 4],
        size: i32,
        color: u32,
        bold: bool,
        center: bool,
    ) {
        let font = CreateFontW(
            -px(size),
            0,
            0,
            0,
            if bold { 600 } else { 400 },
            0,
            0,
            0,
            DEFAULT_CHARSET as _,
            0,
            0,
            CLEARTYPE_QUALITY as _,
            0,
            w!("Segoe UI"),
        );
        let old = SelectObject(self.0, font);
        let mut rect = RECT {
            left: px(x),
            top: px(y),
            right: px(x + w),
            bottom: px(y + h),
        };
        SetBkMode(self.0, TRANSPARENT as _);
        SetTextColor(self.0, color);
        let mut text: Vec<u16> = s.encode_utf16().collect();
        let flags = DT_SINGLELINE
            | DT_VCENTER
            | DT_NOPREFIX
            | DT_END_ELLIPSIS
            | if center { DT_CENTER } else { DT_LEFT };
        DrawTextW(
            self.0,
            text.as_mut_ptr(),
            text.len() as i32,
            &mut rect,
            flags,
        );
        SelectObject(self.0, old);
        DeleteObject(font);
    }
    unsafe fn icon(&self, handle: HICON, x: i32, y: i32) {
        DrawIconEx(
            self.0,
            px(x),
            px(y),
            handle,
            px(23),
            px(23),
            0,
            null_mut(),
            DI_NORMAL,
        );
    }
    unsafe fn row(&self, index: i32, y: i32) {
        let Some(path) = STATE.with_borrow(|s| s.files.get(index as usize).cloned()) else {
            return;
        };
        let display = String::from_utf16_lossy(&path[..path.len() - 1]);
        let (folder, name) = display
            .rsplit_once(['/', '\\'])
            .unwrap_or((&display, &display));
        self.rect([10, y, 239, 41], 9, rgb(50, 56, 73));
        let mut info: SHFILEINFOW = zeroed();
        if !thumbnail(self.0, path.as_ptr(), px(18), px(y + 9), px(23))
            && SHGetFileInfoW(
                path.as_ptr(),
                0,
                &mut info,
                size_of::<SHFILEINFOW>() as u32,
                SHGFI_ICON | SHGFI_SMALLICON,
            ) != 0
        {
            self.icon(info.hIcon, 18, y + 9);
            DestroyIcon(info.hIcon);
        }
        self.label(name, [49, y + 2, 169, 19], 13, WHITE, true, false);
        self.label(folder, [49, y + 20, 169, 17], 11, MUTED, false, false);
        self.label("×", [220, y, 28, 41], 17, MUTED, false, true);
    }
    unsafe fn contents(&self) {
        let n = file_count();
        let top = first_row();
        let shift = offset();
        let h = geometry::height(n) + shift;
        self.rect([0, 0, 268, h], 0, rgb(30, 34, 48));
        let mut shown = false;
        if n > 1 {
            for i in (0..n.min(3)).rev() {
                let Some(path) = STATE.with_borrow(|s| s.files.get(i as usize).cloned()) else {
                    continue;
                };
                shown |= thumbnail(
                    self.0,
                    path.as_ptr(),
                    px(10 + 4 * i),
                    px(14 - 3 * i),
                    px(20),
                );
            }
        }
        if !shown {
            self.icon(ICON.get(), 13, 10);
        }
        self.label("FlickTray", [43, 0, 160, 42], 16, WHITE, true, false);
        self.label("×", [227, 0, 33, 42], 22, MUTED, false, true);
        if n > 0 {
            self.rect([139, 8, 83, 27], 13, rgb(58, 76, 117));
            self.label("Actions", [139, 8, 69, 27], 13, WHITE, true, true);
            let pen = CreatePen(PS_SOLID, px(2), WHITE);
            let previous = SelectObject(self.0, pen);
            let points =
                [(202, 20), (206, 24), (210, 20)].map(|(x, y)| POINT { x: px(x), y: px(y) });
            Polyline(self.0, points.as_ptr(), points.len() as i32);
            SelectObject(self.0, previous);
            DeleteObject(pen);
        }
        if shift > 0 {
            self.rect([10, 43, 248, 30], 10, 0xffffff);
            if filtered() {
                self.label("×", [228, 43, 28, 30], 18, rgb(34, 47, 75), false, true);
            }
        }
        let hover = is_over();
        if n == 0 && total_count() > 0 && !hover {
            self.label("No matches", [10, 97, 248, 25], 14, WHITE, true, true);
            self.label(
                "Try another name or extension",
                [10, 122, 248, 22],
                12,
                MUTED,
                false,
                true,
            );
            return;
        }
        if n == 0 || hover {
            self.rect(
                [10, 43 + shift, 248, h - 54 - shift],
                12,
                if hover { BLUE } else { rgb(49, 58, 81) },
            );
            let mid = 43 + shift + (h - 54 - shift) / 2;
            self.label("↓", [10, mid - 34, 248, 34], 27, WHITE, true, true);
            self.label(
                if hover {
                    "Release to add"
                } else {
                    "Drop files here"
                },
                [10, mid, 248, 30],
                15,
                WHITE,
                true,
                true,
            );
            return;
        }
        for i in top..n.min(top + 4) {
            self.row(i, 43 + shift + 44 * (i - top));
        }
        if n > 4 {
            let thumb = (692 / n).max(24);
            self.rect([255, 43 + shift, 5, 173], 2, rgb(66, 73, 94));
            self.rect(
                [255, 43 + shift + (173 - thumb) * top / (n - 4), 5, thumb],
                2,
                MUTED,
            );
        }
        self.label(
            &if filtered() {
                format!("{n} of {} items", total_count())
            } else {
                geometry::counter(n, top)
            },
            [16, h - 43, 120, 34],
            13,
            MUTED,
            false,
            false,
        );
        if n > 1 {
            self.rect([137, h - 41, 119, 30], 15, BLUE);
            self.label(
                if filtered() {
                    "Drag results ↗"
                } else {
                    "Drag all ↗"
                },
                [137, h - 41, 119, 30],
                14,
                WHITE,
                true,
                true,
            );
        }
    }
}
unsafe fn paint(hwnd: HWND) {
    let mut ps: PAINTSTRUCT = zeroed();
    let screen = BeginPaint(hwnd, &mut ps);
    let mut bounds = RECT::default();
    GetClientRect(hwnd, &mut bounds);
    let dc = CreateCompatibleDC(screen);
    let bitmap = CreateCompatibleBitmap(screen, bounds.right, bounds.bottom);
    let old = SelectObject(dc, bitmap);
    Canvas(dc).contents();
    BitBlt(screen, 0, 0, bounds.right, bounds.bottom, dc, 0, 0, SRCCOPY);
    SelectObject(dc, old);
    DeleteObject(bitmap);
    DeleteDC(dc);
    EndPaint(hwnd, &ps);
}
unsafe fn tick() {
    let p = cursor();
    let down = GetAsyncKeyState(VK_LBUTTON as i32) < 0;
    if !down {
        GESTURE_SOURCE.set(None);
    } else if GESTURE_SOURCE.get().is_none() {
        let source = GetAncestor(WindowFromPoint(p), GA_ROOT);
        let mut name = [0u16; 128];
        let len = GetClassNameW(source, name.as_mut_ptr(), 128);
        let class = String::from_utf16_lossy(&name[..len as usize]);
        GESTURE_SOURCE.set(Some(matches!(
            class.as_str(),
            "CabinetWClass" | "ExploreWClass" | "Progman" | "WorkerW"
        )));
    }
    let mut gui: GUITHREADINFO = zeroed();
    gui.cbSize = size_of::<GUITHREADINFO>() as u32;
    if down && GetGUIThreadInfo(0, &mut gui) != 0 && gui.flags & GUI_INMOVESIZE != 0 {
        GESTURE_SOURCE.set(Some(false));
    }
    let now = GetTickCount64();
    let active = !EXTRA.get()
        && !BUSY.get()
        && GESTURE_SOURCE.get() == Some(true)
        && !PAUSED.get()
        && !is_dragging();
    if gesture(
        active,
        now as f64 / 1000.,
        p.x as f64 / DPI.get(),
        p.y as f64 / DPI.get(),
    ) {
        if total_count() == 0 {
            layout(true)
        } else {
            std::thread::spawn(|| {
                EXTRA.set(true);
                run_extra()
            });
        }
    }
    if down || total_count() > 0 || IsWindowVisible(WINDOW.get()) == 0 {
        RELEASE.set(None)
    } else if let Some(start) = RELEASE.get() {
        if now - start > 350 {
            closeTray()
        }
    } else {
        RELEASE.set(Some(now))
    }
}
unsafe fn toggle_link(hwnd: HWND) {
    let enabled = !LINKED.get();
    if !shortcut(enabled) {
        MessageBoxW(
            hwnd,
            w!("Could not change the Send to shortcut."),
            w!("FlickTray"),
            MB_ICONWARNING,
        );
        return;
    }
    LINKED.set(enabled);
    let value = u32::from(enabled);
    RegSetKeyValueW(
        HKEY_CURRENT_USER,
        w!("Software\\FlickTray"),
        w!("SendTo"),
        REG_DWORD,
        (&value as *const u32).cast(),
        4,
    );
}
unsafe fn menu(hwnd: HWND) {
    let menu = CreatePopupMenu();
    AppendMenuW(
        menu,
        MF_STRING,
        1,
        if PAUSED.get() {
            w!("Resume shake detection")
        } else {
            w!("Pause shake detection")
        },
    );
    AppendMenuW(
        menu,
        MF_STRING,
        2,
        if LINKED.get() {
            w!("Remove Send to shortcut")
        } else {
            w!("Add Send to shortcut")
        },
    );
    AppendMenuW(menu, MF_STRING, 3, w!("Quit FlickTray"));
    let pt = cursor();
    SetForegroundWindow(hwnd);
    let command = TrackPopupMenu(
        menu,
        TPM_RETURNCMD | TPM_RIGHTBUTTON,
        pt.x,
        pt.y,
        0,
        hwnd,
        null(),
    );
    DestroyMenu(menu);
    match command {
        1 => PAUSED.set(!PAUSED.get()),
        2 => toggle_link(hwnd),
        3 => PostQuitMessage(0),
        _ => {}
    }
}
unsafe fn actions_menu(hwnd: HWND, row: Option<usize>) {
    use std::{
        ffi::OsString,
        os::windows::ffi::{OsStrExt, OsStringExt},
        path::PathBuf,
    };
    let paths: Vec<_> = STATE.with_borrow(|tray| {
        (0..tray.files.len())
            .filter_map(|i| tray.files.get(i))
            .enumerate()
            .filter(|(i, _)| row.is_none() || row == Some(*i))
            .map(|(_, path)| path.clone())
            .collect()
    });
    if paths.is_empty() || is_dragging() || BUSY.get() {
        return;
    }
    BUSY.set(true);
    let popup = CreatePopupMenu();
    AppendMenuW(
        popup,
        MF_GRAYED,
        0,
        if row.is_none() {
            if filtered() {
                w!("Search results")
            } else {
                w!("Whole tray")
            }
        } else {
            w!("Selected item")
        },
    );
    for (id, label) in [
        (1, w!("Copy to Folder…")),
        (2, w!("Move to Folder…")),
        (3, w!("Create ZIP…")),
        (4, w!("Convert to PNG…")),
        (5, w!("Convert to JPEG…")),
    ] {
        AppendMenuW(popup, MF_STRING, id, label);
    }
    if paths.len() == 1 {
        AppendMenuW(popup, MF_STRING, 6, w!("Explorer actions and sharing…"));
    }
    let pt = cursor();
    SetForegroundWindow(hwnd);
    let cmd = TrackPopupMenu(
        popup,
        TPM_RETURNCMD | TPM_RIGHTBUTTON,
        pt.x,
        pt.y,
        0,
        hwnd,
        null(),
    );
    DestroyMenu(popup);
    let to_path = |v: &Vec<u16>| PathBuf::from(OsString::from_wide(&v[..v.len() - 1]));
    let mut folder = vec![0u16; 32768];
    if cmd == 6 {
        shell_options(paths[0].as_ptr());
    } else if cmd > 0 && pick_folder(folder.as_mut_ptr(), folder.len(), cmd == 2) {
        let end = folder.iter().position(|&v| v == 0).unwrap_or(folder.len());
        let dest = PathBuf::from(OsString::from_wide(&folder[..end]));
        let mut errors = Vec::new();
        if cmd < 3 {
            for path in &paths {
                let src = to_path(path);
                let Some(name) = src.file_name() else {
                    errors.push("Cannot transfer a drive root.".into());
                    continue;
                };
                let target = dest.join(name);
                if target.symlink_metadata().is_ok() || dest.starts_with(&src) {
                    errors.push(format!(
                        "{}: destination exists or is inside the source.",
                        src.display()
                    ));
                    continue;
                }
                if transfer(path.as_ptr(), folder.as_ptr(), cmd == 2) {
                    STATE.with_borrow_mut(|s| {
                        if let Some(i) = (0..s.files.len()).find(|&i| s.files.get(i) == Some(path))
                        {
                            s.remove(i);
                        }
                    });
                } else {
                    errors.push(format!("{} was skipped.", src.display()));
                }
            }
            if total_count() == 0 {
                closeTray()
            } else {
                layout(false)
            }
        } else {
            let files: Vec<_> = paths.iter().map(to_path).collect();
            if let Err(err) = actions::export(&files, &dest, cmd - 3) {
                errors.push(err.to_string());
            }
        }
        if !errors.is_empty() {
            let text: Vec<_> = errors.join("\n").encode_utf16().chain([0]).collect();
            MessageBoxW(hwnd, text.as_ptr(), w!("FlickTray"), MB_ICONWARNING);
        } else {
            let dir: Vec<_> = dest.as_os_str().encode_wide().chain([0]).collect();
            ShellExecuteW(
                hwnd,
                w!("open"),
                dir.as_ptr(),
                null(),
                null(),
                SW_SHOWNORMAL,
            );
        }
    }
    BUSY.set(false);
}
unsafe fn press(hwnd: HWND, l: LPARAM) {
    let x = (l as i16 as f64 / DPI.get()).trunc();
    let y = ((l >> 16) as i16 as f64 / DPI.get()).trunc();
    PRESS.set(None);
    if y < 43. && (137.0..225.0).contains(&x) && file_count() > 0 {
        actions_menu(hwnd, None);
        return;
    }
    if y >= 43. && y < 43. + offset() as f64 {
        if x >= 228. {
            reset_search();
        }
        return;
    }
    let y = if y >= 43. { y - offset() as f64 } else { y };
    use geometry::Action;
    match geometry::hit(file_count(), first_row(), x, y, false) {
        Action::Close => closeTray(),
        Action::Move => {
            SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION as usize, 0);
        }
        Action::Remove(i) => {
            remove_file(i as usize);
            if total_count() > 0 {
                layout(false)
            } else {
                closeTray()
            }
        }
        Action::Drag(i) => {
            PRESS.set(Some((i, cursor())));
            SetCapture(hwnd);
        }
        Action::None => {}
    }
}
#[no_mangle]
unsafe extern "system" fn proc(hwnd: HWND, msg: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    if !EXTRA.get() && TASKBAR.with(|id| msg == *id) {
        restore_icon();
        return 0;
    }
    match msg {
        WM_COMMAND if (w & 65535) == 801 && (w >> 16) == 0x300 && l != 0 => {
            query_changed(l as HWND);
        }
        WM_TIMER => tick(),
        WM_ERASEBKGND => return 1,
        WM_PAINT => paint(hwnd),
        WM_COPYDATA => {
            if l == 0 {
                return 0;
            }
            let copy = &*(l as *const COPYDATASTRUCT);
            if copy.dwData != 1234
                || copy.lpData.is_null()
                || !(4..=65536).contains(&copy.cbData)
                || copy.cbData % 2 != 0
            {
                return 0;
            }
            let path = copy.lpData.cast::<u16>();
            if *path.add(copy.cbData as usize / 2 - 1) != 0 {
                return 0;
            }
            add(path);
            if total_count() > 0 {
                layout(true)
            }
            return 1;
        }
        WM_DPICHANGED => {
            DPI.set(((w >> 16) & 65535) as f64 / 96.);
            if IsWindowVisible(hwnd) != 0 {
                layout(false)
            }
        }
        WM_MOUSEWHEEL => {
            let delta = WHEEL.get() + (w >> 16) as i16 as i32;
            scroll_rows(-delta / 120);
            WHEEL.set(delta % 120);
            redraw();
        }
        WM_LBUTTONDOWN if !BUSY.get() => press(hwnd, l),
        WM_RBUTTONUP => {
            let y = ((l >> 16) as i16 as f64 / DPI.get()) as i32;
            let y = y - offset();
            let row = if y >= 43 && y < 43 + 44 * file_count().min(4) {
                Some((first_row() + (y - 43) / 44) as usize)
            } else {
                None
            };
            actions_menu(hwnd, row);
        }
        WM_MOUSEMOVE if w & 1 != 0 => {
            if let Some((i, start)) = PRESS.get() {
                let p = cursor();
                if (p.x - start.x).abs() + (p.y - start.y).abs() >= px(5) {
                    PRESS.set(None);
                    ReleaseCapture();
                    dragOut(i);
                }
            }
        }
        WM_LBUTTONUP | WM_CAPTURECHANGED => {
            PRESS.set(None);
            if msg == WM_LBUTTONUP && GetCapture() == hwnd {
                ReleaseCapture();
            }
        }
        WM_CLOSE => closeTray(),
        id if id == WM_APP + 1 => match l as u32 {
            WM_LBUTTONUP if total_count() > 0 => layout(true),
            WM_LBUTTONUP | WM_RBUTTONUP => menu(hwnd),
            _ => {}
        },
        _ => return DefWindowProcW(hwnd, msg, w, l),
    }
    0
}

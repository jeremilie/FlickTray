use std::{
    cell::RefCell,
    ffi::{c_char, CStr, CString},
};

#[path = "../../shared/gesture.rs"]
mod gesture;
use gesture::Shake;
#[derive(Default)]
struct Shelf(Vec<CString>);
impl Shelf {
    fn add(&mut self, path: &CStr) -> bool {
        if path.to_bytes().first() != Some(&b'/') || self.0.iter().any(|p| p.as_c_str() == path) {
            return false;
        }
        self.0.push(path.into());
        true
    }
    fn remove(&mut self, index: usize) {
        if index < self.0.len() {
            self.0.remove(index);
        }
    }
}
// All callbacks run on the AppKit main thread. Returned paths are borrowed until removal.
thread_local! {

 static GESTURE: RefCell<Shake>=RefCell::default();
}
#[no_mangle]
extern "C" fn shake(active: bool, t: f64, x: f64, y: f64) -> bool {
    GESTURE.with(|s| s.borrow_mut().sample(active, t, [x, y]))
}
// One owned collection per floating panel. Only the main thread uses these handles.
#[no_mangle]
extern "C" fn new_shelf() -> *mut Shelf {
    Box::into_raw(Box::default())
}
#[no_mangle]
unsafe extern "C" fn free_shelf(s: *mut Shelf) {
    drop(Box::from_raw(s))
}
#[no_mangle]
unsafe extern "C" fn add_path(s: &mut Shelf, path: *const c_char) -> bool {
    !path.is_null() && s.add(CStr::from_ptr(path))
}
#[no_mangle]
extern "C" fn item_count(s: &Shelf) -> usize {
    s.0.len()
}
#[no_mangle]
extern "C" fn item_path(s: &Shelf, i: usize) -> *const c_char {
    s.0.get(i).map_or(std::ptr::null(), |p| p.as_ptr())
}
#[no_mangle]
extern "C" fn remove_item(s: &mut Shelf, i: usize) {
    s.remove(i)
}
#[no_mangle]
extern "C" fn clear_items(s: &mut Shelf) {
    s.0.clear()
}

#[no_mangle]
unsafe extern "C" fn export_files(
    files: *const *const c_char,
    count: usize,
    dir: *const c_char,
    kind: i32,
    err: *mut c_char,
    capacity: usize,
) -> bool {
    use std::{ffi::OsStr, os::unix::ffi::OsStrExt, path::PathBuf};
    let path = |p| PathBuf::from(OsStr::from_bytes(CStr::from_ptr(p).to_bytes()));
    let paths: Vec<_> = std::slice::from_raw_parts(files, count)
        .iter()
        .map(|&p| path(p))
        .collect();
    if let Err(e) = actions::export(&paths, &path(dir), kind) {
        let text = e.to_string();
        let len = text.len().min(capacity - 1);
        std::ptr::copy_nonoverlapping(text.as_ptr(), err.cast(), len);
        *err.add(len) = 0;
        return false;
    }
    true
}
extern "C" {
    fn run_app() -> i32;
}
fn main() {
    std::process::exit(unsafe { run_app() });
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn both_axes_and_reset() {
        let mut g = Shake::default();
        for axis in 0..2 {
            for (i, x) in [0., 36., -10., 20., -30., 10.].into_iter().enumerate() {
                let mut p = [0.; 2];
                p[axis] = x;
                assert_eq!(g.sample(true, i as f64 * 0.08, p), i == 3);
            }
            g.sample(false, 1., [0.; 2]);
        }
    }
    #[test]
    fn ignores_jitter_slow_motion_and_single_turn() {
        for (dt, points) in [
            (0.05, [0., 10., -9., 8., -1.]),
            (0.3, [0., 90., 0., 90., 0.]),
            (0.08, [0., 40., 80., 0., -80.]),
        ] {
            let mut g = Shake::default();
            for (i, x) in points.into_iter().enumerate() {
                assert!(!g.sample(true, i as f64 * dt, [x, 0.]));
            }
        }
    }
    #[test]
    fn shelf_is_ordered_and_unique() {
        let mut s = Shelf::default();
        assert!(s.add(c"/a"));
        assert!(s.add(c"/b"));
        assert!(!s.add(c"/a"));
        s.remove(0);
        assert_eq!(s.0[0].as_c_str(), c"/b");
    }
}
#[path = "../../shared/actions.rs"]
mod actions;
#[path = "../../shared/geometry.rs"]
mod geometry;
mod panel;

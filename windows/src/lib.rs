#[path = "../../shared/gesture.rs"]
mod gesture;
use gesture::Shake;
#[path = "../../shared/search.rs"]
mod search;
use std::cell::RefCell;
#[derive(Default)]
struct Tray {
    files: search::Files<Vec<u16>>,
    top: usize,
    gesture: Shake,
}
impl Tray {
    fn add(&mut self, path: &[u16]) {
        if path.len() < 2 {
            return;
        }
        let text = String::from_utf16_lossy(&path[..path.len() - 1]);
        let name = text
            .trim_end_matches(['/', '\\'])
            .rsplit(['/', '\\'])
            .next()
            .unwrap_or("");
        if self.files.add(path.to_vec(), name) {
            self.top = self.files.len().saturating_sub(4);
        }
    }
    fn search(&mut self, query: &str) {
        self.files.search(query);
        self.top = 0;
    }
    fn scroll(&mut self, by: isize) {
        self.top = self
            .top
            .saturating_add_signed(by)
            .min(self.files.len().saturating_sub(4));
    }
    fn remove(&mut self, index: usize) {
        if index < self.files.len() {
            self.files.remove(index);
        }
        self.scroll(0);
    }
}
thread_local! {static STATE:RefCell<Tray>=RefCell::default();}
#[no_mangle]
extern "C" fn gesture(active: bool, time: f64, x: f64, y: f64) -> bool {
    STATE.with_borrow_mut(|s| s.gesture.sample(active, time, [x, y]))
}
// All native calls are on the window thread. The caller supplies a terminated UTF-16 slice.
#[no_mangle]
unsafe extern "C" fn push_file(p: *const u16, n: usize) {
    let path = std::slice::from_raw_parts(p, n);
    if path.last() == Some(&0) {
        STATE.with_borrow_mut(|s| s.add(path));
    }
}
#[no_mangle]
extern "C" fn file_at(i: usize) -> *const u16 {
    STATE.with_borrow(|s| s.files.get(i).map_or(std::ptr::null(), |p| p.as_ptr()))
}
#[no_mangle]
extern "C" fn file_count() -> i32 {
    STATE.with_borrow(|s| s.files.len() as i32)
}
#[no_mangle]
extern "C" fn total_count() -> i32 {
    STATE.with_borrow(|s| s.files.total() as i32)
}
#[no_mangle]
extern "C" fn first_row() -> i32 {
    STATE.with_borrow(|s| s.top as i32)
}
#[no_mangle]
extern "C" fn scroll_rows(n: i32) {
    STATE.with_borrow_mut(|s| s.scroll(n as isize))
}
#[no_mangle]
extern "C" fn remove_file(i: usize) {
    STATE.with_borrow_mut(|s| s.remove(i))
}
#[no_mangle]
extern "C" fn dismiss() {
    STATE.with_borrow_mut(|s| *s = Tray::default())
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
    fn unicode_scroll_and_clear() {
        for i in 0..10 {
            let p: Vec<u16> = format!("C:\\旅行\\{i}.png\0").encode_utf16().collect();
            for _ in 0..2 {
                unsafe {
                    push_file(p.as_ptr(), p.len());
                }
            }
        }
        assert_eq!((file_count(), first_row()), (10, 6));
        scroll_rows(-40);
        assert_eq!(first_row(), 0);
        scroll_rows(50);
        remove_file(7);
        assert_eq!(first_row(), 5);
        STATE.with_borrow_mut(|s| s.search("旅行"));
        assert_eq!(file_count(), 0); // Match the item name, not its parent directory.
        assert_eq!(total_count(), 9);
        STATE.with_borrow_mut(|s| s.search("8.PNG"));
        assert_eq!(file_count(), 1);
        remove_file(0);
        assert_eq!(total_count(), 8);
        STATE.with_borrow_mut(|s| s.search(""));
        assert_eq!(file_count(), 8);
        dismiss();
        assert_eq!((file_count(), first_row()), (0, 0));
    }
}

#[path = "../../shared/actions.rs"]
mod actions;
#[cfg(windows)]
mod desktop;
#[path = "../../shared/geometry.rs"]
mod geometry;

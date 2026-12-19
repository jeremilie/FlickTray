// The AppKit view owns the native event and drawing objects. This module makes
// the decisions about the tray in logical points, independent of screen scale.
use super::{
    geometry::{self, Action},
    item_count, remove_item, Shelf,
};
use std::{cell::Cell, ffi::c_char};

#[no_mangle]
extern "C" fn shelf_height(s: &Shelf) -> f64 {
    geometry::height(item_count(s) as i32) as f64 + if s.0.show_search() { 36. } else { 0. }
}

#[no_mangle]
unsafe extern "C" fn tray_counter(s: &Shelf, top: i32, buffer: *mut c_char, capacity: usize) {
    let text = if s.0.filtered() {
        format!("{} of {} items", s.0.len(), s.0.total())
    } else {
        geometry::counter(item_count(s) as i32, top)
    };
    if text.len() < capacity {
        std::ptr::copy_nonoverlapping(text.as_ptr(), buffer.cast(), text.len());
        *buffer.add(text.len()) = 0;
    }
}

#[no_mangle]
extern "C" fn tray_press(s: &mut Shelf, top: i32, x: f64, y: f64) -> i32 {
    match geometry::hit(item_count(s) as i32, top, x, y, true) {
        Action::Close => -3,
        Action::Move => -4,
        Action::Remove(i) => {
            remove_item(s, i as usize);
            -5
        }
        Action::Drag(index) => index,
        Action::None => -1,
    }
}

#[derive(Default)]
struct Visibility {
    released_at: Option<f64>,
}
impl Visibility {
    // Give the destination callback time to turn mouse-up into a completed drop.
    fn hide(&mut self, active: bool, visible: bool, has_files: bool, time: f64) -> bool {
        if active || !visible || has_files {
            self.released_at = None;
            return false;
        }
        let start = *self.released_at.get_or_insert(time);
        if time - start >= 0.35 {
            self.released_at = None;
            true
        } else {
            false
        }
    }
}
thread_local! {
 static VISIBILITY:Cell<Visibility>=Cell::default();
}
#[no_mangle]
extern "C" fn hide_empty(s: &Shelf, active: bool, visible: bool, time: f64) -> bool {
    VISIBILITY.with(|state| {
        let mut visibility = state.take();
        let hide = visibility.hide(active, visible, s.0.total() > 0, time);
        state.set(visibility);
        hide
    })
}

#[repr(C)]
pub struct Scrollbar {
    y: f64,
    length: f64,
}
#[no_mangle]
extern "C" fn tray_scrollbar(n: i32, top: i32) -> Scrollbar {
    let track = (44 * geometry::ROWS - 3) as f64;
    let length = (track * geometry::ROWS as f64 / n as f64).max(24.);
    let progress = top as f64 / (n - geometry::ROWS) as f64;
    Scrollbar {
        y: 43. + progress * (track - length),
        length,
    }
}

#[no_mangle]
extern "C" fn tray_scroll(delta: f64, precise: bool, remainder: &mut f64) -> i32 {
    *remainder += if precise { delta } else { 44. * delta };
    let steps = (*remainder / 44.) as i32;
    *remainder -= steps as f64 * 44.;
    steps
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn completion_cancels_pending_hide() {
        let mut v = Visibility::default();
        assert!(!v.hide(false, true, false, 1.));
        assert!(!v.hide(false, true, true, 1.4));
        assert!(!v.hide(false, true, false, 2.));
        assert!(!v.hide(true, true, false, 2.5));
        assert!(!v.hide(false, true, false, 3.));
        assert!(v.hide(false, true, false, 3.36));
    }
    #[test]
    fn scroll_preserves_fractional_trackpad_input() {
        let mut remainder = 0.;
        assert_eq!(tray_scroll(32.5, true, &mut remainder), 0);
        assert_eq!(tray_scroll(15., true, &mut remainder), 1);
        assert_eq!(remainder, 3.5);
        assert_eq!(tray_scroll(2., false, &mut remainder), 2);
        for count in [5, 8, 300] {
            let end = tray_scrollbar(count, count - 4);
            assert_eq!(tray_scrollbar(count, 0).y, 43.);
            assert_eq!(end.y + end.length, 216.);
        }
    }
}

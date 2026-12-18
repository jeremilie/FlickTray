// All positions are logical points, before the platform DPI transform.
pub const ROWS: i32 = 4;
pub fn height(n: i32) -> i32 {
    if n == 0 {
        148
    } else {
        92 + 44 * n.min(ROWS)
    }
}
pub fn counter(n: i32, top: i32) -> String {
    match n {
        1 => "1 item".into(),
        0..=ROWS => format!("{n} items"),
        _ => format!("{}–{} of {n}", top + 1, top + ROWS),
    }
}
#[derive(Debug, PartialEq)]
pub enum Action {
    Close,
    Move,
    Drag(i32),
    Remove(i32),
    None,
}
pub fn hit(n: i32, top: i32, x: f64, y: f64, mac: bool) -> Action {
    if y < 43. {
        return if x >= 228. {
            Action::Close
        } else {
            Action::Move
        };
    }
    if n > 1 && y >= (height(n) - 41) as f64 && x >= 137. {
        return Action::Drag(-2);
    }
    let row = ((y - 43.) / 44.) as i32;
    if row >= ROWS || top + row >= n {
        return Action::None;
    }
    if x >= 249. && (!mac || n > ROWS) {
        return Action::None;
    }
    let remove_at = if mac {
        if n > ROWS {
            219.
        } else {
            228.
        }
    } else {
        220.
    };
    if x >= remove_at {
        Action::Remove(top + row)
    } else {
        Action::Drag(top + row)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn empty_single_and_scrolled() {
        assert_eq!(
            [0, 1, 2, 3, 4, 5].map(height),
            [148, 136, 180, 224, 268, 268]
        );
        assert_eq!(counter(9, 5), "6–9 of 9");
        for mac in [true, false] {
            assert_eq!(hit(0, 0, 80., 65., mac), Action::None);
            assert_eq!(hit(1, 0, 154., 111., mac), Action::None);
            assert_eq!(hit(9, 5, 125., 190., mac), Action::Drag(8));
            assert_eq!(hit(9, 5, 232., 190., mac), Action::Remove(8));
            assert_eq!(hit(9, 5, 256., 190., mac), Action::None);
            assert_eq!(hit(9, 5, 171., 231., mac), Action::Drag(-2));
            assert_eq!(hit(9, 5, 232., 22., mac), Action::Close);
        }
    }
}

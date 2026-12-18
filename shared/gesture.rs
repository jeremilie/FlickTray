#[derive(Default)]
struct Axis {
    extreme: f64,
    direction: i8,
    turns: u8,
}
impl Axis {
    fn start(at: f64) -> Self {
        Self {
            extreme: at,
            ..Self::default()
        }
    }
    fn sample(&mut self, at: f64) -> bool {
        let delta = at - self.extreme;
        let sign = if delta > 0. { 1 } else { -1 };
        if self.direction == sign {
            self.extreme = at;
        } else if delta.abs() >= 24. {
            if self.direction != 0 {
                self.turns += 1;
            }
            self.direction = sign;
            self.extreme = at;
        }
        self.turns >= 2
    }
}
#[derive(Default)]
pub struct Shake {
    axes: Option<[Axis; 2]>,
    start: f64,
    last_motion: f64,
    last: [f64; 2],
    fired: bool,
}
impl Shake {
    pub fn sample(&mut self, dragging: bool, time: f64, point: [f64; 2]) -> bool {
        if !dragging {
            *self = Self::default();
            return false;
        }
        if self.fired {
            return false;
        }
        if self.axes.is_none() || time - self.start > 0.78 || time - self.last_motion > 0.22 {
            self.axes = Some(point.map(Axis::start));
            self.start = time;
            self.last_motion = time;
        }
        if point != self.last {
            self.last_motion = time;
            self.last = point;
        }
        let [x, y] = self.axes.as_mut().unwrap();
        self.fired = x.sample(point[0]) || y.sample(point[1]);
        self.fired
    }
}

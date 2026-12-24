use super::*;
#[derive(Default)]
struct Rate {
    time: f64,
    bytes: u64,
    speed: f64,
}
impl Rate {
    fn read(&mut self, t: f64, bytes: u64, total: u64) -> (u64, u64) {
        let dt = t - self.time;
        if dt >= 0.25 {
            let instant = bytes.saturating_sub(self.bytes) as f64 / dt;
            let alpha = 1.0 - (-dt / 2.5).exp();
            self.speed = if self.speed == 0. || dt >= 5. {
                instant
            } else {
                self.speed + (instant - self.speed) * alpha
            };
            self.time = t;
            self.bytes = bytes;
        }
        let eta = if bytes >= total {
            0
        } else if t < 1.0 || self.speed < 1. {
            u64::MAX
        } else {
            ((total - bytes) as f64 / self.speed).ceil() as u64
        };
        (self.speed as u64, eta)
    }
}
pub struct Meter {
    sink: Sink,
    rate: Rate,
    start: Instant,
    last: f64,
    pub completed: u64,
    pub size: u64,
    total: u64,
    high: u64,
}
impl Meter {
    pub fn new(sink: Sink, total: u64) -> Self {
        Self {
            sink,
            rate: Rate::default(),
            start: Instant::now(),
            last: -1.,
            completed: 0,
            size: 0,
            total,
            high: 0,
        }
    }
    pub fn report(&mut self, n: u64, force: bool) {
        let t = self.start.elapsed().as_secs_f64();
        self.high = self.high.max(self.completed + n.min(self.size));
        if !force && t - self.last < 0.125 {
            return;
        }
        let (bps, eta) = self.rate.read(t, self.high, self.total);
        self.sink.send(5, "", self.high, self.total, bps, eta);
        self.last = t;
    }
}
pub extern "C" fn tick(n: u64, wire: u64, ptr: *const c_void) -> i32 {
    let meter = unsafe { &mut *(ptr as *mut Meter) };
    // libmtp includes protocol headers in the counter. Keep UI progress in payload bytes.
    meter.report(n.saturating_sub(wire.saturating_sub(meter.size)), false);
    CANCEL.load(Ordering::Relaxed) as i32
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn warmup_and_finish() {
        let mut r = Rate::default();
        assert_eq!(r.read(0.5, 50, 1000).1, u64::MAX);
        assert_eq!(r.read(1., 100, 1000), (100, 9));
        assert_eq!(r.read(10., 1000, 1000).1, 0);
    }
    #[test]
    fn smoothing_and_stalls() {
        let mut r = Rate::default();
        assert_eq!(r.read(1., 0, 1000), (0, u64::MAX));
        assert_eq!(r.read(2., 100, 1000), (100, 9));
        let speed = r.read(3., 300, 1000).0;
        assert!(speed > 100 && speed < 200);
        assert_eq!(r.read(10., 300, 1000), (0, u64::MAX));
    }
    #[test]
    fn large_files() {
        let mut r = Rate::default();
        assert_eq!(r.read(2., 1 << 32, 1 << 34).1, 6);
    }
}

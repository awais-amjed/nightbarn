//! The limiter that keeps a boosted sound from distorting: the mic test's
//! volume (`mic_test::boost`) and a call clip's (`call_clip::volume`). The
//! call's own mic goes through the same algorithm with the same constants in
//! the runner (`native/noise_filter/limiter.h`).

use std::collections::VecDeque;

/// How fast the limiter lets go once a loud syllable has passed.
const RELEASE_SECONDS: f32 = 0.1;

/// How far ahead the limiter looks: the gain starts down this long before a
/// peak, so it is never pinned to the ceiling for the peak itself, which is
/// heard as a fuzz on loud vowels.
const LOOK_AHEAD_SECONDS: f32 = 0.0015;

/// How long the limiter holds the gain down after a peak before letting go:
/// longer than one pitch period of a low voice, or the gain would rise and
/// fall with every cycle of it, which is distortion of its own.
const HOLD_SECONDS: f32 = 0.02;

/// The gain that holds a sound under a ceiling, step by step.
///
/// Given, for each sample, the gain it needs to stay under the ceiling (1
/// when it does already), it takes the least of those over the look-ahead and
/// the hold; lets that back up towards 1 over [`RELEASE_SECONDS`]; and gives
/// the mean of the last look-ahead's worth of it, which is for the sample a
/// look-ahead ago. Every value in that mean comes from a window holding the
/// sample it is applied to, so none is more than that sample needs, and the
/// ceiling holds; the mean makes the gain glide down over the look-ahead
/// instead of stepping.
pub(crate) struct Limiter {
    look_ahead: usize,
    /// Look-ahead and hold together: how far back the least gain is taken.
    window: u64,
    release: f32,
    /// Samples seen.
    count: u64,
    /// The last look-ahead's held gains, and their sum.
    held: Vec<f32>,
    held_sum: f64,
    /// The gain held after the latest sample.
    hold: f32,
    /// The gains needed over the window that are less than every one needed
    /// after them, by sample number: the least is at the front.
    least: VecDeque<(u64, f32)>,
}

impl Limiter {
    pub(crate) fn new(rate: u32) -> Self {
        let rate = rate as f32;
        let look_ahead = ((LOOK_AHEAD_SECONDS * rate).round() as usize).max(1);
        let window = look_ahead + (HOLD_SECONDS * rate).round() as usize;
        Self {
            look_ahead,
            window: window as u64,
            release: (-1.0 / (RELEASE_SECONDS * rate)).exp(),
            count: 0,
            held: vec![1.0; look_ahead],
            held_sum: look_ahead as f64,
            hold: 1.0,
            least: VecDeque::with_capacity(window),
        }
    }

    /// Samples looked ahead: a gain given is for the sample one fewer ago.
    pub(crate) fn look_ahead(&self) -> usize {
        self.look_ahead
    }

    /// Takes the gain the next sample `needs`, and gives the one to apply to
    /// the sample `look_ahead() - 1` before it.
    pub(crate) fn next(&mut self, needs: f32) -> f32 {
        let n = self.count;
        self.count += 1;
        // Out of the window first, so the queue never holds more than it.
        while self
            .least
            .front()
            .is_some_and(|&(i, _)| i + self.window <= n)
        {
            self.least.pop_front();
        }
        while self.least.back().is_some_and(|&(_, g)| g >= needs) {
            self.least.pop_back();
        }
        self.least.push_back((n, needs));
        let least = self.least.front().map_or(1.0, |&(_, g)| g);
        self.hold = least.min(1.0 - (1.0 - self.hold) * self.release);

        let slot = (n % self.look_ahead as u64) as usize;
        self.held_sum += f64::from(self.hold) - f64::from(self.held[slot]);
        self.held[slot] = self.hold;
        if slot == 0 {
            // Summed afresh once a look-ahead, so rounding never builds up.
            self.held_sum = self.held.iter().map(|&h| f64::from(h)).sum();
        }
        (self.held_sum / self.look_ahead as f64) as f32
    }
}

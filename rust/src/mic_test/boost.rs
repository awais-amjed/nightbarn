//! The mic volume, applied to what the test reads, so the meter and the
//! playback answer to it as the call does. The call's own is in the runner's
//! filter (`native/noise_filter`), which the test does not go through; this
//! is the same gain and the same limiter.

use std::sync::atomic::{AtomicU32, Ordering};

use crate::limiter::Limiter;

/// The loudest a boosted voice may come out: 2 dB under full scale, as the
/// call's ceiling is (why is there).
const CEILING: f32 = 0.79 * i16::MAX as f32;

/// The mic volume as a gain, as an `f32`'s bits so a drag on the slider
/// reaches a running test. 1 to begin with.
static GAIN: AtomicU32 = AtomicU32::new(0x3f80_0000);

pub(crate) fn set_gain(gain: f32) {
    // 0 is the slider at its foot, which is silence: taken for nonsense, it
    // sent the microphone at full volume there (until Nov 11 2026).
    let gain = if gain.is_finite() && gain >= 0.0 {
        gain
    } else {
        1.0
    };
    GAIN.store(gain.to_bits(), Ordering::Relaxed);
}

fn gain() -> f32 {
    f32::from_bits(GAIN.load(Ordering::Relaxed))
}

/// One test's mic volume.
///
/// The voice comes out the limiter's look-ahead late at every volume, 1
/// included, so that dragging the slider across 100% never makes it jump.
pub(super) struct Boost {
    limiter: Limiter,
    /// The last look-ahead's boosted samples, oldest next to be written.
    delayed: Vec<f32>,
    /// The slot the next sample goes in.
    slot: usize,
}

impl Boost {
    pub(super) fn new(sample_rate: u32) -> Self {
        let limiter = Limiter::new(sample_rate);
        Self {
            delayed: vec![0.0; limiter.look_ahead()],
            limiter,
            slot: 0,
        }
    }

    /// Applies the mic volume to `samples` as they stand.
    pub(super) fn apply(&mut self, samples: &mut [i16]) {
        self.apply_gain(samples, gain());
    }

    /// Below or at 1 the samples are only scaled, late by the look-ahead
    /// like the rest; above it they are limited as well.
    fn apply_gain(&mut self, samples: &mut [i16], gain: f32) {
        for s in samples.iter_mut() {
            *s = self.next(f32::from(*s) * gain, gain > 1.0).round() as i16;
        }
    }

    /// Takes one boosted sample and gives back the one a look-ahead ago.
    fn next(&mut self, boosted: f32, limit: bool) -> f32 {
        let needs = if limit && boosted.abs() > CEILING {
            CEILING / boosted.abs()
        } else {
            1.0
        };
        let held = self.limiter.next(needs);
        self.delayed[self.slot] = boosted;
        self.slot = (self.slot + 1) % self.delayed.len();
        self.delayed[self.slot] * held
    }

    /// How many samples late the voice comes out.
    #[cfg(test)]
    fn delay(&self) -> usize {
        self.limiter.look_ahead() - 1
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `samples` through a fresh limiter at `rate`, with enough silence after
    /// for the last of them to come out, and the output lined up with them.
    fn through(samples: &[i16], gain: f32, rate: u32) -> Vec<i16> {
        let mut boost = Boost::new(rate);
        let delay = boost.delay();
        let mut out: Vec<i16> = samples.to_vec();
        out.extend(std::iter::repeat_n(0, delay));
        boost.apply_gain(&mut out, gain);
        out.split_off(delay)
    }

    /// A sine at `hz` and `level` (of full scale), `seconds` long.
    fn sine(hz: f32, level: f32, seconds: f32, rate: u32) -> Vec<i16> {
        (0..(seconds * rate as f32) as usize)
            .map(|i| {
                let t = i as f32 / rate as f32;
                (level * f32::from(i16::MAX) * (std::f32::consts::TAU * hz * t).sin()).round()
                    as i16
            })
            .collect()
    }

    #[test]
    fn one_leaves_the_voice_alone_only_late() {
        let samples = vec![100, -32768, 32767, 5, -5];
        let mut boost = Boost::new(48_000);
        let delay = boost.delay();
        assert_eq!(delay, 71);
        let mut out = samples.clone();
        out.extend(std::iter::repeat_n(0, delay));
        boost.apply_gain(&mut out, 1.0);
        assert!(out[..delay].iter().all(|&s| s == 0));
        assert_eq!(out[delay..], samples[..]);
    }

    #[test]
    fn below_one_scales() {
        assert_eq!(through(&[1000, -1000], 0.5, 16_000), vec![500, -500]);
    }

    #[test]
    fn a_quiet_voice_is_boosted_in_full() {
        assert_eq!(
            through(&[1000, -2000, 500], 4.0, 16_000),
            vec![4000, -8000, 2000]
        );
    }

    #[test]
    fn a_loud_voice_is_held_under_the_ceiling_not_cut_flat() {
        // A 200 Hz sine near full scale, boosted four times over.
        let original: Vec<i16> = (0..1600)
            .map(|i| (30_000.0 * (i as f32 * 0.0785).sin()) as i16)
            .collect();
        let samples = through(&original, 4.0, 16_000);
        assert!(samples.iter().all(|s| f32::from(s.abs()) <= CEILING + 1.0));
        // Still the same wave, only quieter: the gain is steady across it.
        // Cut off flat, it would be 4 near the zero crossings and barely 1 at
        // the crests.
        let gains: Vec<f32> = original
            .iter()
            .zip(&samples)
            .skip(100)
            .filter(|(a, _)| a.abs() > 2000)
            .map(|(a, b)| f32::from(*b) / f32::from(*a))
            .collect();
        let (low, high) = gains
            .iter()
            .fold((f32::MAX, 0f32), |(l, h), g| (l.min(*g), h.max(*g)));
        assert!(high / low < 1.01, "gain swung from {low} to {high}");
    }

    #[test]
    fn a_loud_vowel_comes_out_clean() {
        // The old limiter, which took the gain down at once on each peak,
        // pinned 8% of these samples to the ceiling: what was left once the
        // tone was taken out was only 42 dB under it.
        let rate = 48_000;
        let samples = through(&sine(180.0, 0.7, 2.0, rate), 2.0, rate);
        let settled = &samples[rate as usize / 5..];
        assert!(settled.iter().all(|s| f32::from(s.abs()) <= CEILING + 1.0));
        let under = tone_to_rest_db(settled, 180.0, rate);
        assert!(
            under > 60.0,
            "the rest is only {under:.1} dB under the tone"
        );
    }

    /// How far under the tone at `hz` everything else in `samples` is, in dB.
    fn tone_to_rest_db(samples: &[i16], hz: f32, rate: u32) -> f64 {
        let w = std::f64::consts::TAU * f64::from(hz) / f64::from(rate);
        let (mut ss, mut cc, mut sc, mut ys, mut yc) = (0.0, 0.0, 0.0, 0.0, 0.0);
        for (i, &y) in samples.iter().enumerate() {
            let (s, c, y) = ((w * i as f64).sin(), (w * i as f64).cos(), f64::from(y));
            ss += s * s;
            cc += c * c;
            sc += s * c;
            ys += y * s;
            yc += y * c;
        }
        let det = ss * cc - sc * sc;
        let (a, b) = ((ys * cc - yc * sc) / det, (yc * ss - ys * sc) / det);
        let (mut tone, mut rest) = (0.0, 0.0);
        for (i, &y) in samples.iter().enumerate() {
            let fit = a * (w * i as f64).sin() + b * (w * i as f64).cos();
            tone += fit * fit;
            rest += (f64::from(y) - fit).powi(2);
        }
        10.0 * (tone / rest).log10()
    }

    #[test]
    fn a_sudden_shout_stays_under_the_ceiling() {
        let mut samples = vec![0i16; 4800];
        samples.extend(sine(300.0, 1.0, 0.2, 48_000));
        let out = through(&samples, 4.0, 48_000);
        assert!(out.iter().all(|s| f32::from(s.abs()) <= CEILING + 1.0));
    }

    #[test]
    fn the_gain_comes_back_after_a_peak() {
        let mut boost = Boost::new(16_000);
        boost.apply_gain(&mut [30_000], 4.0);
        // A second of quiet later, the quiet is boosted in full again.
        let mut quiet = vec![100; 16_000];
        boost.apply_gain(&mut quiet, 4.0);
        assert_eq!(*quiet.last().unwrap(), 400);
    }

    #[test]
    fn a_nonsense_gain_is_one() {
        set_gain(f32::NAN);
        assert_eq!(gain(), 1.0);
        set_gain(-1.0);
        assert_eq!(gain(), 1.0);
        set_gain(2.0);
        assert_eq!(gain(), 2.0);
        // The slider at 0% is silence, not nonsense.
        set_gain(0.0);
        assert_eq!(gain(), 0.0);
        set_gain(1.0);
    }

    #[test]
    fn a_gain_of_nothing_is_silence() {
        let mut boost = Boost::new(48_000);
        let mut loud = vec![20_000; 4_800];
        boost.apply_gain(&mut loud, 0.0);
        assert!(loud.iter().all(|&s| s == 0));
    }
}

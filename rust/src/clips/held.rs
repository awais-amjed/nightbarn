//! What a sound decodes to, held at 48 kHz at most.
//!
//! These files come from other people, and what is held is sized from the
//! rate a file states: half a megabyte of silence stating 384 kHz was over
//! 1 GB of samples in ten minutes, and as much again for each copy (Dec 2026).
//! Nothing Nightbarn plays a sound on, nor an MP3, takes more than 48 kHz, so a
//! higher rate is brought down as it decodes and never held. On Linux
//! GStreamer is asked for 48 kHz, and on the Mac Apple's converter is.

use super::Pcm;
use crate::resample::Resampler;

/// The highest rate a decoded sound is held at.
pub(super) const MOST_RATE: u32 = 48_000;

/// A sound being decoded, in one or two channels, up to a length.
pub(super) struct Held {
    channels: usize,
    rate: u32,
    /// The most frames kept.
    most: usize,
    /// Each channel's way down to [`rate`]; empty when it is there already.
    down: Vec<Vec<Resampler>>,
    samples: Vec<i16>,
}

impl Held {
    /// For a sound that decodes to [channels] at [stated] samples a second,
    /// of which [max_ms] is kept.
    pub(super) fn new(channels: usize, stated: u32, max_ms: u32) -> Held {
        let rate = stated.min(MOST_RATE);
        let down = if stated > MOST_RATE {
            (0..channels).map(|_| steps(stated)).collect()
        } else {
            Vec::new()
        };
        Held {
            channels,
            rate,
            most: (u64::from(rate) * u64::from(max_ms) / 1000) as usize,
            down,
            samples: Vec::new(),
        }
    }

    /// Whether it holds all that will be kept.
    pub(super) fn full(&self) -> bool {
        self.samples.len() / self.channels >= self.most
    }

    /// Adds [decoded], whole frames interleaved in the sound's channels.
    pub(super) fn add(&mut self, decoded: &[i16]) {
        if self.down.is_empty() {
            self.samples.extend_from_slice(decoded);
            return;
        }
        // Each channel is given as many samples as the others, so each
        // answers as many.
        let sides: Vec<Vec<i16>> = self
            .down
            .iter_mut()
            .enumerate()
            .map(|(side, steps)| {
                let one = decoded.iter().skip(side).step_by(self.channels).copied();
                steps.iter_mut().fold(one.collect(), |from: Vec<i16>, step| {
                    let mut to = Vec::with_capacity(from.len());
                    step.process(&from, &mut to);
                    to
                })
            })
            .collect();
        for frame in 0..sides[0].len() {
            self.samples.extend(sides.iter().map(|side| side[frame]));
        }
    }

    pub(super) fn finish(mut self) -> Result<Pcm, String> {
        self.samples.truncate(self.most * self.channels);
        if self.samples.is_empty() {
            return Err("No sound in the file".to_string());
        }
        Ok(Pcm {
            samples: self.samples,
            channels: self.channels as u16,
            rate: self.rate,
        })
    }
}

/// [from] halved until 48 kHz is within a half: the resampler reaches a fixed
/// number of samples each way, too few to go further in one step without
/// taking treble along.
fn steps(from: u32) -> Vec<Resampler> {
    let mut steps = Vec::new();
    let mut rate = from;
    while rate > MOST_RATE {
        let to = (rate / 2).max(MOST_RATE);
        steps.push(Resampler::new(rate, to));
        rate = to;
    }
    steps
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A tone on the left at [hz] and silence on the right, given in blocks
    /// of [block] frames.
    fn held(rate: u32, hz: f64, ms: usize, block: usize, max_ms: u32) -> Pcm {
        let mut held = Held::new(2, rate, max_ms);
        let sound: Vec<i16> = (0..rate as usize * ms / 1000)
            .flat_map(|n| {
                let at = std::f64::consts::TAU * hz * n as f64 / f64::from(rate);
                [(at.sin() * 10_000.0) as i16, 0]
            })
            .collect();
        for block in sound.chunks(block * 2) {
            held.add(block);
        }
        held.finish().unwrap()
    }

    fn loudest(samples: impl Iterator<Item = i16>) -> i16 {
        samples.map(|s| s.saturating_abs()).max().unwrap()
    }

    #[test]
    fn a_rate_of_48_khz_or_less_is_kept_as_it_is() {
        for rate in [8_000, 44_100, 48_000] {
            let pcm = held(rate, 440.0, 500, 700, 10_000);
            assert_eq!((pcm.rate, pcm.channels), (rate, 2));
            assert_eq!(pcm.samples.len(), rate as usize);
        }
    }

    #[test]
    fn a_higher_one_comes_down_with_its_length_level_and_sides() {
        for rate in [50_000, 88_200, 96_000, 176_400, 192_000, 384_000] {
            let pcm = held(rate, 10_000.0, 500, 700, 10_000);
            assert_eq!((pcm.rate, pcm.channels), (48_000, 2));
            assert!((498..=500).contains(&pcm.ms()), "{rate}: {} ms", pcm.ms());
            let left = loudest(pcm.samples.iter().step_by(2).skip(200).copied());
            assert!((9_700..=10_300).contains(&left), "{rate}: {left}");
            assert_eq!(loudest(pcm.samples.iter().skip(1).step_by(2).copied()), 0);
        }
    }

    #[test]
    fn what_48_khz_cannot_hold_does_not_fold_back() {
        for rate in [96_000, 192_000, 384_000] {
            let pcm = held(rate, 31_000.0, 500, 700, 10_000);
            let left = loudest(pcm.samples.iter().step_by(2).skip(200).copied());
            assert!(left < 200, "{rate}: {left}");
        }
    }

    #[test]
    fn it_is_full_at_the_most_whatever_the_rate() {
        for rate in [44_100, 384_000] {
            let mut held = Held::new(1, rate, 100);
            let block = vec![0; rate as usize / 100];
            for _ in 0..9 {
                held.add(&block);
            }
            assert!(!held.full());
            held.add(&block);
            held.add(&block);
            assert!(held.full());
            assert_eq!(held.finish().unwrap().ms(), 100);
        }
    }

    #[test]
    fn nothing_decoded_is_no_sound() {
        assert!(Held::new(2, 96_000, 1_000).finish().is_err());
    }
}

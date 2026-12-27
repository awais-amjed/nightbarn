//! The trim view's volume slider: a clip made louder or quieter, before it is
//! played, saved, sent or put on the soundboard.

use crate::limiter::Limiter;

/// The loudest a boosted clip may come out: the mic volume's ceiling, 2 dB
/// under full scale, as an MP3 does not give back exactly the wave it was
/// handed either.
const CEILING: f32 = 0.79;

/// `pcm` (interleaved 16-bit) with its volume changed by `db`, no sample
/// moved in time. Turned up, its loud parts are held back rather than cut off
/// flat, both sides by the same, or a voice on one would shift the balance.
///
/// The ceiling is the clip's own peak where that is higher: held under it, a
/// clip that already reaches full scale would come out quieter for being
/// turned up a little.
pub(crate) fn volume(mut pcm: Vec<i16>, rate: u32, channels: u16, db: f32) -> Vec<i16> {
    let channels = usize::from(channels);
    if channels == 0 || rate == 0 || !db.is_finite() || db == 0.0 {
        return pcm;
    }
    let gain = 10f32.powf(db / 20.0);
    if gain < 1.0 {
        for sample in &mut pcm {
            *sample = (f32::from(*sample) * gain).round() as i16;
        }
        return pcm;
    }
    let peak = |samples: &[i16]| samples.iter().map(|&s| f32::from(s).abs()).fold(0.0, f32::max);
    let ceiling = (CEILING * f32::from(i16::MAX)).max(peak(&pcm));
    let mut limiter = Limiter::new(rate);
    let late = limiter.look_ahead() - 1;
    let frames = pcm.len() / channels;
    for ahead in 0..frames + late {
        let needs = match pcm.get(ahead * channels..(ahead + 1) * channels) {
            Some(frame) => (ceiling / (peak(frame) * gain)).min(1.0),
            None => 1.0,
        };
        let held = limiter.next(needs);
        // Written behind what is still to be read.
        if let Some(at) = ahead.checked_sub(late) {
            for sample in &mut pcm[at * channels..(at + 1) * channels] {
                *sample = (f32::from(*sample) * gain * held).round() as i16;
            }
        }
    }
    pcm
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: u32 = 48_000;

    /// A stereo sine at `hz`, `left` and `right` its levels of full scale.
    fn stereo(hz: f32, left: f32, right: f32, seconds: f32) -> Vec<i16> {
        (0..(seconds * RATE as f32) as usize)
            .flat_map(|i| {
                let v = (std::f32::consts::TAU * hz * i as f32 / RATE as f32).sin();
                [left, right].map(|level| (level * v * f32::from(i16::MAX)).round() as i16)
            })
            .collect()
    }

    fn loudest(pcm: &[i16]) -> f32 {
        pcm.iter().map(|&s| f32::from(s).abs()).fold(0.0, f32::max) / f32::from(i16::MAX)
    }

    #[test]
    fn a_quiet_clip_goes_up_by_what_was_asked() {
        // 6.02 dB is twice as loud, 20 dB ten times; no sample moves in time.
        assert_eq!(volume(vec![100, -200, 300, 0], RATE, 2, 20.0), [1000, -2000, 3000, 0]);
        let twice = volume(stereo(440.0, 0.1, 0.05, 0.5), RATE, 2, 6.0206);
        for (before, after) in stereo(440.0, 0.1, 0.05, 0.5).iter().zip(&twice) {
            assert!((after - before * 2).abs() <= 1, "{before} became {after}");
        }
    }

    #[test]
    fn down_is_only_scaled() {
        let out = volume(vec![30_000, -32_768, 1000, -10], RATE, 2, -20.0);
        assert_eq!(out, [3000, -3277, 100, -1]);
    }

    #[test]
    fn nothing_asked_changes_nothing() {
        let clip = stereo(440.0, 1.0, 0.3, 0.1);
        assert_eq!(volume(clip.clone(), RATE, 2, 0.0), clip);
        assert_eq!(volume(clip.clone(), RATE, 2, f32::NAN), clip);
        assert_eq!(volume(Vec::new(), RATE, 2, 12.0), Vec::<i16>::new());
    }

    #[test]
    fn a_loud_part_is_held_back_and_not_cut_flat() {
        let out = volume(stereo(200.0, 0.6, 0.6, 1.0), RATE, 2, 12.0);
        assert!((loudest(&out) - CEILING).abs() < 0.005, "was {}", loudest(&out));
        // Flat tops would leave many samples at the very peak.
        let peak = (loudest(&out) * f32::from(i16::MAX)) as i16;
        let at_peak = out[RATE as usize..].iter().filter(|s| s.abs() >= peak - 2).count();
        assert!(at_peak < out.len() / 50, "{at_peak} samples at the peak");
    }

    #[test]
    fn a_quiet_part_beside_a_loud_one_still_goes_up_in_full() {
        let mut clip = stereo(200.0, 0.9, 0.9, 0.5);
        clip.extend(stereo(200.0, 0.02, 0.02, 2.0));
        let out = volume(clip, RATE, 2, 20.0);
        let last = &out[out.len() - RATE as usize..];
        assert!((loudest(last) - 0.2).abs() < 0.002, "was {}", loudest(last));
    }

    #[test]
    fn louder_never_makes_any_of_it_quieter() {
        // Its peaks are over the limiter's usual ceiling already, and held to
        // that, one step up on the slider would turn the clip down.
        let clip = stereo(200.0, 1.0, 0.5, 0.5);
        for db in [1.0, 6.0, 20.0] {
            let out = volume(clip.clone(), RATE, 2, db);
            assert_ne!(out, clip, "nothing changed at {db} dB");
            for (before, after) in clip.iter().zip(&out) {
                assert!(
                    i32::from(*after).abs() + 1 >= i32::from(*before).abs(),
                    "{before} became {after} at {db} dB"
                );
            }
        }
    }

    #[test]
    fn both_sides_are_held_back_together() {
        // Held back apart, a loud voice on the left would shift the balance.
        let out = volume(stereo(200.0, 0.4, 0.1, 0.5), RATE, 2, 12.0);
        let (left, right): (Vec<i16>, Vec<i16>) =
            out.chunks_exact(2).map(|f| (f[0], f[1])).unzip();
        assert!((loudest(&left) - CEILING).abs() < 0.005, "left {}", loudest(&left));
        assert!((loudest(&right) - CEILING / 4.0).abs() < 0.005, "right {}", loudest(&right));
    }

    #[test]
    fn a_loud_last_moment_is_held_back_too() {
        let mut clip = vec![0i16; 9600];
        clip.extend([20_000i16; 20]);
        let out = volume(clip.clone(), RATE, 2, 20.0);
        assert_eq!(out.len(), clip.len());
        assert!(loudest(&out) <= CEILING + 0.001);
        assert!(out[out.len() - 1] > 20_000);
    }
}

"""Measure flash/beep offsets in short recordings of a display and speaker."""

import argparse
from array import array
import math
from pathlib import Path
import re
import statistics
import subprocess
import sys


SAMPLE_RATE = 48_000
WINDOW_SAMPLES = 480
PAIR_WINDOW_SECONDS = 0.5


def decode(ffmpeg, path, options):
    result = subprocess.run(
        [ffmpeg, "-hide_banner", "-nostdin", "-copyts", "-start_at_zero",
         "-i", str(path), *options, "-"],
        capture_output=True, check=False,
    )
    log = result.stderr.decode(errors="replace")
    if result.returncode:
        raise ValueError(f"FFmpeg failed for {path.name}: {log.strip().splitlines()[-1] if log.strip() else result.returncode}")
    return result.stdout, log


def flash_onsets(ffmpeg, path, roi, brightness):
    x, y, width, height = roi
    levels, log = decode(ffmpeg, path, [
        "-map", "0:v:0", "-an",
        "-vf", f"crop={width}:{height}:{x}:{y},scale=1:1:flags=area,format=gray,showinfo=checksum=0",
        "-fps_mode", "passthrough", "-pix_fmt", "gray", "-f", "rawvideo",
    ])
    timestamps = [float(pts) for pts in re.findall(
        r"\bn:\s*\d+\s+pts:\s*\d+\s+pts_time:(\S+)", log
    )]
    if len(timestamps) != len(levels) or len(levels) < 2:
        raise ValueError("Each decoded video frame needs a timestamp")
    intervals = [after - before for before, after in zip(timestamps, timestamps[1:])]
    if any(not math.isfinite(interval) or interval <= 0 for interval in intervals):
        raise ValueError("Video timestamps must strictly increase")
    flashes = [(timestamps[i], intervals[i - 1]) for i in range(1, len(levels))
               if levels[i - 1] < brightness <= levels[i]]
    return flashes


def beep_onsets(ffmpeg, path, min_rms):
    pcm, _ = decode(ffmpeg, path, [
        "-map", "0:a:0", "-vn", "-ac", "1",
        "-af", "aresample=48000:async=1:first_pts=0", "-f", "s16le",
    ])
    samples = array("h")
    samples.frombytes(pcm)
    if sys.byteorder != "little":
        samples.byteswap()
    # A 10 ms window contains ten cycles of the reference tone.
    angles = [math.tau * 1000 * i / SAMPLE_RATE for i in range(WINDOW_SAMPLES)]
    sine = [math.sin(angle) for angle in angles]
    cosine = [math.cos(angle) for angle in angles]
    threshold = min_rms ** 2 * WINDOW_SAMPLES
    onsets = []
    previous_tone = False
    for i in range(0, len(samples) - WINDOW_SAMPLES + 1, WINDOW_SAMPLES):
        window = samples[i:i + WINDOW_SAMPLES]
        energy = sum(sample * sample for sample in window)
        tone = False
        if energy >= threshold:
            in_phase = sum(sample * coefficient for sample, coefficient in zip(window, cosine))
            quadrature = sum(sample * coefficient for sample, coefficient in zip(window, sine))
            tone = 4 * (in_phase ** 2 + quadrature ** 2) >= WINDOW_SAMPLES * energy
        if tone and not previous_tone:
            onsets.append(i / SAMPLE_RATE)
        previous_tone = tone
    return onsets


def measure(ffmpeg, path, roi, brightness, min_rms):
    flashes = flash_onsets(ffmpeg, path, roi, brightness)
    beeps = beep_onsets(ffmpeg, path, min_rms)
    if len(flashes) < 3:
        raise ValueError("Need at least three complete flashes inside the selected rectangle")
    paired = []
    for flash, frame_interval in flashes:
        nearby = [beep for beep in beeps if abs(beep - flash) <= PAIR_WINDOW_SECONDS]
        if len(nearby) != 1 or (paired and nearby[0] <= paired[-1][1]):
            raise ValueError(f"Flash at {flash:.3f}s has no unique matching beep")
        paired.append((flash, nearby[0], frame_interval))
    offsets = [(beep - flash) * 1000 for flash, beep, _ in paired]
    resolution_ms = max(interval for _, _, interval in paired) * 1000 + 10
    return offsets, resolution_ms


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("start", type=Path, help="short recording at the start of the session")
    parser.add_argument("end", nargs="?", type=Path, help="short recording at the end of the same session")
    parser.add_argument("--roi", type=int, nargs=4, required=True, metavar=("X", "Y", "WIDTH", "HEIGHT"),
                        help="rectangle inside the white flash on the recorded display, in pixels")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--brightness", type=int, default=145)
    parser.add_argument("--min-tone-rms", type=int, default=200, help="minimum level in signed 16-bit PCM units")
    args = parser.parse_args()
    if min(args.roi[:2]) < 0 or min(args.roi[2:]) < 2 or not 1 <= args.brightness <= 255 or args.min_tone_rms <= 0:
        parser.error("invalid rectangle or detection threshold")
    results = []
    try:
        for path in [args.start, args.end]:
            if path is None:
                continue
            if not path.is_file():
                raise ValueError(f"Recording does not exist: {path}")
            offsets, resolution_ms = measure(args.ffmpeg, path.resolve(), args.roi,
                                             args.brightness, args.min_tone_rms)
            results.append((statistics.median(offsets), resolution_ms))
            values = ", ".join(f"{offset:+.1f}" for offset in offsets)
            print(f"{path.name}: pairs={len(offsets)} offsets_ms=[{values}] "
                  f"median_ms={results[-1][0]:+.1f} sampling_resolution_ms={resolution_ms:.1f}")
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")
    if len(results) == 2:
        (start, start_resolution), (end, end_resolution) = results
        print(f"change_ms={end-start:+.1f} sampling_resolution_sum_ms={start_resolution + end_resolution:.1f}")


if __name__ == "__main__":
    main()

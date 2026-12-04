"""Summarize capture input timestamps relative to the callback clock."""
import argparse
from pathlib import Path
import re
import statistics


def summarize(log):
    residuals = {}
    for stream in ("audio", "video"):
        samples = [(float(elapsed), float(pts)) for elapsed, pts in re.findall(
            rf"capture-{stream}-timing .*?elapsed_s=([\d.]+) pts_s=(-?[\d.]+)", log)]
        if len(samples) < 3:
            raise ValueError(f"{stream}: need at least three timing windows")
        if any(pts < 0 for _, pts in samples):
            raise ValueError(f"{stream}: media timestamps unavailable")
        if any(t1 <= t0 or p1 < p0 for (t0, p0), (t1, p1) in zip(samples, samples[1:])):
            raise ValueError(f"{stream}: clock discontinuity")
        residuals[stream] = [(t, (pts-t)*1000) for t, pts in samples]

    # Each stream starts at its first callback. Compare changes, using the
    # closest 10-second observations to avoid pairing different windows.
    paired = []
    for t, audio in residuals["audio"]:
        video_t, video = min(residuals["video"], key=lambda point: abs(point[0]-t))
        if abs(t-video_t) < 2:
            paired.append((t, audio-video))
    if len(paired) < 3:
        raise ValueError("Need at least three matching audio/video windows")
    # Use median pairwise slope to limit the influence of single late callbacks.
    slopes = [(right-left)/(end-start) for i, (start, left) in enumerate(paired)
              for end, right in paired[i+1:]]
    span = paired[-1][0]-paired[0][0]
    print(f"windows={len(paired)} span_s={span:.1f} "
          f"change_ms={paired[-1][1]-paired[0][1]:+.1f} "
          f"trend_ms_per_min={statistics.median(slopes)*60:+.2f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    args = parser.parse_args()
    try:
        summarize(args.log.read_text())
    except (ValueError, OSError) as exc:
        parser.exit(1, f"{exc}\n")

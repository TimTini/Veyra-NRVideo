"""Exercise the built app's export entry point using private, synthetic media."""
import argparse
import concurrent.futures
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import time
import signal


def run(*args, ok=True):
    result = subprocess.run(args, capture_output=True, timeout=60)
    if (result.returncode == 0) != ok:
        raise RuntimeError(f"{args}: {result.returncode}\n{result.stderr.decode(errors='replace')}")
    return result.stdout


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("app", type=Path)
    p.add_argument("--ffprobe", required=True)
    p.add_argument("--work", type=Path, required=True)
    a = p.parse_args()
    binary = a.app / "Contents/MacOS/Veyra"
    encoder = a.app / "Contents/Helpers/ffmpeg"

    def ff(*args):
        return run(encoder, "-v", "error", "-nostdin", *args)

    def convert(src, dst, *args, ok=True):
        return run(binary, "--convert", src, dst, *args, ok=ok)

    def probe(path):
        return json.loads(run(a.ffprobe, "-v", "error", "-show_streams", "-show_format", "-of", "json", path))

    def pcm(path, index):
        return ff("-i", path, "-map", f"0:a:{index}", "-c:a", "pcm_s24le", "-f", "s24le", "-")

    def pixels(path):
        return ff("-i", path, "-frames:v", "1", "-pix_fmt", "rgba", "-f", "rawvideo", "-")

    a.work.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=a.work, prefix="Veyra mẫu ") as tmp:
        d = Path(tmp)
        png, jpeg = d/"gốc.png", d/"ảnh.jpg"
        ff("-f", "lavfi", "-i", "color=black@0:s=37x31,format=rgba", "-frames:v", "1", png)
        convert(png, d/"copy.png")
        assert pixels(png) == pixels(d/"copy.png") and pixels(png)[3] == 0
        convert(png, jpeg)
        assert probe(jpeg)["streams"][0]["width"] == 37 and min(pixels(jpeg)[:3]) >= 250

        fixture = d/"source.mkv"
        subtitle = d/"track.srt"
        subtitle.write_text("1\n00:00:00,100 --> 00:00:01,200\nVeyra sample\n", encoding="utf8")
        ff("-f", "lavfi", "-i", "testsrc2=s=320x180:r=60000/1001",
           "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
           "-f", "lavfi", "-i", "sine=frequency=880:sample_rate=48000",
           "-i", subtitle, "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s",
           "-metadata:s:a:1", "language=vie", "-t", "3", "-c:v", "mpeg4", "-c:a", "flac",
           "-disposition:a:0", "0", "-disposition:a:1", "default", "-c:s", "srt", fixture)
        convert(fixture, d/"remux.mkv")
        assert [s["codec_name"] for s in probe(fixture)["streams"]] == [
            s["codec_name"] for s in probe(d/"remux.mkv")["streams"]]
        assert pcm(fixture, 1) == pcm(d/"remux.mkv", 1)
        long_gop = d/"long-gop.mkv"
        boundary_subs = d/"boundary.srt"
        boundary_subs.write_text("1\n00:00:01,000 --> 00:00:03,000\nCrossIn\n\n2\n00:00:03,500 --> 00:00:04,800\nCrossOut\n", encoding="utf8")
        ff("-f", "lavfi", "-i", "testsrc2=s=160x90:r=30", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=5.1",
           "-i", boundary_subs, "-t", "5", "-c:v", "mpeg4", "-g", "150", "-sc_threshold", "0", "-c:a", "flac", "-c:s", "srt", long_gop)
        convert(long_gop, d/"trim.mkv", "-1", "2", "4")
        trimmed = probe(d/"trim.mkv")
        assert abs(float(trimmed["format"]["duration"])-2) < .05
        assert [s["codec_name"] for s in trimmed["streams"]] == ["h264", "flac", "subrip"]
        assert trimmed["streams"][1]["channel_layout"] == "5.1"
        assert len(pcm(d/"trim.mkv", 0)) == 2*48000*6*3
        cues = ff("-i", d/"trim.mkv", "-map", "0:s", "-f", "srt", "-").decode()
        assert "00:00:00,000 --> 00:00:01,000\nCrossIn" in cues
        assert "00:00:01,500 --> 00:00:02,000\nCrossOut" in cues
        convert(long_gop, d/"trim.mp4", "-1", "2", "4")
        mp4 = probe(d/"trim.mp4")
        assert [s["codec_name"] for s in mp4["streams"]] == ["h264", "aac", "mov_text"]
        assert mp4["streams"][1]["channels"] == 6
        assert abs(float(mp4["format"]["duration"])-2) < .05
        mp4_cues = ff("-i", d/"trim.mp4", "-map", "0:s", "-f", "srt", "-").decode()
        assert mp4_cues == cues
        font = Path("/System/Library/Fonts/Geneva.ttf")
        if font.is_file():
            styled = d/"styled.mkv"
            ff("-i", long_gop, "-map", "0", "-c", "copy", "-c:s", "ass",
               "-attach", font, "-metadata:s:t:0", "mimetype=application/x-truetype-font", styled)
            convert(styled, d/"styled-trim.mkv", "-1", "2", "4")
            styled_trim = probe(d/"styled-trim.mkv")
            assert [s["codec_name"] for s in styled_trim["streams"]] == ["h264", "flac", "ass", "ttf"]
            assert styled_trim["streams"][3]["tags"]["filename"] == font.name
            assert ff("-i", d/"styled-trim.mkv", "-map", "0:s", "-f", "srt", "-").decode() == cues
        convert(fixture, d/"encode.mp4")
        streams = probe(d/"encode.mp4")["streams"]
        assert [s["codec_name"] for s in streams] == ["h264", "aac", "aac", "mov_text"]
        assert streams[2]["tags"]["language"] == "vie"
        ff("-xerror", "-i", d/"encode.mp4", "-map", "0:v", "-map", "0:a", "-f", "null", "-")
        odd = d/"odd.mkv"
        ff("-f", "lavfi", "-i", "color=white:s=321x181,format=yuv444p",
           "-t", "1", "-c:v", "ffv1", odd)
        convert(odd, d/"odd-remux.mkv")
        remuxed = probe(d/"odd-remux.mkv")["streams"][0]
        assert (remuxed["width"], remuxed["height"]) == (321, 181)
        for ext in ("mp4", "mkv"):
            padded = d/f"padded.{ext}"
            trim = ("-1", "0", "0.5") if ext == "mkv" else ()
            convert(odd, padded, *trim)
            video = probe(padded)["streams"][0]
            assert (video["width"], video["height"]) == (322, 182), (ext, video["width"], video["height"])
            rgba = pixels(padded)
            assert rgba[(90*322+320)*4] > 180
            assert rgba[(180*322+160)*4] > 180
        convert(fixture, d/"default.wav")
        assert pcm(d/"default.wav", 0) == pcm(fixture, 1)
        convert(fixture, d/"override.wav", "1")
        assert pcm(d/"override.wav", 0) == pcm(fixture, 0)
        convert(fixture, d/"selected.wav", "2")
        assert pcm(fixture, 1) == pcm(d/"selected.wav", 0) != pcm(fixture, 0)
        convert(d/"selected.wav", d/"audio.flac")
        assert pcm(d/"audio.flac", 0) == pcm(d/"selected.wav", 0)
        convert(d/"selected.wav", d/"clip.m4a", "-1", "0.5", "1.5")
        assert abs(float(probe(d/"clip.m4a")["format"]["duration"]) - 1) < 0.05
        convert(fixture, d/"invalid.wav", "0", ok=False)
        convert(fixture, d/"invalid.wav", "-1", "2", "1", ok=False)
        assert not (d/"invalid.wav").exists()
        old = hashlib.sha256(jpeg.read_bytes()).digest()
        convert(png, jpeg, ok=False)
        assert hashlib.sha256(jpeg.read_bytes()).digest() == old
        dst = d/"race.png"
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            codes = list(pool.map(lambda _: subprocess.run([binary,"--convert",png,dst],
                              capture_output=True, timeout=30).returncode, range(2)))
        assert sorted(codes) == [0,1] and pixels(dst) == pixels(png)
        run(binary,"--batch","png",d,png,png)
        assert pixels(d/"gốc_veyra.png")==pixels(d/"gốc_veyra (1).png")==pixels(png)
        bad=d/"bad.png"
        bad.write_bytes(b"invalid image")
        run(binary,"--batch","png",d,bad,png,ok=False)
        assert not (d/"bad_veyra.png").exists() and (d/"gốc_veyra (2).png").exists()
        long_file=d/"cancel-source.mkv"
        ff("-stream_loop","99","-i",fixture,"-map","0:v","-map","0:a","-c","copy",long_file)
        process=subprocess.Popen([binary,"--convert",long_file,d/"cancel.mp4"],stderr=subprocess.PIPE)
        try:
            for _ in range(200):
                if list(d.glob(".veyra-*")): break
                time.sleep(0.01)
            else: raise AssertionError("encoder did not start")
            process.send_signal(signal.SIGINT)
            _, stderr=process.communicate(timeout=10)
            assert process.returncode!=0 and b"Cancelled" in stderr
        finally:
            if process.poll() is None:
                process.kill();process.wait()
        assert not (d/"cancel.mp4").exists()
        assert not list(d.glob(".veyra-*"))
    print("Seven formats decoded; PNG alpha, JPEG matte, odd video dimensions, audio selection, lossless PCM, subtitles, trim, Unicode, collisions, batch recovery, cancel and cleanup verified.")


if __name__ == "__main__":
    main()

"""Record the gameplay demo video.

Runs the hub_demo autotest scenario under Godot's Movie Maker: every frame is rendered and saved (AVI: one JPEG a frame,
and the sound) at a fixed 60 fps, so the video is smooth however busy the machine is. The window is started through
tools/run_test.ps1, i.e. on virtual desktop 2 and without ever taking the keyboard focus.
The parts (PARTS below) are then cut at the scenario's "MARK <name> frame=<n>" log lines, joined with short fades and
encoded to demo/04-旧版演示/早期试玩/greypine_3d_demo.mp4. Movie Maker takes the size of the picture from the project settings, not from
--resolution, hence the -Set below. Godot's AVI files end at 4 GB (about 80 s of this game).

    python -I tools/record_demo.py            record + encode (the raw recording is deleted afterwards)
    python -I tools/record_demo.py --keep     keep the raw recording in %TEMP%/greypine_demo
    python -I tools/record_demo.py --encode   encode again from the kept recording
    python -I tools/record_demo.py --long     the five minute play video (scenario play_demo), recorded in five parts
                                              of less than 80 s each, demo/04-旧版演示/早期试玩/greypine_play_5min.mp4 (--keep / --encode too)
Environment: GREYPINE_DEMO_SEED picks another raid map (default 4242).
"""
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TMP = os.path.join(tempfile.gettempdir(), "greypine_demo")
RAW = os.path.join(TMP, "f.avi")
LOG = os.path.join(tempfile.gettempdir(), "greypine_hub_demo.log")
OUT = os.path.join(ROOT, "demo", "04-旧版演示", "早期试玩", "greypine_3d_demo.mp4")
FPS = 60
MIX_RATE = 48000          # editor/movie_writer/mix_rate (default)
SIZE = (1920, 1080)
# (first mark, last mark, last mark's frame included?, fade in, fade out)
PARTS = [("title_start", "title_end", False, 0.6, 0.35),
         ("camp_start", "camp_end", True, 0.35, 0.35),
         ("raid_start", "raid_end", True, 0.35, 0.35),
         ("street_start", "street_end", True, 0.35, 0.35),
         ("town_start", "town_end", True, 0.35, 0.35),
         ("night_start", "end", True, 0.35, 0.8)]


LONG = "--long" in sys.argv
if LONG:
    OUT = os.path.join(ROOT, "demo", "04-旧版演示", "早期试玩", "greypine_play_5min.mp4")
# part of play_demo, (first mark, last mark, last included?, fade in, fade out)
LONG_PARTS = [("camp", [("title_start", "title_end", False, 0.6, 0.35), ("camp_start", "camp2_end", True, 0.35, 0.35)]),
              ("morning", [("morning_start", "morning_end", True, 0.35, 0.35)]),
              ("dusk", [("raid_start", "raid2_end", True, 0.35, 0.35)]),
              ("town", [("street_start", "street_end", True, 0.35, 0.35), ("town_start", "town2_end", True, 0.35, 0.35)]),
              ("night", [("night_start", "night2_end", True, 0.35, 1.2)])]


def ffmpeg_exe() -> str:
    for c in (shutil.which("ffmpeg"), r"D:\Program Files\ffmpeg\bin\ffmpeg.exe"):
        if c and os.path.exists(c):
            return c
    sys.exit("ffmpeg not found")


def record(scenario="hub_demo", raw=RAW, user="--start=title", fresh=True) -> None:
    if fresh:
        shutil.rmtree(TMP, ignore_errors=True)
        os.makedirs(TMP)
    movie = raw.replace("\\", "/")
    size = "display/window/size/window_%s_override=%d"
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", os.path.join(ROOT, "tools", "run_test.ps1"),
           "-Scenario", scenario, "-Timeout", "1500", "-UserArgs", user,
           "-Set", ";".join([size % ("width", SIZE[0]), size % ("height", SIZE[1]), "editor/movie_writer/mjpeg_quality=0.96"]),
           "-Extra", f"--resolution {SIZE[0]}x{SIZE[1]} --write-movie {movie} --fixed-fps {FPS}"]
    res = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    print(res.stdout.strip())
    if "exit: 0" not in res.stdout:
        sys.exit("recording failed")


def marks(log=LOG) -> dict:
    out = {}
    with open(log, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.search(r"MARK (\w+) frame=(\d+)", line)
            if m:
                out[m.group(1)] = int(m.group(2))
    return out


def frame_count(raw=RAW) -> int:
    out = subprocess.run([ffmpeg_exe(), "-hide_banner", "-i", raw, "-map", "0:v", "-c", "copy", "-f", "null", "-"],
                         capture_output=True, text=True, errors="replace").stderr
    return int(re.findall(r"frame=\s*(\d+)", out)[-1])


def frame_offset(mk: dict, raw=RAW) -> int:
    """Movie frame index minus Engine.get_frames_drawn(). Normally 0; checked on the scene change after the
    title: the frame right after title_end has no scene in it (a flat clear colour)."""
    t = mk.get("title_end")
    if t is None:
        return 0
    w, h, n = 64, 36, 9
    raw = subprocess.run([ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-ss", "%.6f" % ((t + 1 - 4 - 0.5) / FPS), "-i", raw,
                          "-vf", f"scale={w}:{h}:flags=area,format=gray", "-frames:v", str(n), "-f", "rawvideo", "-"],
                         capture_output=True).stdout
    sds = [statistics.pstdev(raw[k * w * h:(k + 1) * w * h]) for k in range(len(raw) // (w * h))]
    best = min(range(len(sds)), key=sds.__getitem__)
    return best - 4 if sds[best] < 2.0 else 0


def record_long() -> None:
    shutil.rmtree(TMP, ignore_errors=True)
    os.makedirs(TMP)
    log = os.path.join(tempfile.gettempdir(), "greypine_play_demo.log")
    for i, (name, _) in enumerate(LONG_PARTS):
        raw = os.path.join(TMP, name + ".avi")
        record("play_demo", raw, ("--start=title " if i == 0 else "") + "--part=" + name, fresh=False)
        shutil.copy(log, os.path.join(TMP, name + ".log"))


def cuts():
    """[(raw file, first frame, end frame, fade in, fade out)]"""
    if not LONG:
        mk = marks()
        off = frame_offset(mk)
        todo = [(RAW, mk, off, frame_count(), PARTS)]
    else:
        todo = []
        for name, parts in LONG_PARTS:
            raw = os.path.join(TMP, name + ".avi")
            if not os.path.exists(raw):
                sys.exit("no recording: " + raw)
            mk = marks(os.path.join(TMP, name + ".log"))
            todo.append((raw, mk, frame_offset(mk, raw), frame_count(raw), parts))
    segs = []
    for raw, mk, off, total, parts in todo:
        print(os.path.basename(raw), "marks:", mk, "offset:", off, "frames:", total)
        for a, b, incl, fi, fo in parts:
            if a not in mk or b not in mk:
                continue
            s = mk[a] + off
            e = min(mk[b] + off + (1 if incl else 0), total)
            if e - s > FPS // 2:
                segs.append((raw, s, e, fi, fo))
    return segs


def encode() -> None:
    if not LONG and not os.path.exists(RAW):
        sys.exit("no recording: " + RAW)
    segs = cuts()
    if not segs:
        sys.exit("no MARK lines in " + LOG)
    args = [ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error"]
    for raw, s, e, _, _ in segs:
        args += ["-ss", "%.6f" % (max(s - 0.5, 0.0) / FPS), "-i", raw]
    for raw, s, e, _, _ in segs:
        args += ["-ss", "%.6f" % (s / FPS), "-t", "%.6f" % ((e - s) / FPS), "-i", raw]
    n = len(segs)
    chains, cat = [], ""
    for i, (_, s, e, fi, fo) in enumerate(segs):
        d = (e - s) / FPS
        chains.append(f"[{i}:v]trim=end_frame={e - s},setpts=PTS-STARTPTS,"
                      f"fade=t=in:st=0:d={fi},fade=t=out:st={d - fo:.3f}:d={fo},"
                      f"scale={SIZE[0]}:{SIZE[1]}:flags=lanczos,setsar=1,format=yuv420p[v{i}]")
        chains.append(f"[{n + i}:a]atrim=end_sample={(e - s) * MIX_RATE // FPS},asetpts=PTS-STARTPTS,"
                      f"afade=t=in:st=0:d={fi},afade=t=out:st={d - fo:.3f}:d={fo}[a{i}]")
        cat += f"[v{i}][a{i}]"
    chains.append(f"{cat}concat=n={n}:v=1:a=1[v][a]")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    args += ["-filter_complex", ";".join(chains), "-map", "[v]", "-map", "[a]",
             "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-pix_fmt", "yuv420p",
             "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", OUT]
    subprocess.run(args, check=True)
    secs = sum(e - s for _, s, e, _, _ in segs) / FPS
    print("wrote %s (%.1f s, %.1f MB)" % (OUT, secs, os.path.getsize(OUT) / 1e6))


if __name__ == "__main__":
    if "--encode" not in sys.argv:
        record_long() if LONG else record()
    encode()
    if "--keep" not in sys.argv and "--encode" not in sys.argv:
        shutil.rmtree(TMP, ignore_errors=True)

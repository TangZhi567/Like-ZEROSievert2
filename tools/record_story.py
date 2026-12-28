"""Record the whole main story as one video (scenario story_demo, one step of the story per run).

Every step is recorded with Godot's Movie Maker (record_demo.record: on virtual desktop 2, no focus, sound in the file),
cut at its MARK lines, encoded at once to a part of its own (the raw recording is 2-4 GB and deleted right after) and at
the end put into demo/04-旧版演示/2026-12-18-十章流程: a video per step, and all of them joined into one with a chapter mark per step.

    python -I tools/record_story.py                 all ten steps, then join
    python -I tools/record_story.py --steps=3,4     only these again (the other parts are kept), then join
    python -I tools/record_story.py --join          only join the parts there are
    --keep                                          keep the raw recordings in %TEMP%/greypine_story
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import record_demo as rd  # noqa: E402

TMP = os.path.join(tempfile.gettempdir(), "greypine_story")
DIR = os.path.join(rd.ROOT, "demo", "04-旧版演示", "2026-12-18-十章流程")
OUT = os.path.join(DIR, "灰松林_主线通关_总视频.mp4")
NAMES = ["监听", "旧铁路线", "灰獾", "白塔镇", "最后一页", "让灯亮起来", "门禁卡", "服务器里的真相", "白鸦", "最后的广播"]
# (first mark, last mark, fade in, fade out)
CUTS = [("title_start", "title_end", 0.6, 0.4), ("camp_start", "camp_end", 0.35, 0.35), ("raid_start", "raid_end", 0.35, 0.4),
        ("home_start", "home_end", 0.35, 0.4), ("ending_start", "ending_end", 0.6, 1.2)]
QUALITY = 0.9             # JPEG quality of the raw recording: keeps a step of up to ~5 minutes under 4 GB (the last one is longer)


def part(k: int) -> str:
    return os.path.join(TMP, "part_%02d.mp4" % k)


def record(k: int) -> str:
    raw = os.path.join(TMP, "step_%02d.avi" % k)
    if os.path.exists(raw):
        os.remove(raw)
    start = "--start=title " if k == 0 else ""
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", os.path.join(rd.ROOT, "tools", "run_test.ps1"),
           "-Scenario", "story_demo", "-Timeout", "3000", "-UserArgs", start + "--limit=600 --step=%d" % k,
           "-Set", ";".join(["display/window/size/window_width_override=%d" % rd.SIZE[0],
                             "display/window/size/window_height_override=%d" % rd.SIZE[1],
                             "editor/movie_writer/mjpeg_quality=%.2f" % (0.84 if k == 9 else QUALITY)]),
           "-Extra", "--resolution %dx%d --write-movie %s --fixed-fps %d" % (*rd.SIZE, raw.replace("\\", "/"), rd.FPS)]
    res = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    log = os.path.join(TMP, "step_%02d.log" % k)
    shutil.copy(os.path.join(tempfile.gettempdir(), "greypine_story_demo.log"), log)
    ok = "exit: 0" in res.stdout
    print("step %d: %s" % (k, "ok" if ok else "FAILED " + res.stdout.strip()[-300:]), flush=True)
    if not os.path.exists(raw):
        sys.exit("no recording for step %d" % k)
    return raw


def encode(k: int, raw: str) -> subprocess.Popen:
    log = os.path.join(TMP, "step_%02d.log" % k)
    mk = rd.marks(log)
    off = rd.frame_offset(mk, raw)
    total = rd.frame_count(raw)
    print("step %d marks: %s offset %d frames %d (%.1f GB)" % (k, mk, off, total, os.path.getsize(raw) / 1e9), flush=True)
    args = [rd.ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error"]
    segs = []
    for a, b, fi, fo in CUTS:
        if a in mk and b in mk:
            s, e = mk[a] + off, min(mk[b] + off + 1, total)
            if e - s > rd.FPS // 2:
                segs.append((s, e, fi, fo))
    for s, e, _, _ in segs:
        args += ["-ss", "%.6f" % (max(s - 0.5, 0) / rd.FPS), "-i", raw]
    for s, e, _, _ in segs:
        args += ["-ss", "%.6f" % (s / rd.FPS), "-t", "%.6f" % ((e - s) / rd.FPS), "-i", raw]
    n, chains, cat = len(segs), [], ""
    for i, (s, e, fi, fo) in enumerate(segs):
        d = (e - s) / rd.FPS
        chains.append(f"[{i}:v]trim=end_frame={e - s},setpts=PTS-STARTPTS,fade=t=in:st=0:d={fi},fade=t=out:st={d - fo:.3f}:d={fo},"
                      f"setsar=1,format=yuv420p[v{i}]")
        chains.append(f"[{n + i}:a]atrim=end_sample={(e - s) * rd.MIX_RATE // rd.FPS},asetpts=PTS-STARTPTS,"
                      f"afade=t=in:st=0:d={fi},afade=t=out:st={d - fo:.3f}:d={fo}[a{i}]")
        cat += f"[v{i}][a{i}]"
    chains.append(f"{cat}concat=n={n}:v=1:a=1[v][a]")
    args += ["-filter_complex", ";".join(chains), "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-preset", "medium",
             "-crf", "22", "-maxrate", "16M", "-bufsize", "32M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
             "-video_track_timescale", "15360", part(k)]
    print("step %d: %.1f s" % (k, sum(e - s for s, e, _, _ in segs) / rd.FPS), flush=True)
    return subprocess.Popen(args)


def secs(f: str) -> float:
    out = subprocess.run([os.path.join(os.path.dirname(rd.ffmpeg_exe()), "ffprobe.exe"), "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", f], capture_output=True, text=True).stdout
    return float(out.strip())


def join() -> None:
    parts = [k for k in range(len(NAMES)) if os.path.exists(part(k))]
    if not parts:
        sys.exit("no parts in " + TMP)
    lst, meta, t = "", ";FFMETADATA1\ntitle=灰松林 GREYPINE 主线通关\n", 0.0
    for k in parts:
        d = secs(part(k))
        lst += "file '%s'\n" % part(k).replace("\\", "/")
        meta += "[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\ntitle=%d %s\n" % (int(t * 1000), int((t + d) * 1000), k + 1, NAMES[k])
        print("%s  %d %s" % ("%02d:%02d" % divmod(int(t), 60), k + 1, NAMES[k]))
        t += d
        os.makedirs(DIR, exist_ok=True)
        # (a title of its own, and playable from the start without the whole file)
        subprocess.run([rd.ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error", "-i", part(k), "-c", "copy", "-metadata",
                        "title=灰松林 第%d章 %s" % (k + 1, NAMES[k]), "-movflags", "+faststart",
                        os.path.join(DIR, "第%02d章_%s.mp4" % (k + 1, NAMES[k]))], check=True)
    with open(os.path.join(TMP, "list.txt"), "w", encoding="utf-8") as f:
        f.write(lst)
    with open(os.path.join(TMP, "meta.txt"), "w", encoding="utf-8") as f:
        f.write(meta)
    subprocess.run([rd.ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error", "-f", "concat", "-safe", "0",
                    "-i", os.path.join(TMP, "list.txt"), "-i", os.path.join(TMP, "meta.txt"), "-map_metadata", "1", "-map", "0",
                    "-c", "copy", "-movflags", "+faststart", OUT], check=True)
    print("wrote %s (%d:%02d, %.2f GB, %d of %d steps)" % (OUT, *divmod(int(t), 60), os.path.getsize(OUT) / 1e9, len(parts), len(NAMES)))


if __name__ == "__main__":
    os.makedirs(TMP, exist_ok=True)
    steps = list(range(len(NAMES)))
    for a in sys.argv:
        m = re.match(r"--steps=([\d,]+)$", a)
        if m:
            steps = [int(x) for x in m.group(1).split(",")]
    if "--join" not in sys.argv:
        jobs = []
        for k in steps:
            raw = record(k)
            jobs.append((raw, encode(k, raw)))
            # no more than two encodes at once, and the raw files go as soon as they are done
            while sum(j.poll() is None for _, j in jobs) > 1:
                for r_, j in jobs:
                    if j.poll() is None:
                        j.wait()
                        break
            if "--keep" not in sys.argv:
                for r_, j in jobs:
                    if j.poll() == 0 and os.path.exists(r_):
                        os.remove(r_)
        for r_, j in jobs:
            if j.wait() != 0:
                sys.exit("encoding failed: " + r_)
            if "--keep" not in sys.argv and os.path.exists(r_):
                os.remove(r_)
    join()

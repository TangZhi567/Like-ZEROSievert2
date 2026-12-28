"""Encode the two 60fps Godot Movie Maker takes produced by mobility_demo.gd.
Record demo/05-原始素材/载具AVI/forest_encounter.avi with --encounter and demo/05-原始素材/载具AVI/reservoir_full.avi
without it, using --start=none --autotest=mobility_demo. Name logs after takes.
"""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
out = root / "demo" / "03-玩法演示"
out.mkdir(exist_ok=True)
raw = root / "demo" / "05-原始素材" / "载具AVI"
shots = root / "test_shots"
def marks(name):
    text = (shots / (name + ".log")).read_text(encoding="utf-8")
    return {k:int(n) for k,n in re.findall(r"MARK (\w+) frame=(\d+)", text)}

a, b = marks("forest_encounter"), marks("reservoir_full")
assert "kill" in a and "looted" in b and "extracted" in b
cuts = [(0, 1, a["fight_end"]-2), (1,b["boat"],b["boat_end"]-3), (1,b["cart"],b["extracted"]-2)]
filters = []
meta = ";FFMETADATA1\ntitle=第四林场 · 湖心补给与铁路撤离\n"
frame = 0
for i, (src, start, end) in enumerate(cuts):
    length = (end-start)/60
    fade = 0.5 if i==2 else 0.23
    filters.append(f"[{src}:v]trim=start_frame={start}:end_frame={end},setpts=PTS-STARTPTS,fade=in:d=0.22,fade=out:st={length-fade}:d={fade}[v{i}]")
    filters.append(f"[{src}:a]atrim=start_sample={start*800}:end_sample={end*800},asetpts=PTS-STARTPTS,afade=in:d=0.23,afade=out:st={length-fade}:d={fade}[a{i}]")
    title = ["自行车与猎犬遭遇","水库航行与湖心搜刮","装车与铁路撤离"][i]
    meta += f"[CHAPTER]\nTIMEBASE=1/60\nSTART={frame}\nEND={frame+end-start}\ntitle={title}\n"
    frame += end-start
chapters = shots / "reservoir_chapters.txt"
chapters.write_text(meta, encoding="utf8")
filters.append("[v0][a0][v1][a1][v2][a2]concat=n=3:v=1:a=1[v][mix]")
filters.append("[mix]volume=3dB,alimiter=limit=0.90:level=false:latency=true[a]")
subprocess.run(["ffmpeg","-v","error","-y","-i",raw/"forest_encounter.avi","-i",raw/"reservoir_full.avi",
    "-i",chapters,"-filter_complex",";".join(filters),"-map","[v]","-map","[a]","-map_metadata","2","-map_chapters","2",
    "-c:v","libx264","-preset","veryfast","-crf","17","-pix_fmt","yuv420p","-r","60","-c:a","aac","-b:a","192k",
    "-movflags","+faststart",out/"第四林场-水库与载具实机演示.mp4"], check=True)

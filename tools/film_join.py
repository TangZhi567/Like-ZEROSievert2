"""Join full, independently recorded sorties with seekable chapter marks."""
from pathlib import Path
import subprocess as sp, json, sys
root = Path(__file__).resolve().parents[1]/"demo"
start, end = map(int,sys.argv[1:3])
(root/"02-长版实录").mkdir(exist_ok=True)
output = root/"02-长版实录"/(sys.argv[3]+".mp4")
def probe(src):
    return json.loads(sp.check_output(["ffprobe","-v","error","-show_format","-show_streams","-of","json",str(src)]))
entries=[]
meta=[";FFMETADATA1"]
ms=0
for i in range(start,end+1):
    path=root/"录制素材"/("run%03d.mp4"%i)
    data=probe(path)
    assert {s["codec_type"] for s in data["streams"]}=={"video","audio"}
    log=(root.parent/"test_shots"/("run%03d.log"%i)).read_text(encoding="utf8")
    entries.append("file '"+path.name+"'")
    next_ms=ms+round(float(data["format"]["duration"])*1000)
    label={1:"新的开始",2:"重新整备与悬赏",3:"领取救济与休息",4:"木屋值班簿",8:"接上监听器",9:"守塔、撤离与交付"}.get(i,"行动 %02d" % (i-1))
    if "MARK dead" in log: label+=" · 阵亡"
    if "MARK extracted" in log: label+=" · 撤离"
    meta.extend(["[CHAPTER]","TIMEBASE=1/1000","START="+str(ms),"END="+str(next_ms),"title="+label])
    print(ms/1000,label,flush=True)
    ms=next_ms
lst=root/"录制素材"/output.with_suffix(".ffconcat").name
lst.write_text("\n".join(entries),encoding="utf8")
chapters=root/"录制素材"/output.with_suffix(".ffmeta").name
chapters.write_text("\n".join(meta),encoding="utf8")
sp.run(["ffmpeg","-v","error","-n","-f","concat","-safe","0","-i",str(lst),"-f","ffmetadata","-i",str(chapters),"-map","0:v","-map","0:a","-map_chapters","1","-c:v","copy","-c:a","aac","-b:a","192k","-movflags","+faststart",str(output)],check=True)
info=probe(output)
for stream in info["streams"][:2]:
    print(stream["codec_name"],stream["duration"],flush=True)
    assert abs(float(stream["duration"])-ms/1000)<0.25
sp.run(["ffmpeg","-v","error","-xerror","-i",str(output),"-map","0:v","-map","0:a","-f","null","-"],check=True)
print("Verified",output,flush=True)

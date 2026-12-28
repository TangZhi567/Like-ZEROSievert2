"""Build a chronological local playlist from completed recordings, no media copies."""
import json
from pathlib import Path
import re
import subprocess
from campaign_report import STEPS

ROOT = Path(__file__).resolve().parents[1]
DEMO = ROOT / "demo"
META = DEMO / "02-长版实录"


def build():
    listing = ["#EXTM3U"]
    highlights = ["#EXTM3U"]
    chapters = []
    index = ["# 第四林场 · 独立档实录", "",
             "从标题新建存档后按录制顺序排列，保留失败、整备和重试。自动操作会使用敌人位置和弹道。各段录制时的游戏版本有变化。",
             "003、010 有营地操作中断，012 录制中断，没有完整 MP4。未混入旧版十章演示。", "",
             "| 段号 | 时长 | 内容 |", "|---|---|---|"]
    total = 0
    count = 0
    for video in sorted((DEMO / "录制素材").glob("run[0-9][0-9][0-9].mp4")):
        log = (ROOT / "test_shots" / (video.stem + ".log")).read_text(encoding="utf8")
        data = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries",
            "format=duration:stream=codec_type", "-of", "json", str(video)]))
        if not {"audio", "video"}.issubset(s["codec_type"] for s in data["streams"]):
            raise ValueError(video)
        secs = float(data["format"]["duration"])
        total += secs
        marks = re.findall(r"MARK (.*?) frame=", log)
        tags = []
        if any(m.startswith("raid ") for m in marks):
            count += 1
            tags.append(f"出勤 {count}")
        else:
            tags.append("营地")
        for m in marks:
            if m.startswith(("岗哨补给入库", "嘉奖入库", "检查站侧翼", "伤重", "岗哨已确认", "轻装搜箱", "投石", "切断岗哨")):
                tags.append(m)
            elif m.startswith("dead kills="):
                tags.append("阵亡")
            elif m.startswith("extracted kills="):
                tags.append("撤离")
            elif m.startswith(("m_","s_","i_","t_","w_")) and m.endswith("_done"):
                tags.append("交付 " + m[:-5])
            elif m.startswith(("猎犬悬赏", "悬赏完成","绕到掩体","换用缴获","先把钥匙","铁路隧道","守林人接应点","带着钥匙","整备后领取救济")):
                tags.append(m)
            elif m == "ending_end":
                tags.append("结局")
        label = " · ".join(dict.fromkeys(tags)).replace("切断岗哨电台线路","尝试断线")
        rel = "../" + video.relative_to(DEMO).as_posix()
        listing += [f"#EXTINF:{round(secs)},{video.stem} {label}", rel]
        for number, (key, name) in enumerate(STEPS.items(), 1):
            if ("m_" + key + "_done" in marks or
                    (key == "final" and "ending_end" in marks)):
                title = f"{number} · {name}"
                chapters.append(f"[{title}]({rel})")
                highlights += [f"#EXTINF:{round(secs)},{title} · {video.stem}", rel]
                break
        index.append(f"| [{video.stem}]({rel}) | {int(secs)//60}:{int(secs)%60:02} | {label} |")
    META.mkdir(exist_ok=True)
    index.insert(2, f"已收录 {(len(listing)-1)//2} 段，共 {int(total)//60} 分 {int(total)%60} 秒。 [按顺序播放](从零开始.m3u8)\n")
    if chapters:
        index[5:5] = ["", f"[只播完成主线的各局](主线交付.m3u8)　已录到 {len(chapters)}/{len(STEPS)} 章。多局任务的前序准备保留在长版中。", "", "　".join(chapters)]
    for name, lines in [("从零开始.m3u8", listing), ("主线交付.m3u8", highlights), ("分局记录.md", index)]:
        (META / name).write_text("\n".join(lines) + "\n", encoding="utf8")


if __name__ == "__main__":
    build()

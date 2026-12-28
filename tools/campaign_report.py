"""Audit a chain of unedited gameplay snapshots and write a local timing report."""
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
STEPS = dict(zip("listen route badger town records power card server crow final".split(),
                 "监听 旧铁路线 灰獾 白塔镇 最后一页 让灯亮起来 门禁卡 服务器里的真相 白鸦 最后的广播".split()))


def audit(labels):
    history, ignored = [], []
    last = b""
    for label in labels:
        assert re.fullmatch(r"[a-zA-Z0-9_]+", label)
        folder = ROOT / "test_shots" / ("probe_" + label)
        if (folder / "initial.json").read_bytes() != last:
            raise ValueError(f"存档衔接失败或没有从新档开始 {label}")
        for row in json.loads((folder / "report.json").read_text(encoding="utf8")):
            if not row["valid"]:
                ignored.append(f"{label}/{row['take']}")
                continue
            if not row["metrics"] or not (row["died"] or row["extracted"]):
                raise ValueError(f"缺少结算记录 {row['take']}")
            history.append(row)
        last = (folder / "latest.json").read_bytes()
    state = json.loads(last)
    assert state["raids"] == len(history)
    assert state["stats"]["deaths"] == sum(r["died"] for r in history)
    assert state["stats"]["extracts"] == sum(r["extracted"] for r in history)
    lines = ["# 第四林场 · 从新档到结局的连续测试", "",
        "默认难度，无窗口自动操作。逐局从标题继续，使用独立存档。脚本能读敌人、弹道和容器信息，无法据此推算真人所需时长或胜率。测试期间游戏和操作脚本有更新。",
        "", "分章从上一章交付后开始，包含筹声望、失败和重试。时间仅统计局内，不含营地整备、对话、读档和结局字幕。", "",
        "完成指主线交付或结局生效。部分目标在阵亡后仍然有效，撤离结果单独列出。", "",
        "| 章节 | 完成局编号 | 出勤 | 阵亡 | 完成局结果 | 完成局用时 | 累计局内 |", "|---|---:|---:|---:|---|---:|---:|"]
    def duration(t):
        return f"{round(t)//60}:{round(t)%60:02}"
    start = 0
    for i,(key,title) in enumerate(STEPS.items(),1):
        qid = "m_" + key
        end = next((n for n in range(start,len(history)) if qid in history[n]["quests"]), None)
        batch = history[start:end+1 if end is not None else None]
        if not batch:
            break
        row = batch[-1]
        stamp = duration(row["metrics"]["seconds"]) if end is not None else "—"
        total = duration(sum(r["metrics"]["seconds"] for r in batch))
        outcome = ("撤离" if row["extracted"] else "阵亡") if end is not None else "—"
        lines.append(f"| {i} {title} | {row['take'] if end is not None else '进行中'} | {len(batch)} | {sum(r['died'] for r in batch)} | {outcome} | {stamp} | {total} |")
        if end is None:
            break
        start = end + 1
    ending = state["flags"].get("ending","")
    if ending:
        assert all("m_"+s in state["quests_done"] for s in STEPS)
        assert "ending_end" in history[-1]["marks"]
    result = {"truth":"广播真相","silence":"关闭白塔"}.get(ending,"尚未完成")
    if ending:
        result += "，已上车撤离" if history[-1]["extracted"] and "老葛的卡车" in history[-1]["marks"] else ("，已撤离" if history[-1]["extracted"] else "，作出选择后阵亡，仍播放了字幕")
    lines += ["",f"共 {len(history)} 次出勤，撤离 {int(state['stats']['extracts'])} 次，阵亡 {int(state['stats']['deaths'])} 次。局内合计 {duration(sum(r['metrics']['seconds'] for r in history))}。结局记录为{result}。",
        "", "另完成的支线包括 " + "、".join(q for q in state["quests_done"] if not q.startswith("m_")) + "。",
        "", "原始记录见 " + "、".join(f"[{s}](../test_shots/probe_{s}/report.json)" for s in labels) + "。"]
    if ignored:
        lines += ["", "以下测试未正常结束，剔除并从上一份已结算存档继续。", "、".join(ignored)]
    return "\n".join(lines)+"\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("labels",nargs="+")
    parser.add_argument("--output",default="主线连续实测.md")
    args = parser.parse_args()
    result = audit(args.labels)
    if not re.fullmatch(r"[\w-]+\.md",args.output):
        parser.error("Provide a Markdown filename")
    (ROOT/"docs"/args.output).write_text(result,encoding="utf8")
    print(result)

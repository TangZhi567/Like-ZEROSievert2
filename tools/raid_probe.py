"""Replay one deployment per seed on throwaway copies of the recording profile.

Measures the test driver's performance, not a human success rate. No movies.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "D:/soft/Godot/Godot_v4.6.2-stable_win64/Godot_v4.6.2-stable_win64_console.exe")
DATA = Path(os.environ["APPDATA"]) / "Godot/app_userdata/灰松林 GREYPINE"


def probe(snapshot, take, folder, controller="tactical"):
    with tempfile.NamedTemporaryFile(dir=DATA, prefix="film_probe_", suffix=".json", delete=False) as tmp:
        tmp.write(snapshot)
    save = Path(tmp.name)
    if not snapshot:
        save.unlink()  # title screen must genuinely offer New Game
    slot = save.stem.removeprefix("film_")
    log = folder / f"{take}.log"
    try:
        result = subprocess.run([GODOT, "--path", str(ROOT), "--headless", "--fixed-fps", "30",
                                 "--log-file", str(log), "--", "--autotest=fresh_run", "--start=title",
                                 "--film30", "--limit=780"], timeout=480,
                                env=dict(os.environ, FILM_SLOT=slot, TAKE=str(take), POST_CONTROL=controller, GREYPINE_NO3D="1"),
                                stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        text = log.read_text(encoding="utf8")
        marks = re.findall(r"MARK (.*) frame=", text)
        good = result.returncode == 0 and "COMPLETE" in text and "SCRIPT ERROR" not in text
        state = json.loads(save.read_text(encoding="utf8"))
        good = good and not re.search("Parse Error|ERROR: Failed to load script", text)
        metrics = re.search(r"RAID_METRICS (\{.*\})", text)
        return dict(take=take, controller=controller, valid=good, marks=marks,
                    supplied=state["flags"].get("post_supplied",0), withdrawals=text.count("withdraw hp="),
                    metrics=json.loads(metrics[1]) if metrics else {}, died="MARK dead" in text, extracted="MARK extracted" in text,
                    hits=re.findall(r"HIT by (\w+)", text), quests=state["quests_done"], rep=state["rep"],
                    active={q["id"]: q.get("part", 0) for q in state["quests"]}, level=state["level"],
                    ending=state["flags"].get("ending",""), money=state["money"],
                    partial={q["id"]:q.get("seen",[]) for q in state["quests"] if q.get("seen")},
                    field={k:v for k,v in state["flags"].items() if k.startswith("field_")}), save.read_bytes()
    finally:
        for p in (save, save.with_suffix(".json.new"), save.with_name(save.stem + "_backup.json")):
            p.unlink(missing_ok=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("label", type=str)
    ap.add_argument("--first", type=int, default=8317)
    ap.add_argument("--count", type=int, default=6)
    ap.add_argument("--source", default="campaign_live_01")
    ap.add_argument("--resume", help="Continue from the latest snapshot of a previous chain")
    ap.add_argument("--new", action="store_true", help="Start at the title without a save")
    ap.add_argument("--ending", choices=["truth","silence"], default="truth")
    ap.add_argument("--controller", choices=["baseline", "tactical", "evade", "kite"], default="kite")
    ap.add_argument("--chain", action="store_true", help="Continue from each resulting disposable save, including deaths")
    ap.add_argument("--until", help="Stop after handing in this quest")
    args = ap.parse_args()
    os.environ["PROBE_ENDING"] = args.ending
    if not all(re.fullmatch(r"[a-zA-Z0-9_]+", a) for a in [args.source, args.label]):
        ap.error("invalid profile or label")
    out = ROOT / "test_shots" / ("probe_" + args.label)
    out.mkdir(exist_ok=False)
    if args.resume and (args.new or not re.fullmatch(r"[a-zA-Z0-9_]+",args.resume)):
        ap.error("invalid resume label")
    source = ROOT / "test_shots" / ("probe_" + args.resume) / "latest.json" if args.resume else DATA / ("film_" + args.source + ".json")
    snapshot = b"" if args.new else source.read_bytes()
    (out / "initial.json").write_bytes(snapshot)
    rows = []
    for i in range(args.first, args.first + args.count):
        row, after = probe(snapshot, i, out, args.controller)
        rows.append(row)
        print(i, row["valid"], row["extracted"], row["marks"][-2:], row["active"], row["money"], flush=True)
        (out / "report.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf8")
        if not row["valid"]:
            raise SystemExit(f"Invalid probe {i}, inspect {out}")
        if args.chain:
            snapshot = after
            (out / "latest.json").write_bytes(after)
            if row["ending"] or (args.until and args.until in row["quests"]):
                break

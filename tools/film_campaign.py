"""One run per AVI. Resume exclusively via the title screen in a separate profile."""
from pathlib import Path
import os, subprocess, sys, json, re
root = Path(__file__).resolve().parents[1]
os.chdir(root)
slot = os.environ.get("FILM_SLOT","campaign_live_01")
save = Path(os.environ["APPDATA"])/"Godot"/"app_userdata"/"灰松林 GREYPINE"/("film_"+slot+".json")
godot = os.environ.get("GODOT", "D:/soft/Godot/Godot_v4.6.2-stable_win64/Godot_v4.6.2-stable_win64_console.exe")
def encode(stem):
    src = Path("demo/录制素材")/(stem+".avi")
    out = src.with_suffix(".mp4")
    subprocess.run(["ffmpeg","-v","error","-n","-threads","2","-i",str(src),"-c:v","libx264","-threads:v","4","-preset","veryfast","-crf","18","-pix_fmt","yuv420p","-c:a","aac","-b:a","192k","-movflags","+faststart",str(out)],check=True)
    subprocess.run(["ffmpeg","-v","error","-xerror","-i",str(out),"-map","0:v","-map","0:a","-f","null","-"],check=True)
def take(n):
    stem = "run%03d"%n
    src = root/"demo/录制素材"/(stem+".avi")
    log = root/"test_shots"/(stem+".log")
    if (root/"demo/05-原始素材/分局AVI"/src.name).exists() or src.exists() or src.with_suffix(".mp4").exists() or log.exists():
        raise FileExistsError(stem)
    if n>1 and not save.exists():
        raise FileNotFoundError(save)
    if not re.fullmatch(r"[a-zA-Z0-9_]+",slot):
        raise ValueError(slot)
    with log.with_suffix(".txt").open("w") as f:
        result=subprocess.run(["pwsh","-NoProfile","-File","tools/run_test.ps1","-Scenario","fresh_run",
            "-Desktop","1","-FilmRun",stem,"-Timeout","1000","-UserArgs",
            f"--start=title --film30 --limit=780 --film-slot={slot} --take={7301+n*97}"],
            creationflags=subprocess.CREATE_NO_WINDOW,stdout=f,stderr=f)
    report=log.read_text(encoding="utf8")
    print(stem, re.findall(r"MARK (.*) frame=",report),flush=True)
    if result.returncode or "SCRIPT ERROR" in report or "COMPLETE" not in report:
        raise RuntimeError("Check "+str(log))
    encode(stem)
    # Drop only this take’s intermediate file after both streams fully decode.
    src.unlink()
    window_log = log.with_suffix(".txt").read_text(encoding="utf8", errors="replace")
    if f"Movie {stem} moved to desktop 2," not in window_log or "FOCUS TAKEN" in window_log:
        raise RuntimeError("Recording saved, further takes stopped. Check " + str(log.with_suffix(".txt")))
    state = json.loads(save.read_text(encoding="utf8"))
    print(state["raids"],state["rep"],state["quests_done"],state["stats"],flush=True)
    return state["flags"].get("ending")
if __name__=="__main__":
    from film_index import build
    stalled = 0
    def progress():
        if not save.exists():
            return None
        data = json.loads(save.read_text(encoding="utf8"))
        return (data["quests_done"],data["rep"],[(q["id"], q.get("part"),q.get("progress"),q.get("n")) for q in data["quests"]])
    for n in range(int(sys.argv[1]),int(sys.argv[2])+1):
        before = progress()
        ended = take(n)
        build()
        if ended: break
        stalled = stalled+1 if before == progress() else 0
        if stalled >= 3:
            print("Three takes without quest or reputation progress. Review before continuing.",flush=True)
            break

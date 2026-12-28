"""Short chapter recap using only the captured game picture and sound."""
from pathlib import Path
import subprocess as sp
import os
import sys
root = Path(__file__).resolve().parents[1]
os.chdir(root/"demo"/"录制素材")
cuts=[
 (1,0,8.7,"第四林场    /    新档 · 默认难度"),
 (1,11.2,17.9,"主线 01    /    接取「监听」"),
 (1,33.6,42.4,""),
 (1,72.2,82.4,"首次出勤    /    击杀 6 个敌人后阵亡"),
 (3,4,13.8,"营地救济    /    领枪、休息，再出发"),
 (4,31.5,46.2,"木屋    /    翻查值班簿"),
 (8,48.4,60.1,"中继站    /    接上监听器"),
 (8,60.1,69.6,"失误    /    残血启动录音，没守住"),
 (9,36.5,49.4,"第 8 次出勤    /    满血重返铁塔"),
 (9,49.4,85.3,"守住铁塔    /    完整录音 30 秒"),
 (9,89,101,""),
 (9,117,132,"林场小路    /    成功撤离"),
 (9,137,149.3,"回营交付    /    研究所声望 +10"),
 (9,150,158.7,"悬赏结算    /    守林人声望 +3"),
 (10,25,33.5,"支线「营地补给」    /    守林人声望升至 11"),
 (10,35,41.8,"解锁主线 02    /    旧铁路线"),
 (11,3.6,7.8,"局外成长    /    4 级 · 生命上限 130"),
]
out_name = "01-监听-实机精简版.mp4"
if "--chapter2" in sys.argv:
    out_name = "02-旧铁路线-实机精简版.mp4"
    cuts = [
        (17,69.2,77.0,"主线 02    /    农场 · 寻找老秦留下的钥匙"),
        (19,79.0,95.1,"铁路隧道    /    交火中核对岔道"),
        (19,106.0,113.4,"撤离途中阵亡    /    调度图遗失，核对进度保留"),
        (20,75.8,82.6,"再次出勤    /    成功撤离，未带回调度图"),
        (21,39.7,43.3,"重返货运站    /    金色菱形标记主线目标"),
        (21,62.7,71.2,"搜查站房    /    取回铁路调度图"),
        (21,90.0,104.0,"猎人小径    /    坚守撤离点"),
        (21,113.6,119.0,"回营交付    /    旧铁路线"),
        (21,119.0,125.2,"守林人声望 28    /    下一章还差 2 点"),
    ]


if "--chapter3" in sys.argv:
    out_name = "03-灰獾-北线补给与岗哨尝试.mp4"
    cuts = [
        (22,35,41,"主线 03    /    接取「灰獾」 · 默认难度自动操作实录"),
        (22,43,49,"守林人嘉奖    /    轻型防弹衣入库"),
        (22,152,161,"第一次进攻    /    击杀 3 人后阵亡"),
        (23,7,13,"重新整备    /    领取应急装备"),
        (23,29,38,"北线补给    /    改走废墟和铁皮棚"),
        (23,44,57,""),
        (23,70,83,"信号烟撤离    /    本局搜箱 3 个，击杀 4 人"),
        (23,83,89,"成功带出    /    林场熟练度从 2 升到 5"),
        (24,5,11,"回营领奖    /    KR-7 和 60 发子弹"),
        (24,53,62,"锯木厂    /    击杀 2 人后阵亡"),
        (25,47,55,"再次尝试    /    投石引开岗哨"),
        (26,32,40,"改走断线路线    /    接近电台接线盒"),
        (26,45,65,"需要守住 12 秒    /    本次未能断线，第三章待续"),
    ]

if "--posts" in sys.argv:
    out_name = "04-灰獾-两处岗哨与撤离.mp4"
    cuts = [
        (27, 3, 11, "灰獾 · 外围岗哨    /    同一独立档 · 默认难度 · 自动操作"),
        (27, 53, 63, "锯木厂    /    断线中断，阵亡"),
        (28, 63, 77, "再试一次    /    负伤撤退，未能脱身"),
        (29, 26, 35, "锯木厂    /    检查地图，接近接线盒"),
        (29, 40, 59, "第一处    /    交火中守住接线盒"),
        (29, 67, 81, "旧铁路桥    /    击杀 2 人，成功撤离"),
        (30, 3, 10, "回营    /    向老周领取第一份岗哨补给"),
        (30, 59, 70, "加油站    /    再次阵亡，第一处进度保留"),
        (31, 5, 11, "重新准备    /    领取应急装备"),
        (31, 29, 38, "货运站    /    无甲潜入"),
        (31, 53, 75, "第二处    /    慢走接近，守满 12 秒"),
        (31, 82, 98, "信号烟撤离    /    零击杀，两处岗哨均已确认"),
        (32, 3, 10, "回营领取第二份补给    /    下一步，检查站"),
        (32, 73, 88, "首次进攻检查站    /    遭遇灰獾与护卫，阵亡"),
        (33, 34, 42, "重新整备    /    北线搜集物资"),
        (33, 50, 60, ""),
        (33, 71, 85, "搜箱 3 个，击杀 5 个    /    成功撤离，灰獾仍在检查站"),
    ]

if "--gate" in sys.argv:
    out_name = "05-灰獾-取钥匙到外闸交付.mp4"
    cuts = [
        (37, 82, 91, "第三章 · 灰獾    /    猎犬悬赏完成，筹备检查站行动"),
        (38, 48, 61, "KR-7 · 失效轻甲    /    侧翼进攻失败"),
        (39, 29, 37, "更新后的默认难度    /    守林人支援 · 自动操作"),
        (39, 37, 53, "检查站交火    /    队友击倒灰獾，个人击杀 0"),
        (39, 53, 63, "搜查灰獾    /    取得隧道闸门钥匙"),
        (39, 63, 76, "守林人接应点    /    先把钥匙带回营地"),
        (40, 50, 65, "前往外闸途中阵亡    /    随身装备丢失，钥匙留在仓库"),
        (41, 4, 15, "重新整备    /    向老周领取救济装备"),
        (41, 27, 40, "铁路隧道    /    接近外闸"),
        (41, 40, 59, "摇开外闸    /    守住 18 秒，两波增援"),
        (41, 59, 70, "外闸开启    /    从铁路隧道撤离"),
        (41, 74, 89, "向老葛交付    /    第三章完成，解锁白塔镇"),
    ]

if "--campaign" in sys.argv:
    import re
    out_name = "00-第四林场-从新档到结局.mp4"
    cuts = [
        (1,0,8.7,"第四林场    /    默认难度 · 自动操作 · 跨版本实录"),
        (1,72,82.4,"01　监听    /    首次出勤阵亡"),
        (9,65,85,"重返铁塔    /    守住录音"),
        (10,25,34,"营地补给    /    积累守林人声望"),
        (21,59,71,"02　旧铁路线    /    找回调度图"),
        (39,38,61,"03　灰獾    /    与守林人协作，取回钥匙"),
        (41,49,69,"另一次出勤    /    守住外闸，从隧道撤离"),
        (42,92,110,"04　白塔镇    /    查找疏散登记簿"),
        (46,32,43,"研究所委托    /    补齐监听探头"),
        (47,132,149,"05　最后一页    /    收集病历"),
        (49,150,165,"06　让灯亮起来    /    合闸、接通稳压柜"),
        (49,186,203,"变电站    /    守到电压稳定"),
        (53,81,103,"07　门禁卡    /    拿到研究所通行证"),
        (54,135,149,"08　服务器里的真相    /    拷贝时阵亡"),
        (58,6,15,"回营整备    /    领取 KR-7"),
        (58,119,142,"机房    /    完成拷贝"),
        (61,103,116,"09　白鸦    /    切断电台"),
        (61,165,181,"外围岗已清除    /    与白鸦交火时阵亡"),
        (63,111,137,"再次挑战    /    找到发射机主板"),
        (63,207,219,"排水渠    /    带着主板撤离"),
    ]
    for video in sorted(Path.cwd().glob("run[0-9][0-9][0-9].mp4")):
        n = int(video.stem[3:])
        if n < 64:
            continue
        log = (root/"test_shots"/(video.stem+".log")).read_text(encoding="utf8")
        if "MARK ending_end" not in log:
            continue
        choice = int(re.search(r"MARK ending choice \w+ frame=(\d+)",log)[1])/30
        end = int(re.search(r"MARK ending_end frame=(\d+)",log)[1])/30
        cuts.extend([(n,choice-100,choice-76,"10　最后的广播    /    发射塔防守"),
                     (n,choice-20,choice+3,"守完 90 秒    /    最后的选择"),
                     (n,choice+3,end,"")])
        break
    else:
        raise RuntimeError("No recorded ending")

def stamp(t):
    return "%d:%02d:%05.2f"%(int(t/3600),int(t/60)%60,t%60)
ass="""[Script Info]
ScriptType: v4.00+
PlayResX: 1280
PlayResY: 720
[V4+ Styles]
Format: Name,Fontname,Fontsize,PrimaryColour,SecondaryColour,OutlineColour,BackColour,Bold,Italic,Underline,StrikeOut,ScaleX,ScaleY,Spacing,Angle,BorderStyle,Outline,Shadow,Alignment,MarginL,MarginR,MarginV,Encoding
Style: Tag,Microsoft YaHei,23,&H00DDEFFF,&H000000FF,&H270F1415,&H60000000,0,0,0,0,100,100,0,0,3,8,0,2,10,10,39,1
[Events]
Format: Layer,Start,End,Style,Name,MarginL,MarginR,MarginV,Effect,Text
"""
out = root / "demo" / "01-主线精简"
out.mkdir(exist_ok=True)
args=["ffmpeg","-v","error","-y","-filter_complex_threads","2"]
chain=[]
t=0
for i,(n,start,end,label) in enumerate(cuts):
    dur=round(end-start,3)
    args+=["-ss",str(start),"-t",str(dur),"-threads","2","-i",f"run{n:03}.mp4"]
    chain += [f"[{i}:v]fps=30,setpts=PTS-STARTPTS[v{i}]",f"[{i}:a]aresample=48000,asetpts=PTS-STARTPTS,afade=t=in:d=0.035,afade=t=out:st={dur-0.06:.3f}:d=0.06[a{i}]"]
    if label:
        ass+=f"Dialogue: 0,{stamp(t+0.12)},{stamp(t+min(4.5,dur-0.12))},Tag,,0,0,0,,{label}"+chr(10)
    t+=dur
subtitle = "recap03.ass" if "--chapter3" in sys.argv else ("recap02.ass" if "--chapter2" in sys.argv else "recap.ass")
if "--posts" in sys.argv:
    subtitle = "recap04.ass"
if "--gate" in sys.argv:
    subtitle = "recap05.ass"
if "--campaign" in sys.argv:
    subtitle = "campaign.ass"
Path(subtitle).write_text(ass,encoding="utf-8-sig")
chain.append("".join(f"[v{i}][a{i}]" for i in range(len(cuts)))+f"concat=n={len(cuts)}:v=1:a=1[v][a]")
chain+=[f"[v]ass={subtitle}[outv]","[a]dynaudnorm=f=250:g=13:p=0.85:m=8:r=0.16:b=1,loudnorm=I=-16:TP=-1.5:LRA=9,aresample=48000[outa]"]
if any(flag in sys.argv for flag in ("--posts", "--gate", "--campaign")):
    chain[-1] = chain[-1].replace("48000[outa]", "48000,alimiter=limit=0.78:level=false:latency=true[outa]")
args+=["-filter_complex",";".join(chain),"-map","[outv]","-map","[outa]","-c:v","libx264","-preset","veryfast","-crf","17","-pix_fmt","yuv420p","-c:a","aac","-b:a","224k","-ac","2","-disposition:a:0","default","-metadata:s:a:0","title=游戏原声","-movflags","+faststart",str(out / out_name)]
args[-1:-1] = ["-threads:v","3"]
print(t,flush=True)
sp.run(args,check=True)

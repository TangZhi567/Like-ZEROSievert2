"""Do plants move smoothly? Follows single points of a film with optical flow and reports how much their speed changes
from one frame to the next: in soft movement next to nothing, when something twitches a lot.

  python -I tools/wind_check.py <film.avi> <log of the run> [name=x,y,w,h ...]     (more places, in parts of the picture)

The film: scenario `flora` with --do=wind, recorded with --write-movie and --fixed-fps 60; its log says from which frame on
and where in the picture bush and tree are ("wind: from frame ...").
"""
import re
import sys

import cv2
import numpy as np

FPS = 60.0
LK = dict(winSize=(31, 31), maxLevel=2, criteria=(3, 40, 0.003), minEigThreshold=1e-3)

LIFT = np.uint8(255.0 * (np.arange(256) / 255.0) ** 0.5)          # something to hold on to in the dark


def follow(film, first, boxes):
    """Positions of the points that could be followed all the way, per box: frames x points x 2."""
    v = cv2.VideoCapture(film)
    frames = []
    while True:
        ok, f = v.read()
        if not ok:
            break
        frames.append(cv2.LUT(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY), LIFT))
    frames = frames[first + 2:]
    out = {}
    for name, (x, y, w, h) in boxes.items():
        m = np.zeros_like(frames[0])
        m[max(int(y), 0):int(y + h), max(int(x), 0):int(x + w)] = 255
        p0 = cv2.goodFeaturesToTrack(frames[0], 200, 0.008, 9, mask=m)
        tr, ok = [p0[:, 0]], np.ones(len(p0), bool)
        for a, b in zip(frames[:-1], frames[1:]):
            p = tr[-1].reshape(-1, 1, 2).astype(np.float32)
            q, s1, _ = cv2.calcOpticalFlowPyrLK(a, b, p, None, **LK)
            back, s2, _ = cv2.calcOpticalFlowPyrLK(b, a, q, None, **LK)
            ok &= (s1[:, 0] == 1) & (s2[:, 0] == 1) & (np.linalg.norm(back - p, axis=2)[:, 0] < 0.35)
            tr.append(q[:, 0])
        out[name] = np.array(tr)[:, ok]
    return out, frames


def main():
    log = open(sys.argv[2], encoding="utf-8", errors="ignore").read()
    m = re.search(r"wind: from frame (\d+), ([\d.]+) px per m, (\d+) px wide, (.*)", log)
    v = cv2.VideoCapture(sys.argv[1])
    size = v.get(cv2.CAP_PROP_FRAME_WIDTH), v.get(cv2.CAP_PROP_FRAME_HEIGHT)
    k = size[0] / float(m.group(3))
    first, px = int(m.group(1)), float(m.group(2)) * k
    boxes = {n: [float(v) * k for v in (x, y, w, h)] for n, x, y, w, h in
             re.findall(r"(\w+) \[P: \(([-\d.]+), ([-\d.]+)\), S: \(([\d.]+), ([\d.]+)\)\]", m.group(4))}
    for q in sys.argv[3:]:
        boxes[q.split("=")[0]] = [float(n) * size[i % 2] for i, n in enumerate(q.split("=")[1].split(","))]
    tracks, frames = follow(sys.argv[1], first, boxes)
    print(f"{len(frames)} frames, {px:.1f} px per m")
    print("           points | way cm | speed cm/s     | change of speed from frame to frame, cm/s")
    print("                  | median | median  largest | median  99 %  largest | jerks > 12 cm/s per point and second")
    for name, p in tracks.items():
        if p.shape[1] < 3:
            print(f"{name:10s} {p.shape[1]:5d}   too few points could be followed")
            continue
        cm = 100.0 / px
        v = np.diff(p, axis=0) * cm * FPS
        # what the picture itself wobbles (compression, sampling): the middle of three frames
        v = np.median(np.stack([v[:-2], v[1:-1], v[2:]]), axis=0)
        a = np.linalg.norm(np.diff(v, axis=0), axis=2)
        s = np.linalg.norm(v, axis=2)
        way = np.linalg.norm(p.max(0) - p.min(0), axis=1) * cm
        print(f"{name:10s} {p.shape[1]:5d}  | {np.median(way):6.1f} | {np.median(s):6.1f}  {s.max():7.1f} | {np.median(a):6.2f}  {np.percentile(a, 99):5.1f}  {a.max():6.1f}  | "
              f"{(a > 12).sum() / a.shape[1] / (a.shape[0] / FPS):.2f}")


main()

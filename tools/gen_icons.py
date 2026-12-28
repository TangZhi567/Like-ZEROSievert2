"""Pictures of the items and people for the inventory: takes the raw photographs of the 3D models (test scenario "icons",
see scripts/tests/icons.gd and scripts/view3d/items3d.gd) and writes assets/icons/*.png.

  pwsh tools/run_test.ps1 -Scenario icons -Timeout 170 -UserArgs "--start=none"
  python -I tools/gen_icons.py
"""
import glob
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "test_shots", "icons")
OUT = os.path.join(ROOT, "assets", "icons")

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for f in sorted(glob.glob(os.path.join(SRC, "*.png"))):
        a = np.asarray(Image.open(f).convert("RGBA")).astype(np.float32) / 255.0
        k = a[..., 3:]
        rgb = np.where(k > 0.004, a[..., :3] / np.maximum(k, 0.004), 0.0)       # the edge pixels were mixed with black
        a = np.concatenate([np.clip(rgb, 0, 1), k], axis=2)
        name = os.path.basename(f)
        p = os.path.join(OUT, name)
        Image.fromarray((a * 255 + 0.5).astype(np.uint8)).save(p, optimize=True)
        if not os.path.exists(p + ".import"):
            open(p + ".import", "w", newline="\n").write(IMPORT)
        n += 1
    print(n, "icons,", sum(os.path.getsize(q) for q in glob.glob(os.path.join(OUT, "*.png"))) // 1024, "KB")


if __name__ == "__main__":
    main()

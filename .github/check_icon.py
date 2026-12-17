"""CI check: one of the icons pulled out of the exe matches assets/icon.ico at 32 px."""
import glob
import sys

from PIL import Image


def px32(path):
    im = Image.open(path)
    if (32, 32) not in im.info.get("sizes", set()):
        return None
    im.size = (32, 32)
    return im.convert("RGBA").tobytes()


want = px32(sys.argv[1])
ok = any(px32(f) == want for f in glob.glob(sys.argv[2] + "/*.ico"))
print("exe icon matches", sys.argv[1], ":", ok)
sys.exit(0 if ok else 1)

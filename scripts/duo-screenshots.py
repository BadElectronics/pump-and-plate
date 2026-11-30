"""Picks the App Store pictures out of the iPhone Duo simulator captures.

  duo-screenshots.py SHOTS_DIR

Each scene was captured from every display. For each scene this keeps the
capture that has an App Store iPhone Duo size and isn't blank, removes
transparency (App Store Connect rejects it) and saves it to SHOTS_DIR/final.
SHOTS_DIR/report.txt lists every capture and what was kept.
"""
import os
import re
import sys

from PIL import Image, ImageStat

OUTER = {(1398, 2034), (2034, 1398)}
INNER = {(2853, 2007), (2007, 2853)}


def main(root):
    raw = os.path.join(root, "raw")
    final = os.path.join(root, "final")
    os.makedirs(final, exist_ok=True)
    scenes = {}
    for f in sorted(os.listdir(raw)) if os.path.isdir(raw) else []:
        m = re.match(r"(.+)-(display\d|default)\.png$", f)
        if m:
            scenes.setdefault(m.group(1), []).append(f)

    lines = []
    for scene, files in sorted(scenes.items()):
        want = OUTER if scene.startswith("outer") else INNER
        kept = None
        for f in files:
            img = Image.open(os.path.join(raw, f))
            rgb = img.convert("RGB")
            spread = sum(ImageStat.Stat(rgb).stddev) / 3
            ok = img.size in want and spread > 4
            lines.append(f"{f}: {img.size[0]}x{img.size[1]} mode={img.mode} spread={spread:.1f}{' <- fits' if ok else ''}")
            if ok and kept is None:
                kept = f
                rgb.save(os.path.join(final, f"{scene}.png"), optimize=True)
        lines.append(f"== {scene}: {'kept ' + kept if kept else 'NO capture had the App Store size'}")
        lines.append("")

    report = "\n".join(lines) or "No captures."
    print(report)
    with open(os.path.join(root, "report.txt"), "w") as fh:
        fh.write(report + "\n")


if __name__ == "__main__":
    main(sys.argv[1])

#!/usr/bin/env python3
"""Renders assets/social-preview.png (1280x640, GitHub social preview) from assets/src/hero.txt.
Needs Pillow: python3 -m venv v && v/bin/pip install pillow && v/bin/python Scripts/render-social-preview.py"""
import re
from PIL import Image, ImageDraw, ImageFont

W, H = 1280, 640
img = Image.new("RGB", (W, H), "#0d1117")
d = ImageDraw.Draw(img)
mono = lambda s: ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", s)
sans = lambda s: ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", s)

# eye logo
cx, cy = 150, 150
d.line([(cx - 76, cy), (cx - 40, cy - 28), (cx, cy - 38), (cx + 40, cy - 28), (cx + 76, cy),
        (cx + 40, cy + 28), (cx, cy + 38), (cx - 40, cy + 28), (cx - 76, cy)], fill="#7ee787", width=6, joint="curve")
d.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], outline="#f2f2f2", width=5)
d.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill="#ff7b72")

d.text((250, 92), "agent-spotter", font=sans(72), fill="#f2f2f2")
d.text((254, 178), "Detect when an AI agent, not a human,", font=sans(34), fill="#c9d1d9")
d.text((254, 222), "is controlling your Mac's mouse and keyboard.", font=sans(34), fill="#c9d1d9")

# terminal card with the real output
d.rounded_rectangle([60, 300, W - 60, H - 40], radius=14, fill="#161b22")
for i, c in enumerate(["#ff5f56", "#ffbd2e", "#27c93f"]):
    d.ellipse([84 + i * 24, 318, 98 + i * 24, 332], fill=c)
lines = [l.rstrip("\n") for l in open("assets/src/hero.txt")]
keep = [l for l in lines if l.startswith(("[synthetic", "  bundle", "  team", "  into", "  [moderate]"))]
keep = [re.sub(r"pid \d+: ", "", re.sub(r"\(pid \d+\), ", "", l)) for l in keep][:5]
colors = {"[": "#7ee787"}
y = 352
for l in keep:
    s = l.strip()
    col = "#7ee787" if s.startswith("[synthetic") else "#f2cc60" if s.startswith("[moderate]") else "#c9d1d9"
    if len(l) > 78: l = l[:75] + "..."
    d.text((92, y), l, font=mono(22), fill=col)
    y += 34
d.text((92, H - 82), "Evidence, not verdicts.  On-device.  Apache-2.0.", font=sans(24), fill="#8b949e")
img.save("assets/social-preview.png")
print("ok")

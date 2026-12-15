#!/usr/bin/env python3
"""Renders a plain-text terminal capture as an SVG card.
Usage: render-terminal-svg.py input.txt output.svg "window title"
The text is shown verbatim (XML-escaped); only colour is added. /Users/<name>/ is replaced by ~/."""
import re, sys
from xml.sax.saxutils import escape

src, out, title = sys.argv[1], sys.argv[2], sys.argv[3]
lines = [re.sub(r"/Users/[^/\s]+/", "~/", l.rstrip("\n")) for l in open(src, encoding="utf-8")]
CH, LH, PAD, BAR = 8.4, 20, 22, 38
cols = max(len(l) for l in lines)
w, h = int(cols * CH + PAD * 2 + 8), int(len(lines) * LH + PAD * 2 + BAR)

def colour(line):
    s = line.lstrip()
    if line.startswith("$ "): return "#f2f2f2"
    if s.startswith("[synthetic-attributed]") or s.startswith("[synthetic-unattributed]"): return "#7ee787"
    if s.startswith("[moderate]"): return "#f2cc60"
    if s.startswith("[weak]"): return "#a5d6ff"
    if s.startswith("[strong]"): return "#ff7b72"
    if "evidence, not a verdict" in s or s.startswith(("Known benign", "remote-desktop", "…")): return "#8b949e"
    return "#c9d1d9"

body = []
for i, l in enumerate(lines):
    y = BAR + PAD + i * LH
    # textLength pins the width, so the card looks the same whichever monospace font the viewer uses.
    fit = f' textLength="{len(l) * CH:.1f}" lengthAdjust="spacingAndGlyphs"' if l.strip() else ""
    body.append(f'<text x="{PAD}" y="{y}" fill="{colour(l)}"{fit} xml:space="preserve">{escape(l)}</text>')
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" role="img" aria-label="{escape(title)}">
<title>{escape(title)}</title>
<rect width="{w}" height="{h}" rx="10" fill="#0d1117"/>
<rect width="{w}" height="{BAR}" rx="10" fill="#161b22"/><rect y="{BAR-10}" width="{w}" height="10" fill="#161b22"/>
<circle cx="20" cy="19" r="6" fill="#ff5f56"/><circle cx="40" cy="19" r="6" fill="#ffbd2e"/><circle cx="60" cy="19" r="6" fill="#27c93f"/>
<text x="{w/2}" y="24" fill="#8b949e" font-size="13" text-anchor="middle" font-family="-apple-system,Helvetica,Arial,sans-serif">{escape(title)}</text>
<g font-family="SF Mono,Menlo,Consolas,'DejaVu Sans Mono',monospace" font-size="14">
{chr(10).join(body)}
</g>
</svg>
'''
open(out, "w", encoding="utf-8").write(svg)

"""Regenerate the original Fight Clash interface art (SVG, no external assets)."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets/ui/clash"
OUT.mkdir(parents=True, exist_ok=True)
roles = {
    "steel": ("#334a63", "#23364e", "#17283b", "#6887a4", "#a3b8ca"),
    "strike": ("#ef4855", "#d72c3e", "#b92134", "#ff8c89", "#ffcdab"),
    "danger": ("#59404d", "#3d2b38", "#271d2c", "#92606d", "#b98083"),
    "back": ("#314457", "#203143", "#152333", "#648091", "#9eaeb9"),
}
states = ("normal", "hover", "pressed", "focus", "disabled")


def tint(rgb, amount):
    c = [int(rgb[i : i + 2], 16) for i in (1, 3, 5)]
    n = [round(v + (255 - v) * amount) if amount >= 0 else round(v * (1 + amount)) for v in c]
    return "#" + "".join(f"{max(0,min(255,v)):02x}" for v in n)


def button(role, state):
    top, mid, bottom, edge, rim = roles[role]
    focus = {"focus": "#fff1ab", "p1": "#ff596e", "p2": "#56c9ff", "dual": "#dab1ff"}.get(state)
    if state == "hover":
        top, mid, bottom = (tint(c, .10) for c in (top, mid, bottom))
        edge = tint(edge, .22)
    if state == "pressed":
        top, mid, bottom = (tint(c, -.18) for c in (top, mid, bottom))
    if focus:
        top, mid, bottom = (tint(c, .06) for c in (top, mid, bottom))
        edge, rim = focus, focus
    if state == "disabled":
        top, mid, bottom, edge, rim = "#292937", "#1d2430", "#151c27", "#414654", "#65707f"
    # Fixed nine-slice-compatible caps: the embossed shoulders never stretch.
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="48" viewBox="0 0 128 48">
<defs><linearGradient id="body" x1="0" y1="0" x2="0" y2="1" gradientUnits="objectBoundingBox"><stop offset="0" stop-color="{top}"/><stop offset=".22" stop-color="{mid}"/><stop offset=".8" stop-color="{mid}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>
<path d="M10 1H119L127 9V38L118 47H9L1 39V10Z" fill="#070c14"/>
<path d="M10 2H118L126 10V37L117 46H10L2 38V11Z" fill="url(#body)" stroke="{edge}" stroke-width="{2.8 if focus else 1.2}"/>
<path d="M11 5H117L123 11H6Z" fill="{rim}" opacity=".24"/>
<path d="M5 37H123L116 43H11Z" fill="{bottom}" opacity=".8"/>
<path d="M4 13L9 8H14L8 15V31L4 35Z" fill="{rim}" opacity=".35"/>
<path d="M124 13L119 8H114L120 15V31L124 35Z" fill="{rim}" opacity=".32"/>
<path d="M7 36L12 41H20M121 36L116 41H108" fill="none" stroke="{edge}" stroke-width="1.4" opacity=".85"/>
<path d="M17 4H111" stroke="{rim}" stroke-width="1" opacity=".36"/>
<path d="M16 44H112" stroke="#090f18" stroke-width="1" opacity=".65"/>
</svg>'''
    (OUT / f"button_{role}_{state}.svg").write_text(svg, encoding="utf-8")


for role in roles:
    for state in states:
        button(role, state)
for role in ("steel", "strike"):
    for state in ("p1", "p2", "dual"):
        button(role, state)

(OUT / "menu_backdrop.svg").write_text('''<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="720" viewBox="0 0 1280 720">
<defs><linearGradient id="base" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#182d45"/><stop offset=".48" stop-color="#0d1728"/><stop offset="1" stop-color="#080e19"/></linearGradient><linearGradient id="left" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#a22235" stop-opacity=".2"/><stop offset="1" stop-color="#a22235" stop-opacity="0"/></linearGradient><linearGradient id="right" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#2c74ae" stop-opacity="0"/><stop offset="1" stop-color="#2c74ae" stop-opacity=".15"/></linearGradient></defs>
<rect width="1280" height="720" fill="url(#base)"/>
<path d="M0 0H390L0 386Z" fill="url(#left)"/>
<path d="M1280 720H770L1280 215Z" fill="url(#right)"/>
<g fill="none" stroke="#597a99" stroke-width="1" opacity=".12"><path d="M0 152L152 0M0 180L180 0M0 208L208 0M0 236L236 0M0 264L264 0"/><path d="M1280 450L1010 720M1280 478L1038 720M1280 506L1066 720M1280 534L1094 720M1280 562L1122 720"/></g>
<path d="M0 0H370L336 4H0Z" fill="#da4050" opacity=".72"/>
<path d="M1280 720H890L930 716H1280Z" fill="#469bdb" opacity=".62"/>
<g fill="none" stroke="#5f7187" stroke-width="2" opacity=".18"><path d="M34 16H6V46M1274 674V706H1246"/><path d="M0 689H148L169 710H299M1280 31H1132L1111 10H981"/></g>
<g fill="none" stroke="#607b96" opacity=".06" stroke-width="3"><path d="M431 231L640 103L849 231V489L640 617L431 489Z"/><path d="M471 255L640 151L809 255V465L640 569L471 465Z"/><path d="M486 360H794M640 178V542"/></g></svg>''',encoding="utf-8")

(OUT/"clash_crest.svg").write_text('''<svg xmlns="http://www.w3.org/2000/svg" width="112" height="112" viewBox="0 0 112 112">
<defs><linearGradient id="metal" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fff1dc"/><stop offset="1" stop-color="#6986a0"/></linearGradient></defs>
<path d="M56 3L102 28V83L56 109L10 83V28Z" fill="#0a1221" stroke="#e6b46a" stroke-width="2.8"/>
<path d="M56 9L96 32V80L56 103L16 80V32Z" fill="#182b40" stroke="#516c85" stroke-width="1.4"/>
<path d="M23 25L50 40L44 49L22 38Z" fill="#fa5364"/><path d="M89 25L62 40L68 49L90 38Z" fill="#49b8f8"/>
<path d="M24 52H55L50 61H36V70H49L43 79H36V91L24 84Z" fill="url(#metal)"/>
<path d="M59 52H88L81 62H69V80L79 77L88 84L62 94L57 85Z" fill="url(#metal)"/>
<path d="M51 14L61 14L56 24Z" fill="#ffd37f"/><path d="M49 101H63L56 106Z" fill="#ffd37f"/></svg>''',encoding="utf-8")

for state,color in [("normal","#9bb4cb"),("highlight","#ffd370"),("disabled","#566678")]:
    (OUT/f"slider_{state}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 1L22 7V17L12 23L2 17V7Z" fill="#182b42" stroke="{color}" stroke-width="2"/><path d="M12 5L18 9V15L12 19L6 15V9Z" fill="{color}"/><path d="M12 5L18 9L12 12L6 9Z" fill="#fff" opacity=".36"/></svg>',encoding="utf-8")
print(f"{len(list(OUT.glob('*.svg')))} UI assets")

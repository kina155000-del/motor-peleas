"""Regenerate the original Fight Clash interface art (SVG, no external assets)."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets/ui/clash"
OUT.mkdir(parents=True, exist_ok=True)
roles = {
    "steel": ("#373631", "#242322", "#151515", "#989080", "#f1e7cc"),
    "strike": ("#ffdc80", "#e9bb54", "#bd8a2f", "#fff0b0", "#fff5da"),
    "danger": ("#3e3128", "#28221e", "#171515", "#ac8050", "#f2cb8e"),
    "back": ("#343434", "#252525", "#151515", "#77746f", "#dedacf"),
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
        top, mid, bottom, edge, rim = "#282725", "#1c1b1a", "#111111", "#46443f", "#77736c"
    # Fixed nine-slice-compatible caps: the embossed shoulders never stretch.
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="48" viewBox="0 0 128 48">
<defs><linearGradient id="body" x1="0" y1="0" x2="0" y2="1" gradientUnits="objectBoundingBox"><stop offset="0" stop-color="{top}"/><stop offset=".22" stop-color="{mid}"/><stop offset=".8" stop-color="{mid}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>
<path d="M10 1H119L127 9V38L118 47H9L1 39V10Z" fill="#050505"/>
<path d="M10 2H118L126 10V37L117 46H10L2 38V11Z" fill="url(#body)" stroke="{edge}" stroke-width="{2.8 if focus else 1.2}"/>
<path d="M11 5H117L123 11H6Z" fill="{rim}" opacity=".24"/>
<path d="M5 37H123L116 43H11Z" fill="{bottom}" opacity=".8"/>
<path d="M4 13L9 8H14L8 15V31L4 35Z" fill="{rim}" opacity=".35"/>
<path d="M124 13L119 8H114L120 15V31L124 35Z" fill="{rim}" opacity=".32"/>
<path d="M7 36L12 41H20M121 36L116 41H108" fill="none" stroke="{edge}" stroke-width="1.4" opacity=".85"/>
<path d="M17 4H111" stroke="{rim}" stroke-width="1" opacity=".36"/>
<path d="M16 44H112" stroke="#080808" stroke-width="1" opacity=".65"/>
</svg>'''
    (OUT / f"button_{role}_{state}.svg").write_text(svg, encoding="utf-8")


for role in roles:
    for state in states:
        button(role, state)
for role in ("steel", "strike"):
    for state in ("p1", "p2", "dual"):
        button(role, state)

(OUT / "menu_backdrop.svg").write_text('''<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="720" viewBox="0 0 1280 720">
<defs><linearGradient id="base" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#25221b"/><stop offset=".48" stop-color="#0d0d0e"/><stop offset="1" stop-color="#040404"/></linearGradient><linearGradient id="left" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#b68a3a" stop-opacity=".2"/><stop offset="1" stop-color="#b68a3a" stop-opacity="0"/></linearGradient><linearGradient id="right" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#a6a098" stop-opacity="0"/><stop offset="1" stop-color="#a6a098" stop-opacity=".15"/></linearGradient></defs>
<rect width="1280" height="720" fill="url(#base)"/>
<path d="M0 0H390L0 386Z" fill="url(#left)"/>
<path d="M1280 720H770L1280 215Z" fill="url(#right)"/>
<g fill="none" stroke="#8f8061" stroke-width="1" opacity=".12"><path d="M0 152L152 0M0 180L180 0M0 208L208 0M0 236L236 0M0 264L264 0"/><path d="M1280 450L1010 720M1280 478L1038 720M1280 506L1066 720M1280 534L1094 720M1280 562L1122 720"/></g>
<path d="M0 0H370L336 4H0Z" fill="#d6ab50" opacity=".72"/>
<path d="M1280 720H890L930 716H1280Z" fill="#c5b99e" opacity=".62"/>
<g fill="none" stroke="#a89771" stroke-width="2" opacity=".18"><path d="M34 16H6V46M1274 674V706H1246"/><path d="M0 689H148L169 710H299M1280 31H1132L1111 10H981"/></g>
<g fill="none" stroke="#b5a17a" opacity=".06" stroke-width="3"><path d="M431 231L640 103L849 231V489L640 617L431 489Z"/><path d="M471 255L640 151L809 255V465L640 569L471 465Z"/><path d="M486 360H794M640 178V542"/></g></svg>''',encoding="utf-8")

(OUT/"clash_crest.svg").write_text('''<svg xmlns="http://www.w3.org/2000/svg" width="112" height="112" viewBox="0 0 112 112">
<defs><linearGradient id="metal" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fffaf0"/><stop offset="1" stop-color="#b9af95"/></linearGradient></defs>
<path d="M56 3L102 28V83L56 109L10 83V28Z" fill="#0b0a08" stroke="#e5be65" stroke-width="2.8"/>
<path d="M56 9L96 32V80L56 103L16 80V32Z" fill="#24211a" stroke="#766447" stroke-width="1.4"/>
<path d="M23 25L50 40L44 49L22 38Z" fill="#ffdb86"/><path d="M89 25L62 40L68 49L90 38Z" fill="#e9e3d4"/>
<path d="M24 52H55L50 61H36V70H49L43 79H36V91L24 84Z" fill="url(#metal)"/>
<path d="M59 52H88L81 62H69V80L79 77L88 84L62 94L57 85Z" fill="url(#metal)"/>
<path d="M51 14L61 14L56 24Z" fill="#ffd37f"/><path d="M49 101H63L56 106Z" fill="#ffd37f"/></svg>''',encoding="utf-8")

for state,color in [("normal","#dec98a"),("highlight","#fff0b0"),("disabled","#77736b")]:
    (OUT/f"slider_{state}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 1L22 7V17L12 23L2 17V7Z" fill="#171614" stroke="{color}" stroke-width="2"/><path d="M12 5L18 9V15L12 19L6 15V9Z" fill="{color}"/><path d="M12 5L18 9L12 12L6 9Z" fill="#fff" opacity=".36"/></svg>',encoding="utf-8")

icons = {
    "fight": '<path d="M4 3l3 1 12 13-2 2L4 6zM20 3l-3 1L5 17l2 2L20 6z"/><path d="M3 16l5 5m8-5l5 5"/>',
    "mode": '<rect x="2.5" y="5" width="19" height="14" rx="3"/><path d="M5 12h6m-3-3v6m8-4h.1m3 3h.1"/>',
    "stage": '<path d="M3 20V6l6-3 6 3 6-3v14l-6 3-6-3zM9 3v14M15 6v14"/><path d="M4.5 13l3-3m3 4l3-3m3 2l3-3"/>',
    "config": '<path d="M10 2h4l1 3 3 1 3-1v4l-2 2v3l2 2v4l-3-1-3 1-1 3h-4l-1-3-3-1-3 1v-4l2-2v-3L3 9V5l3 1 3-1z"/><circle cx="12" cy="12" r="3.2"/>',
    "help": '<circle cx="12" cy="12" r="9.5"/><path d="M8.7 8.5a3.4 3.4 0 116 2.2c-2 1.5-2.7 2-2.7 4"/><circle cx="12" cy="18.1" r=".7" fill="{ink}"/>',
    "exit": '<path d="M4 3h8v18H4zM10 12h11m-4-4l4 4-4 4"/>',
    "back": '<path d="M10 5l-7 7 7 7M3 12h17"/>',
    "roster": '<rect x="2.5" y="3.5" width="8" height="7.5" rx="1"/><rect x="13.5" y="3.5" width="8" height="7.5" rx="1"/><rect x="2.5" y="13" width="8" height="7.5" rx="1"/><rect x="13.5" y="13" width="8" height="7.5" rx="1"/>',
    "catalog": '<path d="M4 5h16v15H4zM4 8h16M9 12h6M9 16h6M8 2v5M16 2v5"/>',
    "download": '<path d="M12 3v12m-5-5l5 5 5-5M4 16v5h16v-5"/>',
    "update": '<path d="M20 11a8 8 0 10-2 6M20 4v7h-7"/><path d="M12 8v5l3 2"/>',
    "ai": '<rect x="5" y="6" width="14" height="14" rx="2"/><path d="M8 3v3m8-3v3M8 20v2m8-2v2M2 10h3m-3 6h3m14-6h3m-3 6h3"/><circle cx="10" cy="12" r="1"/><circle cx="15" cy="12" r="1"/><path d="M9 16h6"/>',
    "import": '<path d="M5 3h9l5 5v13H5zM14 3v5h5M2 13h12m-4-4l4 4-4 4"/>',
    "folder": '<path d="M2 5h8l3 3h9l-2 12H2zM2 8h20"/>',
    "delete": '<path d="M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7"/>',
    "diagnostic": '<circle cx="10" cy="10" r="6.5"/><path d="M15 15l6 6M6 10h8M10 6v8"/>',
    "search": '<circle cx="10" cy="10" r="6.5"/><path d="M15 15l6 6"/>',
    "pause": '<path d="M6 4h4v16H6zM14 4h4v16h-4z" fill="{ink}"/>',
    "play": '<path d="M7 4l14 8-14 8z" fill="{ink}"/>',
    "check": '<path d="M4 12l5 5L20 6"/>',
    "clock": '<circle cx="12" cy="12" r="9.5"/><path d="M12 6v7l4 3"/>',
    "film": '<rect x="3" y="4" width="18" height="16" rx="1"/><path d="M3 9h18M3 15h18M8 4v5m8-5v5M8 15v5m8-5v5"/><path d="M10 10l5 2-5 2z" fill="{ink}"/>',
    "voice": '<path d="M3 9h4l5-4v14l-5-4H3zM16 8q5 4 0 8M19 5q8 7 0 14"/>',
    "swap": '<path d="M3 7h17m-5-4l5 4-5 4M21 17H4m5-4l-5 4 5 4"/>',
    "event": '<path d="M13 2L4 14h7l-1 8 10-13h-7z"/>',
    "meteors": '<path d="M2 5l8 5m-4-8l7 6M1 10l7 2"/><path d="M14 8l5 2 3 5-3 6-6 1-4-4 1-6zM14 12l3 2-1 3-3-1z"/>',
    "lightning": '<path d="M13 2L4 14h7l-1 8 10-13h-7z" fill="{ink}"/>',
    "quake": '<path d="M2 17h6l3-5 3 8 3-5h5M3 10l3-3m12 3l3-3M12 2v5"/>',
    "medkit": '<rect x="3" y="6" width="18" height="15" rx="2"/><path d="M9 6V3h6v3M12 10v7m-3.5-3.5h7"/>',
    "low_gravity": '<path d="M4 20h16M12 16V3m-5 5l5-5 5 5M5 13l-2-2m18 0l-2 2"/>',
    "tornado": '<path d="M3 4h18M5 8h14M8 12h10M9 16h6M11 20h3"/>',
    "geysers": '<path d="M4 21h16M9 21V9m6 12V9M12 21V3M7 8q-4 0-4 4m14-4q4 0 4 4"/>',
    "bombs": '<circle cx="10" cy="15" r="7"/><path d="M14 10l3-3q2-3 4-1M19 2v2m3 3h-2"/>',
    "blizzard": '<path d="M12 2v20M3 7l18 10M21 7L3 17M9 3l3 3 3-3M9 21l3-3 3 3"/>',
    "round": '<path d="M7 3h10v5c0 5-3 7-5 7s-5-2-5-7zM7 5H3v3c0 3 2 4 4 4m10-7h4v3c0 3-2 4-4 4M12 15v5M8 21h8"/>',
}
for name, geometry in icons.items():
    for variant, ink in [("light", "#f4efe1"), ("dark", "#1b170d")]:
        glyph = geometry.replace("{ink}", ink)
        (OUT / f"icon_{name}_{variant}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="{ink}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{glyph}</g></svg>',
            encoding="utf-8")
print(f"{len(list(OUT.glob('*.svg')))} UI assets")

"""Extract the exact player-provided 235x254 JPEG atlas, preserving its pixel art.
No redrawing, upscaling, filtering or generative assets. Transparent foreground
uses tight, binary silhouettes around the original glyphs. Blue X/cross/stick
buttons retain every interior RGB pixel; no chroma-key erases their blue art.
The source is included for reproducibility; output is packed without resampling.
"""
from pathlib import Path
import json
from PIL import Image, ImageDraw

ROOT=Path(__file__).resolve().parents[1]
src=Image.open(ROOT/"tools/tutorial_atlas_source.jpg").convert("RGB")
assert src.size==(235,254)
rects={
    # Xbox face buttons and shoulder/trigger groups.
    "xb_x":(1,32,19,51),"xb_a":(19,32,39,51),
    "xb_y":(55,1,74,23),"xb_b":(19,52,38,72),
    "xb_lb":(1,0,19,13),"xb_rb":(19,0,38,13),
    "xb_lt":(1,13,19,31),"xb_rt":(19,13,38,31),
    "ps_square":(1,108,19,128),"ps_cross":(19,108,38,128),
    "ps_triangle":(1,128,19,149),"ps_circle":(19,128,38,149),
    "ps_l1":(1,76,20,89),"ps_r1":(21,76,43,89),
    "ps_l2":(1,89,20,108),"ps_r2":(21,89,43,108),
    "dpad":(38,27,75,64),"ps_dpad":(38,114,75,151),
    "stick_l":(3,153,24,178),"stick_r":(54,153,74,178),
    "mouse":(80,153,101,179),
    "key_escape":(1,179,29,198),"key_tab":(1,198,38,216),
    "key_shift":(1,216,39,235),
    "key_ctrl":(1,235,35,254),"key_alt":(35,235,69,254),
    "key_space":(69,235,114,254),"key_enter":(114,235,158,254),
    "key_back":(158,235,191,254),
}
# Exact 10-key columns of the three keyboard rows, no including neighboring keys.
xs=[41,59,78,96,114,132,151,169,188,206,227]
for names, y0,y1 in [
    ("QWERTYUIOP",179,198),
    ("ASDFGHJKL↑",198,216),
    ("ZXCVBNM←↓→",216,235),
]:
    for i, name in enumerate(names):
        key={"↑":"up","←":"left","↓":"down","→":"right"}.get(name,name.lower())
        rects["key_"+key]=(xs[i],y0,xs[i+1],y1)

def cut(key,rect):
    im=src.crop(rect).convert("RGBA")
    w,h=im.size
    mask=Image.new("L",(w,h),0)
    draw=ImageDraw.Draw(mask)
    if key in ("dpad","ps_dpad"):
        # Cross-shaped original outline, including the separate cap segments.
        draw.rounded_rectangle((int(w*.34),1,int(w*.67),h-2),radius=4,fill=255)
        draw.rounded_rectangle((1,int(h*.34),w-2,int(h*.67)),radius=4,fill=255)
        draw.ellipse((int(w*.29),int(h*.29),int(w*.72),int(h*.72)),fill=255)
    elif key.startswith("key_") or key.endswith(("lb","rb","lt","rt","l1","r1","l2","r2")):
        draw.rounded_rectangle((1,1,w-2,h-2),radius=2,fill=255)
    else:
        draw.ellipse((1,1,w-2,h-2),fill=255)
    im.putalpha(mask)
    return im

# Fixed-height rows, tight glyph region, 2px gutters prevent filtering bleed.
cellw,cellh,cols=50,42,10
atlas=Image.new("RGBA",(cols*cellw,((len(rects)+cols-1)//cols)*cellh))
metadata={}
for i,(key,rect) in enumerate(rects.items()):
    im=cut(key,rect)
    x=(i%cols)*cellw+2
    y=(i//cols)*cellh+2
    assert im.width<=cellw-4 and im.height<=cellh-4
    atlas.paste(im,(x,y))
    metadata[key]=[x,y,im.width,im.height]
out=ROOT/"assets/ui/tutorial"
atlas.save(out/"icons.png",optimize=True)
(out/"icons.json").write_text(json.dumps(metadata,indent=2,ensure_ascii=False)+"\n")

"""Flat SVG swatches. Sample at x=128,384,640,896 and the same four y coordinates."""
from pathlib import Path
import sys
from make_probes12 import write
from make_probes16 import OFF, srgb

HEX = ["#fff", "#ffff", "#fff8", "#fff0", "#ffffff", "#ffffffff", "#ffffff80", "#ffffff00",
       "#ff0000ff", "#ff000080", "#ff000000", "#12345678", "transparent", "rgba(255,0,0,0)",
       "color(srgb 1 0 0 / 0.5)", "color(display-p3 1 0 0 / 0.5)"]
HSL = [f"hsl({h},100%,{l}%)" for l in [50,85] for h in [0,30,60,90,120,180,240,300]]
HUES = ["hsl(120deg 100% 85%)", "hsl(120,50%,50%)", "hsl(120deg,100%,50%)", "hsl(0,0%,85%)",
        "hsl(1,100%,50%)", "hsl(2,100%,50%)", "hsl(3,100%,50%)", "hsl(4,100%,50%)",
        "hsl(5,100%,50%)","hsl(6,100%,50%)","hsl(7,100%,50%)","hsl(8,100%,50%)",
        "hsl(10,100%,50%)","hsl(20,100%,50%)","hsl(45,100%,50%)","hsl(360,100%,50%)"]

def main(root):
    root.mkdir(parents=True)
    def icon(name, body):
        write(root, "svg-draw-" + name, svgs={"shape.svg": (body, "")}, group=OFF,
              layers=[{"name":"shape", "image-name":"shape.svg", "glass":False}],
              fill={"solid":srgb(0.2,0.4,0.6)})
    for name, fills in [("hex", HEX), ("hsl", HSL), ("hues", HUES)]:
        icon(name, "".join(f'<rect x="{256*(i%4)}" y="{256*(i//4)}" width="256" height="256" fill="{fill}"/>'
                           for i,fill in enumerate(fills)))
    for name, a, b in [("fade",1,0), ("fade-half",1,.5), ("fade-both",.5,.5), ("rise",0,1)]:
        icon(name, f'<defs><linearGradient id="g"><stop offset="0" stop-color="#ff0000" stop-opacity="{a}"/>'
             f'<stop offset="1" stop-color="#00ff00" stop-opacity="{b}"/></linearGradient></defs>'
             '<rect width="1024" height="1024" fill="url(#g)"/>')
    for name, attrs in [("attr",'stop-color="white"'), ("style",'style="stop-color:white"'), ("class",'class="s"')]:
        for count in (1,2):
            stops = "".join(f'<stop offset="{i}" {attrs}/>' for i in range(count))
            icon(f"stop-{name}-{count}", f'<style>.s{{stop-color:white}}</style><defs><linearGradient id="g">{stops}</linearGradient></defs>'
                 '<rect width="1024" height="1024" fill="url(#g)"/>')
    for tag in ["symbol","a","switch","g"]:
        icon(tag, f'<{tag} id="s"><rect x="200" y="200" width="600" height="600" fill="red"/></{tag}>')

if __name__ == "__main__":
    main(Path(sys.argv[1]))

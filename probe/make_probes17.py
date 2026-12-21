"""Small checks for color conversion, rim and group compositing in the flat icon."""
from pathlib import Path
import sys
from make_probes12 import write
from make_probes16 import OFF, BLACK, srgb, p3


def main(root):
    root.mkdir(parents=True)
    layer = lambda **keys: [{"name": "shape", "image-name": "shape.svg", "glass": False, **keys}]
    for v in [0.41790, 0.41800, 0.41805, 0.41808, 0.41810, 0.41811, 0.41813]:
        write(root, f"icc-dark-blue-{round(v*1e5)}", fill={"solid": srgb(0, 0, v)})
    for v in [0.19999, 0.2, 0.20001, 0.20002]:
        write(root, f"icc-dark-gray-{round(v*1e5)}", fill={"solid": srgb(v, v, v)})
    for name, tint in [("red",lambda v:(1,v,v)), ("green",lambda v:(v,1,v)), ("blue",lambda v:(v,v,1))]:
        for d in [0,1,2,4,8]:
            v = ({"red":73448,"green":67861,"blue":72080}[name]+d)/1e5
            write(root, f"icc-light-{name}-{round(v*1e5)}", layers=layer(fill={"solid":srgb(*tint(v))}))
    for name,rgb in [("red",(1,0,0)),("green",(0,1,0)),("pink",(1,.4,.7)),("yellow",(1,1,0))]:
        write(root,"tint-srgb-"+name, fill=BLACK, group=OFF, layers=layer(fill={"solid":srgb(*rgb)}))
    for value in [0,0.1,0.19,0.2,0.21,0.3,0.65,0.75,0.8,0.85,0.9,0.95,1]:
        write(root,f"rim-{round(value*100)}",fill={"solid":p3(value,value,value)},group=OFF,layers=layer())
    for name, extras in [("multiply",{"blend-mode":"multiply"}),("screen",{"blend-mode":"screen"}),
                         ("lighten",{"blend-mode":"lighten"}),("half",{"opacity":0.5}),
                         ("multiply-half",{"opacity":0.5,"blend-mode":"multiply"}),("hidden",{"hidden":True})]:
        write(root, "group-flat-"+name, group={**OFF, **extras}, layers=layer(fill={"solid":srgb(.8,.3,.2)}),
              fill={"solid":srgb(.2,.6,.4)})
    for name,body in [("css-solid",'<style>.c {stroke:#fff;fill:#000;stroke-width:20}</style><circle class="c" cx="512" cy="512" r="200" fill="#ffffff"/>'),
                      ("css-stop",'<style>.p{stop-color:#fff}</style><defs><linearGradient id="g"><stop offset="0" class="p"/></linearGradient></defs><rect x="212" y="212" width="600" height="600" fill="url(#g)"/>'),
                      ("p3",'<circle cx="512" cy="512" r="300" fill="color(display-p3 0.7 0.4 0.2)"/>'),
                      ("srgb",'<circle cx="512" cy="512" r="300" fill="color(srgb 0.7 0.4 0.2)"/>')]:
        write(root, "svg-flat-"+name, svgs={"shape.svg":(body,"")}, fill=BLACK, group=OFF, layers=layer())


if __name__ == "__main__":
    main(Path(sys.argv[1]))

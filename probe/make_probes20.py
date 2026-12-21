"""Pack overlapping layers, group opacity, blend modes and SVG stop tests into icon swatches."""
import sys
from pathlib import Path
from make_probes12 import write
from make_probes16 import srgb, OFF

MODES = ('normal multiply screen overlay darken lighten color-dodge color-burn soft-light hard-light '
         'difference exclusion hue saturation color luminosity plus-darker plus-lighter').split()


def main(root):
    root.mkdir(parents=True)
    bg = {"solid": srgb(.2, .4, .6)}
    def layer(name, **options):
        return {"image-name": name + ".svg", "name": name, "glass": False, **options}
    colors = ["#cc6633", "#000000", "#ffffff", "#40c0e0"]
    def bars(colors, alpha):
        return ''.join(f'<rect x="{256*j}" y="{256*i}" width="256" height="256" fill="{c}" fill-opacity="{a}"/>'
                       for j,c in enumerate(colors) for i,a in enumerate(alpha))
    svgs = {'src.svg': (bars(colors, [1,.75,.5,.25]), ''),
            'dst.svg': (bars(['#336699','#f25f20','#239dca','#da5240'], [1,.75,.5,.25]), '')}
    for mode in MODES:
        key = {"blend-mode": mode}
        write(root, 'group-'+mode, svgs={'src.svg': svgs['src.svg']}, layers=[layer('src')], group=OFF | key, fill=bg)
        write(root, 'layer-'+mode, svgs=svgs, layers=[layer('src',**key), layer('dst')], group=OFF, fill=bg)
    for mode in ['multiply', 'screen', 'overlay', 'hue', 'plus-darker', 'plus-lighter']:
        write(root, 'opacity-'+mode, svgs={'src.svg': svgs['src.svg']}, layers=[layer('src')],
              group=OFF | {"blend-mode":mode, "opacity":.5}, fill=bg)
    def gradients(name, rows):
        defs = ''
        shapes = ''
        for i, stops in enumerate(rows):
            body = ''.join(f'<stop offset="{j/(len(stops)-1)}" stop-color="{c}" stop-opacity="{a}"/>'
                           for j,(c,a) in enumerate(stops))
            defs += f'<linearGradient id="g{i}">{body}</linearGradient>'
            shapes += f'<rect y="{i*1024//len(rows)}" width="1024" height="{1024//len(rows)}" fill="url(#g{i})"/>'
        write(root,name,svgs={'src.svg':('<defs>'+defs+'</defs>'+shapes,'')},layers=[layer('src')],group=OFF,fill=bg)
    colors = ['#ff0000','#00ff00','#0000ff','#ffff00','#00ffff','#ff00ff','#ffffff','#000000',
              '#808080','#336699','#cc6633','#112233','#1177bb','#e6128f','#abcd03','#ff6633']
    gradients('stops', [[(c,1),(c,1)] for c in colors])
    gradients('colors', [[(c,1),(colors[(i+1)%16],1)] for i,c in enumerate(colors)])
    gradients('alpha', [[(c,1),(colors[(i+1)%16],.5)] for i,c in enumerate(colors)])
    gradients('multi', [[(c,.5),(colors[(i+1)%16],.1),(colors[(i+2)%16],1)] for i,c in enumerate(colors)])
    gradients('neutrals', [[('#ffffff', a),('#000000', b)] for a,b in [(1,.5),(.5,1),(.1,1),(1,.1),(.1,.8),(.5,.2),(1,0),(0,1)]])
    gradients('gamma', [[(f'#{i*16:02x}0000',1), (f'#{i*16+15:02x}0000',1)] for i in range(16)])


if __name__ == '__main__':
    main(Path(sys.argv[1]))

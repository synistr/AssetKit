import CoreGraphics
import Foundation

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
func report(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
    let c = CGColor(colorSpace: srgb, components: [r, g, b, 1])!
    let p = c.converted(to: p3, intent: .defaultIntent, options: nil)!.components!.prefix(3)
    print(r, g, b, p[0], p[1], p[2], (p.max()! + p.min()!) / 2)
}
for n in [0, 1, 100, 1000, 10000, 19999, 20000, 20001, 20002, 25000, 40000, 41800, 41810, 41811, 41812, 41813,
          41816, 50000, 67860, 67861, 72079, 72080, 73447, 73448, 84999, 85000, 85001, 90000, 100000] {
    let t = CGFloat(n) / 100000
    report(t,t,t)
    report(t,0,0)
    report(0,t,0)
    report(0,0,t)
    report(1,t,t)
    report(t,1,t)
    report(t,t,1)
}

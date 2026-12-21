import Foundation

/// Icon Composer pre-render, following the RenderBox display list that IconRendering builds for
/// actool 27.0 (`renderedLegacyCompatibleIconWithConfiguration:forDeviceClass:`; recorded from the
/// framework, glass-lab/FINDINGS-recipe.md). Working space: extended sRGB, gamma-encoded and
/// unclamped (a Display P3 color keeps its components outside 0...1, as RenderBox's),
/// premultiplied Float planes. Per group, back to front: colored or black shadow (blur 22.4,
/// offset +16/+16, plus-darker), backdrop blur 64 inside the shape (blur material), content
/// masked by the translucency shader, glow and two glass highlights (plus-lighter). Then the
/// chiclet rim overlay. Output: sRGB 8-bit BGRA.
enum GlassRender {
    static let n = 1024
    static let count = n * n

    struct Image {
        var r: [Float], g: [Float], b: [Float], a: [Float]
        init(fill r: Float = 0, _ g: Float = 0, _ b: Float = 0, _ a: Float = 0) {
            self.r = [Float](repeating: r, count: GlassRender.count)
            self.g = [Float](repeating: g, count: GlassRender.count)
            self.b = [Float](repeating: b, count: GlassRender.count)
            self.a = [Float](repeating: a, count: GlassRender.count)
        }
    }

    // MARK: color

    static func toLinear(_ c: Float) -> Float {
        let a = abs(c)
        let v = a <= 0.04045 ? a / 12.92 : powf((a + 0.055) / 1.055, 2.4)
        return c < 0 ? -v : v
    }

    static func toGamma(_ c: Float) -> Float {
        let a = abs(c)
        let v = a <= 0.0031308 ? a * 12.92 : 1.055 * powf(a, 1 / 2.4) - 0.055
        return c < 0 ? -v : v
    }

    // Core Graphics sRGB → Display P3 primaries measured on the linear segment of
    // the transfer curve, with neutral preserved, and the inverse. The small cross
    // terms matter at actool's dark and light cutoffs.
    static let srgbToP3: [Float] = [
        0.82242610, 0.17755701, 0.00001689,
        0.03321983, 0.96679823, -0.00001806,
        0.01707418, 0.07237479, 0.91055103,
    ]
    static let p3ToSRGB: [Float] = [
        1.22500260, -0.22497541, -0.00002719,
        -0.04209227, 1.04207082, 0.00002145,
        -0.01962492, -0.07860997, 1.09823489,
    ]

    static func convert(_ rgb: (Float, Float, Float), _ m: [Float]) -> (Float, Float, Float) {
        let l = (toLinear(rgb.0), toLinear(rgb.1), toLinear(rgb.2))
        return (toGamma(m[0] * l.0 + m[1] * l.1 + m[2] * l.2),
                toGamma(m[3] * l.0 + m[4] * l.1 + m[5] * l.2),
                toGamma(m[6] * l.0 + m[7] * l.1 + m[8] * l.2))
    }

    /// An Icon Composer color as P3 gamma components + alpha.
    static func p3(_ color: IconComposerCompiler.IconColor) -> (Float, Float, Float, Float) {
        let c = color.components.map(Float.init)
        switch color.colorSpaceID {
        case 2, 6: return (c[0], c[0], c[0], c.count > 1 ? c[1] : 1)
        case 3: return (c[0], c[1], c[2], c[3])
        default:
            let p = convert((c[0], c[1], c[2]), srgbToP3)
            return (p.0, p.1, p.2, c[3])
        }
    }

    // RenderBox addresses its transfer tables with the high 12 bits of
    // the magnitude of a half. Each bin uses its midpoint except black and white.
    private static func transfer(_ value: Float, _ curve: (Float) -> Float) -> Float {
        let bits = Float16(value).bitPattern & 0xfff8
        let magnitude = bits & 0x7fff
        if magnitude == 0 { return 0 }
        if magnitude == Float16(1).bitPattern { return value < 0 ? -1 : 1 }
        return Float(Float16(curve(Float(Float16(bitPattern: bits | 4)))))
    }

    // Combine the two lookups for the opaque output. Limit the table to
    // 0...1 because the destination stores normalized sRGB bytes.
    private static let outputBytes: [Float] = (0...(Float16(1).bitPattern >> 3)).map { index in
        let color = Float(Float16(bitPattern: index << 3))
        return 255 * transfer(transfer(color, toLinear), toGamma)
    }

    /// Convert a fill stop through Display P3 to the extended sRGB working space.
    static func working(_ color: IconComposerCompiler.IconColor) -> (Float, Float, Float, Float) {
        let (r, g, b, a) = p3(color)
        if color.colorSpaceID == 2 || color.colorSpaceID == 6 { return (r, g, b, a) }
        let red = transfer(r, toLinear), green = transfer(g, toLinear), blue = transfer(b, toLinear)
        func component(_ row: Int) -> Float {
            func half(_ x: Float) -> Float { Float(Float16(x)) }
            let y = half(green * half(p3ToSRGB[row + 1]))
            let xy = half(y + red * half(p3ToSRGB[row]))
            return transfer(xy + blue * half(p3ToSRGB[row + 2]), toGamma)
        }
        return (component(0), component(3), component(6), a)
    }

    typealias Stop = (color: (Float, Float, Float, Float), location: Float)

    /// A fill's stops in the working space. An automatic gradient is RenderBox's
    /// `RBColorMakeGradient` (actool 27.3): the color's luma picks how far a second stop moves
    /// toward white, lighter at the top with the color at 0.7, or for a light color darker at
    /// the bottom with the color at 0.3; both first gain 20% saturation.
    static func stops(_ fill: IconComposerCompiler.Fill) -> [Stop] {
        switch fill {
        case .solid(let c): return [(working(c), Float(0))]
        case .gradient(let a, let b, _): return [(working(a), Float(0)), (working(b), Float(1))]
        case .automaticGradient(let color):
            // Shaded in the color's own space (a Display P3 color's P3 components).
            let c = color.components, gray = c.count == 2
            let rgb = gray ? [c[0], c[0], c[0]] : Array(c.prefix(3))
            let y = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
            let k = y <= 0.25 ? 0.2 : y <= 0.5 ? 0.25 : y <= 0.75 ? 0.3 : -0.1
            let shaded = rgb.map { v -> Double in
                let m = v + (v - y) * 0.2
                return k < 0 ? m * (1 + k) : m + (1 - m) * k
            }
            var other = color
            other.components = gray ? [shaded[0], c[1]] : shaded + [c[3]]
            let (base, lit) = (working(color), working(other))
            return y <= 0.75 ? [(lit, Float(0)), (base, Float(0.7))] : [(base, Float(0.3)), (lit, Float(1))]
        }
    }

    /// The premultiplied mix of the stops at `t`; layers ease each segment (smoothstep).
    static func sample(_ stops: [Stop], at t: Float, smooth: Bool) -> (Float, Float, Float, Float) {
        guard stops.count == 2 else { return stops[0].color }
        let p = stops[0].color, q = stops[1].color
        var u = sat((t - stops[0].location) / (stops[1].location - stops[0].location))
        if smooth { u = u * u * (3 - 2 * u) }
        let a = p.3 + (q.3 - p.3) * u, k = 1 / max(a, 1e-6)
        return ((p.0 * p.3 + (q.0 * q.3 - p.0 * p.3) * u) * k, (p.1 * p.3 + (q.1 * q.3 - p.1 * p.3) * u) * k,
                (p.2 * p.3 + (q.2 * q.3 - p.2 * p.3) * u) * k, a)
    }

    /// An SVG's gradient and translucency span the drawn shape. A bitmap keeps its full rect.
    static func rowBounds(_ a: [Float]) -> (top: Int, height: Int)? {
        var top = n, bottom = -1
        for y in 0..<n {
            let row = y * n
            for x in 0..<n where a[row + x] > 0 {
                top = min(top, y); bottom = y
                break
            }
        }
        return bottom < top ? nil : (top, bottom - top + 1)
    }

    /// Tinted takes a fill's luma in Display P3, but an image's in sRGB (actool 27.3).
    static func tinted(_ fill: IconComposerCompiler.Fill) -> IconComposerCompiler.Fill {
        func gray(_ color: IconComposerCompiler.IconColor) -> IconComposerCompiler.IconColor {
            let (r, g, b, a) = p3(color)
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            return IconComposerCompiler.IconColor(colorSpaceID: 2, components: [Double(y), Double(a)])
        }
        switch fill {
        case .solid(let c): return .solid(gray(c))
        case .automaticGradient(let c): return .automaticGradient(gray(c))
        case .gradient(let a, let b, let axis): return .gradient(gray(a), gray(b), axis)
        }
    }

    // MARK: resampling and placement

    static func keys(_ x: Float) -> Float {
        let x = abs(x), a: Float = -0.5
        if x < 1 { return (a + 2) * x * x * x - (a + 3) * x * x + 1 }
        if x < 2 { return a * x * x * x - 5 * a * x * x + 8 * a * x - 4 * a }
        return 0
    }

    /// Cubic (Keys a=-0.5) resampling weights: for each output index, 4 (index, weight) taps.
    static func taps(input: Int, output: Int) -> [(Int, [Float])] {
        (0..<output).map { o in
            let x = (Float(o) + 0.5) * Float(input) / Float(output) - 0.5
            let lo = Int(x.rounded(.down)) - 1
            var w = (0..<4).map { keys(Float(lo + $0) - x) }
            let s = w.reduce(0, +)
            w = w.map { $0 / s }
            return (lo, w)
        }
    }

    /// Source image (straight sRGB 8-bit) -> premultiplied planes resampled to `size`, placed
    /// on the canvas at `origin`.
    static func place(_ image: IconComposerCompiler.LoadedImage, size: (Int, Int), origin: (Int, Int),
                      mask: [UInt8]? = nil, tinted: Bool = false) -> Image {
        let pixels = tinted ? image.tintedPixels ?? image.pixels : image.pixels
        let sw = image.width, sh = image.height
        let dw = max(1, size.0), dh = max(1, size.1)
        var src = [[Float]](repeating: [Float](repeating: 0, count: sw * sh), count: 4)
        for i in 0..<(sw * sh) {
            let p = pixels[i]
            let a = Float(mask?[i] ?? p.a) / 255
            guard a > 0 else { continue }
            let c = (Float(p.r) / 255, Float(p.g) / 255, Float(p.b) / 255)
            src[0][i] = c.0 * a; src[1][i] = c.1 * a; src[2][i] = c.2 * a; src[3][i] = a
        }
        let tx = taps(input: sw, output: dw)
        let ty = taps(input: sh, output: dh)
        var out = Image()
        var row = [Float](repeating: 0, count: dh * sw)
        for ch in 0..<4 {
            for oy in 0..<dh {
                let (lo, wt) = ty[oy]
                for k in 0..<4 {
                    let sy = min(max(lo + k, 0), sh - 1), f = wt[k]
                    let base = sy * sw
                    if k == 0 {
                        for x in 0..<sw { row[oy * sw + x] = src[ch][base + x] * f }
                    } else {
                        for x in 0..<sw { row[oy * sw + x] += src[ch][base + x] * f }
                    }
                }
            }
            for oy in 0..<dh {
                let cy = origin.1 + oy
                guard cy >= 0, cy < n else { continue }
                for ox in 0..<dw {
                    let cx = origin.0 + ox
                    guard cx >= 0, cx < n else { continue }
                    let (lo, wt) = tx[ox]
                    var v: Float = 0
                    for k in 0..<4 { v += row[oy * sw + min(max(lo + k, 0), sw - 1)] * wt[k] }
                    switch ch {
                    case 0: out.r[cy * n + cx] = v
                    case 1: out.g[cy * n + cx] = v
                    case 2: out.b[cy * n + cx] = v
                    default: out.a[cy * n + cx] = v
                    }
                }
            }
        }
        return out
    }

    // MARK: compositing

    /// The overlap uses the blend function. Outside the backdrop, keep the
    /// source as drawn. The following source-over adds the uncovered backdrop.
    static func blend(_ src: inout Image, over dst: Image, mode: UInt32, opacity: Float) {
        guard opacity != 1 || mode != 0 else { return }
        // Mode numbers follow CGBlendMode. Icon Composer accepts these ten.
        func channel(_ s: Float, _ d: Float, _ a: Float) -> Float {
            switch mode {
            case 1: return s * d                                      // multiply
            case 2: return s + d * (a - s)                            // screen
            case 3: return d <= 0.5 ? 2 * s * d : a - 2 * (a - s) * (1 - d) // overlay
            case 4: return min(s, d * a)                              // darken
            case 5: return max(s, d * a)                              // lighten
            case 8: return d * (2 * s + d * (a - 2 * s))              // soft light
            case 9: return 2 * s <= a ? 2 * s * d : a - 2 * (a - s) * (1 - d) // hard light
            case 26: return s + a * (d - 1)                           // plus darker on opaque
            case 27: return s + a * d                                 // plus lighter on opaque
            default: return s
            }
        }
        for i in 0..<count where src.a[i] != 0 {
            let a = src.a[i], da = dst.a[i]
            func component(_ s: Float, _ d: Float) -> Float {
                if mode == 0 || da == 0 { return s * opacity }
                if da == 1 { return channel(s, d, a) * opacity }
                return (s * (1 - da) + channel(s, d / da, a) * da) * opacity
            }
            src.r[i] = component(src.r[i], dst.r[i])
            src.g[i] = component(src.g[i], dst.g[i])
            src.b[i] = component(src.b[i], dst.b[i])
            src.a[i] *= opacity
        }
    }

    static func over(_ dst: inout Image, _ src: Image, mask: [Float]? = nil) {
        for i in 0..<count {
            let m = mask?[i] ?? 1
            let sa = src.a[i] * m
            guard sa != 0 else { continue }
            let k = 1 - sa
            dst.r[i] = src.r[i] * m + dst.r[i] * k
            dst.g[i] = src.g[i] * m + dst.g[i] * k
            dst.b[i] = src.b[i] * m + dst.b[i] * k
            dst.a[i] = sa + dst.a[i] * k
        }
    }

    static func plusLighterWhite(_ dst: inout Image, _ v: [Float], alpha: Float) {
        for i in 0..<count where v[i] != 0 {
            let s = v[i] * alpha
            dst.r[i] += s; dst.g[i] += s; dst.b[i] += s
            dst.a[i] = min(1, dst.a[i] + s)
        }
    }

    static func plus(_ dst: inout Image, _ src: Image, alpha: Float, darker: Bool) {
        guard alpha > 0 else { return }
        for i in 0..<count where src.a[i] != 0 {
            let sa = src.a[i] * alpha, da = dst.a[i]
            let oa = min(1, sa + da)
            // Both plus modes add coverage. Plus-darker subtracts the excess
            // from each component, retaining negatives underneath translucent glass.
            let excess = darker ? (sa + da) - oa : 0
            dst.r[i] += src.r[i] * alpha - excess
            dst.g[i] += src.g[i] * alpha - excess
            dst.b[i] += src.b[i] * alpha - excess
            dst.a[i] = oa
        }
    }

    // MARK: blur

    /// Separable Gaussian (sigma = RenderBox blur radius), zero outside the canvas.
    static func gaussian(_ plane: [Float], sigma: Float) -> [Float] {
        let r = Int((4 * sigma).rounded(.up))
        var k = (-r...r).map { expf(-Float($0 * $0) / (2 * sigma * sigma)) }
        let s = k.reduce(0, +)
        k = k.map { $0 / s }
        var tmp = [Float](repeating: 0, count: count)
        var out = [Float](repeating: 0, count: count)
        for y in 0..<n {
            let base = y * n
            for x in 0..<n {
                let v = plane[base + x]
                guard v != 0 else { continue }
                let lo = max(0, x - r), hi = min(n - 1, x + r)
                for t in lo...hi { tmp[base + t] += v * k[t - x + r] }
            }
        }
        for y in 0..<n {
            let lo = max(0, y - r), hi = min(n - 1, y + r)
            for t in lo...hi {
                let f = k[t - y + r], src = y * n, dstBase = t * n
                for x in 0..<n { out[dstBase + x] += tmp[src + x] * f }
            }
        }
        return out
    }

    /// Three-pass box approximation of a Gaussian (backdrop material blur over smooth content).
    static func boxBlur(_ plane: [Float], sigma: Float) -> [Float] {
        // ponytail: 3 box passes approximate the radius-64 backdrop blur; exact Gaussian if a
        // textured backdrop ever shows the difference.
        let w = Int((sqrtf(12 * sigma * sigma / 3 + 1)).rounded(.down)) | 1
        let h = w / 2
        var cur = plane
        for _ in 0..<3 {
            var next = [Float](repeating: 0, count: count)
            for y in 0..<n {
                var acc: Float = 0
                let base = y * n
                for x in -h..<(n + h) {
                    if x + h < n, x + h >= 0 { acc += cur[base + x + h] }
                    if x >= 0, x < n { next[base + x] = acc / Float(w) }
                    if x - h >= 0, x - h < n { acc -= cur[base + x - h] }
                }
            }
            cur = next
            next = [Float](repeating: 0, count: count)
            for x in 0..<n {
                var acc: Float = 0
                for y in -h..<(n + h) {
                    if y + h < n, y + h >= 0 { acc += cur[(y + h) * n + x] }
                    if y >= 0, y < n { next[y * n + x] = acc / Float(w) }
                    if y - h >= 0, y - h < n { acc -= cur[(y - h) * n + x] }
                }
            }
            cur = next
        }
        return cur
    }

    // MARK: distance fields

    /// 1-D squared distance transform (Felzenszwalb & Huttenlocher).
    static func dt1(_ f: [Float]) -> [Float] {
        let m = f.count
        var d = [Float](repeating: 0, count: m), v = [Int](repeating: 0, count: m)
        var z = [Float](repeating: 0, count: m + 1)
        var k = 0
        z[0] = -.infinity; z[1] = .infinity
        for q in 1..<m {
            var s: Float
            repeat {
                let p = v[k]
                s = ((f[q] + Float(q * q)) - (f[p] + Float(p * p))) / Float(2 * q - 2 * p)
                if s <= z[k] { k -= 1 } else { break }
            } while k >= 0
            k += 1
            v[k] = q; z[k] = s; z[k + 1] = .infinity
        }
        k = 0
        for q in 0..<m {
            while z[k + 1] < Float(q) { k += 1 }
            let p = v[k]
            d[q] = Float((q - p) * (q - p)) + f[p]
        }
        return d
    }

    /// Euclidean distance from each pixel to the nearest pixel where `feature` is true.
    static func edt(_ feature: [Bool]) -> [Float] {
        let big: Float = 1e12
        var g = feature.map { $0 ? 0 : big }
        for x in 0..<n {
            let col = dt1((0..<n).map { g[$0 * n + x] })
            for y in 0..<n { g[y * n + x] = col[y] }
        }
        for y in 0..<n {
            let row = dt1(Array(g[(y * n)..<(y * n + n)]))
            for x in 0..<n { g[y * n + x] = row[x].squareRoot() }
        }
        return g
    }

    /// Signed distance (px, positive inside) and the outward unit normal.
    static func sdf(_ alpha: [Float]) -> (d: [Float], nx: [Float], ny: [Float]) {
        // IconRendering's SDFGeneration.clampThreshold. A faint shape
        // still has a glass edge, even where a gradient fades to clear.
        let inside = alpha.map { $0 >= 0.002 }
        let din = edt(inside.map { !$0 }), dout = edt(inside)
        var d = [Float](repeating: 0, count: count)
        for i in 0..<count { d[i] = inside[i] ? din[i] - 0.5 : -(dout[i] - 0.5) }
        var nx = [Float](repeating: 0, count: count), ny = nx
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                let gx = x == 0 ? d[i + 1] - d[i] : (x == n - 1 ? d[i] - d[i - 1] : (d[i + 1] - d[i - 1]) / 2)
                let gy = y == 0 ? d[i + n] - d[i] : (y == n - 1 ? d[i] - d[i - n] : (d[i + n] - d[i - n]) / 2)
                let m = max((gx * gx + gy * gy).squareRoot(), 1e-9)
                nx[i] = -gx / m; ny[i] = -gy / m
            }
        }
        return (d, nx, ny)
    }

    static func fwidth(_ v: [Float], _ i: Int, _ x: Int, _ y: Int) -> Float {
        let dx = x < n - 1 ? abs(v[i + 1] - v[i]) : 0
        let dy = y < n - 1 ? abs(v[i + n] - v[i]) : 0
        return dx + dy
    }

    static func sat(_ x: Float) -> Float { min(max(x, 0), 1) }

    // MARK: glass shaders (decoded from IconRendering's default.metallib)

    static func translucencyMask(_ d: [Float], translucency tr: Float, bounds: (Float, Float)) -> [Float] {
        let ob = (1 - tr, Float(1)), cb = (Float(0.61), 1 - 0.8 * tr), bw: Float = 25.8
        let t = d.map { sat($0 / bw) }
        var out = [Float](repeating: 1, count: count)
        for y in 0..<n {
            let s = sat((Float(y) + 0.5 - bounds.0) / bounds.1)
            let o1 = ob.1 + (ob.0 - ob.1) * s, o2 = cb.1 + (cb.0 - cb.1) * s
            for x in 0..<n {
                let i = y * n + x
                let o = min(max(o2 + (o1 - o2) * t[i], 0), 1)
                let sm = o * o * (3 - 2 * o)
                let fw = min(max(fwidth(t, i, x, y), 1.0 / 1024), 2) * 0.833
                let e = sat(t[i] / fw + 0.5)
                out[i] = 1 + (sm - 1) * e
            }
        }
        return out
    }

    static func glow(_ d: [Float], radius: Float = -42.38) -> [Float] {
        let u = d.map { -$0 / radius }
        var out = [Float](repeating: 0, count: count)
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                let g = expf(-0.5 * u[i] * u[i])
                let fw = min(max(fwidth(u, i, x, y), 1.0 / 1024), 2) * 0.833
                out[i] = sat(u[i] / fw + 0.5) * g
            }
        }
        return out
    }

    static func highlight(_ d: [Float], _ nx: [Float], _ ny: [Float], threshold: Float, bias: Float,
                          light: (Float, Float)) -> [Float] {
        let width: Float = 12, falloff: Float = 0.8
        let xv = d.map { $0 - 6 }
        var out = [Float](repeating: 0, count: count)
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                let xi = xv[i]
                guard xi > -2, xi < width + 2 else { continue }
                let fw = min(max(fwidth(xv, i, x, y), 1.0 / 1024), 2) * 0.833
                let a = sat((width - xi) / fw + 0.5) * sat(xi / fw + 0.5)
                let m = 1 - falloff * sat(xi / width)
                let nd = light.0 * nx[i] + light.1 * ny[i]
                let q = sat((nd - threshold) / max(1 - threshold, 1.0 / 1024))
                let den = max(1 + (1 - q) * bias, 1.0 / 1024)
                out[i] = m * a * q / den
            }
        }
        return out
    }

    // MARK: chiclet

    /// Signed distance to the continuous-corner rounded rect (r = 230.4) within 100 px of the
    /// canvas edge; +inf elsewhere (interior).
    static let chicletDistance: [Float] = {
        let r: Double = 230.4, s = Double(n)
        let k = [1.52866483, 1.08849323, 0.86840689, 0.63149883, 0.07491139, 0.37282401, 0.16905939]
        func P(_ a: Double, _ b: Double) -> (Double, Double) { (s - a * r, b * r) }
        func bez(_ p: [(Double, Double)]) -> [(Double, Double)] {
            (0..<16).map { j in
                let t = Double(j) / 16, u = 1 - t
                return (u * u * u * p[0].0 + 3 * u * u * t * p[1].0 + 3 * u * t * t * p[2].0 + t * t * t * p[3].0,
                        u * u * u * p[0].1 + 3 * u * u * t * p[1].1 + 3 * u * t * t * p[2].1 + t * t * t * p[3].1)
            }
        }
        let corner = bez([P(k[0], 0), P(k[1], 0), P(k[2], 0), P(k[3], k[4])])
            + bez([P(k[3], k[4]), P(k[5], k[6]), P(k[6], k[5]), P(k[4], k[3])])
            + bez([P(k[4], k[3]), (s, k[2] * r), (s, k[1] * r), (s, k[0] * r)])
        var poly: [(Double, Double)] = []
        for rot in 0..<4 {
            let th = Double(rot) * .pi / 2, c = s / 2
            for p in corner {
                let x = p.0 - c, y = p.1 - c
                poly.append((x * cos(th) - y * sin(th) + c, x * sin(th) + y * cos(th) + c))
            }
        }
        var out = [Float](repeating: .infinity, count: count)
        for py in 0..<n {
            for px in 0..<n {
                guard min(min(px, py), min(n - 1 - px, n - 1 - py)) < 100 else { continue }
                let qx = Double(px) + 0.5, qy = Double(py) + 0.5
                var best = Double.infinity, inside = false
                for i in 0..<poly.count {
                    let a = poly[i], b = poly[(i + 1) % poly.count]
                    if (a.1 > qy) != (b.1 > qy), qx < (b.0 - a.0) * (qy - a.1) / (b.1 - a.1) + a.0 { inside.toggle() }
                    let abx = b.0 - a.0, aby = b.1 - a.1
                    let t = max(0, min(1, ((qx - a.0) * abx + (qy - a.1) * aby) / max(abx * abx + aby * aby, 1e-12)))
                    let dx = qx - a.0 - t * abx, dy = qy - a.1 - t * aby
                    best = min(best, dx * dx + dy * dy)
                }
                out[py * n + px] = Float(inside ? best.squareRoot() : -best.squareRoot())
            }
        }
        return out
    }()


    /// Chiclet rim from icr9d `010-renderImage.xml`. The 44 px stroke is full on the outer
    /// half and fades to 0 at 22 px inside (Alt1 light diagonal). Conic draws carry alpha 0.6
    /// and 0.4. No residual table: the same stroke has to work on a custom background.
    static let rimField: (stroke: [Float], border: [Float], specA: [Float], specB: [Float]) = {
        let specA: [Float] = [1, 0.975586, 0.903809, 0.787109, 0.630371, 0.438965, 0.220703, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.220703, 0.438965, 0.630371, 0.787109, 0.903809, 0.975586, 1]
        let specB: [Float] = [1, 0.966797, 0.868164, 0.708008, 0.492676, 0.230225, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.230225, 0.492676, 0.708008, 0.868164, 0.966797, 1]
        func conic(_ stops: [Float], _ start: Float, _ x: Int, _ y: Int) -> Float {
            var u = (atan2f(Float(y) + 0.5 - 512, Float(x) + 0.5 - 512) - start) / (2 * .pi)
            u -= u.rounded(.down)
            let f = u * Float(stops.count - 1)
            let i = min(Int(f), stops.count - 2)
            let t = f - Float(i)
            return stops[i] * (1 - t) + stops[i + 1] * t
        }
        var stroke = [Float](repeating: 0, count: count)
        var border = stroke, a = stroke, b = stroke
        let d = chicletDistance
        let half: Float = 22
        for i in 0..<count {
            let dist = d[i]
            guard dist > -24, dist < 24 else { continue }
            let y = i / n, x = i - y * n
            let outer = sat(half + dist + 0.5)
            let inner: Float = dist <= 0 ? 1 : sat((half - dist) / half)
            let band = min(outer, inner)
            stroke[i] = band
            if band > 0 {
                a[i] = conic(specA, -2.35619, x, y) * band
                b[i] = conic(specB, 0.785398, x, y) * band
            }
            border[i] = sat((Float(8) / 3) / 2 - abs(dist) + 0.5)
        }
        return (stroke, border, a, b)
    }()

    /// The conic highlights (extended white 1.09961) sit over a white stroke.
    /// Away from the highlights, actool 27.3 takes black to 20 and mid-gray to 138 in light.
    static func applyRim(_ canvas: inout Image, uncovered: [Float], dark: Bool, background: IconComposerCompiler.Fill) {
        let rim = rimField
        let (a1, a2): (Float, Float) = dark ? (0.4, 0.25) : (0.6, 0.4)
        func white(_ color: IconComposerCompiler.IconColor) -> Bool {
            color.components.dropLast().allSatisfy { $0 == 1 }
        }
        let borderAlpha, borderColor: Float
        if dark {
            (borderAlpha, borderColor) = (0.15, 1)
        } else {
            switch background {
            case .solid where IconComposerCompiler.isDark(background):
                (borderAlpha, borderColor) = (0.15, 1)
            case .solid(let c), .automaticGradient(let c):
                (borderAlpha, borderColor) = (white(c) ? 0.12 : 0, 0)
            case .gradient(let a, let b, _):
                (borderAlpha, borderColor) = (white(a) || white(b) ? 0.12 : 0, 0)
            }
        }
        for i in 0..<count {
            if rim.stroke[i] > 0 {
                let a = rim.stroke[i] * (dark ? 0.05 : 0.08)
                canvas.r[i] += (1 - canvas.r[i]) * a
                canvas.g[i] += (1 - canvas.g[i]) * a
                canvas.b[i] += (1 - canvas.b[i]) * a
            }
            for spec in [rim.specA[i] * a1, rim.specB[i] * a2] where spec > 0 {
                let k = 1 - spec, src = 1.09961 * spec
                canvas.r[i] = src + canvas.r[i] * k
                canvas.g[i] = src + canvas.g[i] * k
                canvas.b[i] = src + canvas.b[i] * k
                canvas.a[i] = spec + canvas.a[i] * k
            }
            let bc = rim.border[i] * uncovered[i]
            if bc > 0 {
                let a = borderAlpha * bc, k = 1 - a, src = borderColor * a
                canvas.r[i] = src + canvas.r[i] * k
                canvas.g[i] = src + canvas.g[i] * k
                canvas.b[i] = src + canvas.b[i] * k
                canvas.a[i] = a + canvas.a[i] * k
            }
        }
    }


    // MARK: dithering

    // Measured from two flat gray backgrounds compiled with actool 27.3.
    // https://github.com/synistr/AssetKit/tree/302364bc6f4d/probe/compare#measuring-flat-icon-dithering
    private static let backgroundDither = PackageResources.Dither_dat.prefix(32 * 32 * 3).map {
        (Float($0) / 127.5 - 1) / 255
    }
    private static let outputDither = PackageResources.Dither_dat.dropFirst(32 * 32 * 3).map {
        (Float($0) + 0.5) / 256 - 0.5
    }

    // MARK: render

    static func render(model: IconComposerCompiler.IconModel, images: [String: IconComposerCompiler.LoadedImage],
                       appearance: Appearance?) -> [UInt8] {
        typealias C = IconComposerCompiler
        let tinted = appearance == .tinted
        var fillForRim = tinted ? nil : Optional(C.backgroundFill(model, appearance: appearance))
        if case .solid(let color)? = fillForRim, color.components.last == 0 {
            // A clear background renders as a fixed gray gradient in light and
            // as system-dark in dark (actool 27.0 flat images, iOS and macOS).
            fillForRim = appearance == .dark ? C.presetFill("system-dark")
                : .gradient(C.IconColor(colorSpaceID: 2, components: [0.886, 1]),
                            C.IconColor(colorSpaceID: 2, components: [0.753, 1]))
        }
        var canvas = Image(fill: 0, 0, 0, 1)
        // The 32 px RGB pattern belongs to the background, including tinted black.
        // An opaque layer hides it and a translucent layer lets it through.
        let opaque = fillForRim.map { fill in
            stops(fill).map { (color: ($0.color.0, $0.color.1, $0.color.2, Float(1)), location: $0.location) }
        }
        for y in 0..<n {
            let t = (Float(y) + 0.5 - 102.4) / 819.2
            let c = opaque.map { sample($0, at: t, smooth: false) } ?? (0, 0, 0, 1)
            for x in 0..<n {
                let i = y * n + x, j = ((y % 32) * 32 + x % 32) * 3
                canvas.r[i] = c.0 + backgroundDither[j]
                canvas.g[i] = c.1 + backgroundDither[j + 1]
                canvas.b[i] = c.2 + backgroundDither[j + 2]
            }
        }
        // system-light records 0.04/0.2. Custom light and dark record 0.08/0.3 (icr-alt1/010).
        let systemLight = fillForRim == C.presetFill("system-light")
        let glassAlphas: (Float, Float, Float) = systemLight ? (0.03, 0.04, 0.2) : (0.03, 0.08, 0.3)
        var covered = [Float](repeating: 1, count: count)
        for group in model.groups.reversed() {
            let groupOpacity = group.opacity(appearance)
            guard groupOpacity > 0 else { continue }
            var content = Image()
            var glassImage = Image()
            var minY = Int.max, maxY = Int.min
            var glass = false
            for layer in group.layers.reversed() {
                let imageName = layer.imageName(appearance)
                guard let image = images[imageName] else { continue }
                let rect = C.placedRect(image: image, layer: layer, group: group)
                let (ox, oy, pw, ph) = (rect.ox, rect.oy, rect.w, rect.h)
                let inherited = appearance == .dark
                    ? C.automaticDarkFill(model, layer: layer, lightShape: image.lightShape) : nil
                var placed = place(image, size: (pw, ph), origin: (ox, oy),
                                   mask: inherited == nil ? nil : image.darkMask, tinted: tinted)
                let fill = inherited ?? C.resolveFill(layer.fills, appearance: appearance)
                if inherited != nil {
                    let peak = placed.a.max() ?? 0
                    if peak > 0.05 {
                        for i in 0..<count where placed.a[i] > 0 { placed.a[i] = min(1, placed.a[i] / peak) }
                    }
                }
                let rows = imageName.lowercased().hasSuffix(".svg") ? rowBounds(placed.a) : (top: oy, height: ph)
                guard let rows else { continue }
                minY = min(minY, rows.top)
                maxY = max(maxY, rows.top + rows.height)
                if var fill {
                    if tinted { fill = GlassRender.tinted(fill) }
                    let fillStops = stops(fill)
                    for y in 0..<n {
                        let c = sample(fillStops, at: (Float(y - rows.top) + 0.5) / Float(rows.height), smooth: true)
                        for x in 0..<n {
                            let i = y * n + x
                            let a = placed.a[i] * c.3
                            placed.r[i] = c.0 * a; placed.g[i] = c.1 * a; placed.b[i] = c.2 * a; placed.a[i] = a
                        }
                    }
                }
                let opacity = C.resolveOpacity(layer.opacities, appearance: appearance)
                if opacity != 1 {
                    for i in 0..<count {
                        placed.r[i] *= opacity; placed.g[i] *= opacity
                        placed.b[i] *= opacity; placed.a[i] *= opacity
                    }
                }
                if tinted, fill == nil {
                    for i in 0..<count where placed.a[i] > 0 {
                        let v = 0.2126 * placed.r[i] + 0.7152 * placed.g[i] + 0.0722 * placed.b[i]
                        placed.r[i] = v; placed.g[i] = v; placed.b[i] = v
                    }
                }
                let mode = C.blendModeWord(C.specializedValue(layer.blends, appearance: appearance))
                let hasGlass = layer.glass(appearance)
                if mode == 26 || mode == 27 {
                    plus(&content, placed, alpha: 1, darker: mode == 26)
                    if hasGlass { plus(&glassImage, placed, alpha: 1, darker: mode == 26) }
                } else {
                    blend(&placed, over: content, mode: mode, opacity: 1)
                    over(&content, placed)
                    if hasGlass { over(&glassImage, placed) }
                }
                glass = glass || hasGlass
            }
            guard minY < maxY else { continue }
            let bounds = (Float(minY), Float(maxY - minY))
            // No shadow in the icon still draws neutral black plus-darker at 0.05.
            // Explicit layer-color keeps opacity * 0.5. Neutral stays black at opacity * 0.1.
            let shadowSpec = C.resolveShadow(group.shadows, appearance: appearance)
            let colored = !tinted && shadowSpec.kind == "layer-color"
            let opacity = shadowSpec.style == 0 ? 0 : shadowSpec.opacity * groupOpacity
            var shadow = Image()
            for y in 16..<n {
                for x in 16..<n {
                    let s = (y - 16) * n + (x - 16), d = y * n + x
                    shadow.a[d] = content.a[s]
                    if colored { shadow.r[d] = content.r[s]; shadow.g[d] = content.g[s]; shadow.b[d] = content.b[s] }
                }
            }
            shadow.a = gaussian(shadow.a, sigma: 22.4)
            if colored {
                shadow.r = gaussian(shadow.r, sigma: 22.4)
                shadow.g = gaussian(shadow.g, sigma: 22.4)
                shadow.b = gaussian(shadow.b, sigma: 22.4)
            }
            let alpha: Float = colored ? opacity * 0.5 : opacity * 0.1
            plus(&canvas, shadow, alpha: alpha, darker: true)
            let shape = sdf(content.a)
            if C.resolveBlur(group.blurs, appearance: appearance) > 0 {
                let r = boxBlur(canvas.r, sigma: 64), g = boxBlur(canvas.g, sigma: 64), b = boxBlur(canvas.b, sigma: 64)
                for i in 0..<count where shape.d[i] >= 0 { canvas.r[i] = r[i]; canvas.g[i] = g[i]; canvas.b[i] = b[i] }
            }
            blend(&content, over: canvas, mode: group.blendMode(appearance), opacity: groupOpacity)
            let tr = C.resolveTranslucency(group.translucency, appearance: appearance)
            let mask = glass && tr > 0 ? translucencyMask(shape.d, translucency: tr, bounds: bounds) : nil
            over(&canvas, content, mask: mask)
            if glass {
                let field = sdf(glassImage.a)
                plusLighterWhite(&canvas, glow(field.d), alpha: glassAlphas.0 * groupOpacity)
                if group.specular(appearance) {
                    plusLighterWhite(&canvas, highlight(field.d, field.nx, field.ny, threshold: -1.01, bias: -1, light: (1, 0)),
                                     alpha: glassAlphas.1 * groupOpacity)
                    plusLighterWhite(&canvas, highlight(field.d, field.nx, field.ny, threshold: -0.309017, bias: 0,
                                                        light: (-0.707107, -0.707107)), alpha: glassAlphas.2 * groupOpacity)
                }
            }
            for i in 0..<count { covered[i] *= 1 - min(1, content.a[i]) }
        }
        if let fillForRim {
            applyRim(&canvas, uncovered: covered, dark: appearance == .dark, background: fillForRim)
        }
        var out = [UInt8](repeating: 255, count: count * 4)
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                let a = max(canvas.a[i], 1e-6)
                let c = (canvas.r[i] / a, canvas.g[i] / a, canvas.b[i] / a)
                // The final 127 px rounding threshold is shared by all three channels.
                let bias = outputDither[(y % 127) * 127 + x % 127]
                func q(_ v: Float) -> UInt8 {
                    guard v > 0 else { return 0 }
                    if v >= 1 { return 255 }
                    let index = Int(Float16(v).bitPattern >> 3)
                    return UInt8((outputBytes[index] + bias).rounded())
                }
                out[i * 4] = q(c.2); out[i * 4 + 1] = q(c.1); out[i * 4 + 2] = q(c.0)
            }
        }
        return out
    }
}

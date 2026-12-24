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
        init(fill r: Float = 0, _ g: Float = 0, _ b: Float = 0, _ a: Float = 0, count: Int = GlassRender.count) {
            self.r = [Float](repeating: r, count: count)
            self.g = [Float](repeating: g, count: count)
            self.b = [Float](repeating: b, count: count)
            self.a = [Float](repeating: a, count: count)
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

    typealias Stop = (color: (Float, Float, Float, Float), location: Float)

    /// A fill's stops in the working space. An automatic gradient is RenderBox's
    /// `RBColorMakeGradient` (actool 27.3): the color's luma picks how far a second stop moves
    /// toward white, lighter at the top with the color at 0.7, or for a light color darker at
    /// the bottom with the color at 0.3; both first gain 20% saturation.
    static func stops(_ fill: IconComposerCompiler.Fill, monochrome: Bool = false) -> [Stop] {
        func stop(_ r: Float, _ g: Float, _ b: Float, _ a: Float) -> (Float, Float, Float, Float) {
            var channels = IconColorPipeline.RGB(r, g, b)
            if monochrome {
                channels = .init(repeating: 0.2126 * r + 0.7152 * g + 0.0722 * b)
            }
            let c = IconColorPipeline.working(channels)
            return (c.x, c.y, c.z, a)
        }
        func colorStop(_ color: IconComposerCompiler.IconColor) -> (Float, Float, Float, Float) {
            let (r, g, b, a) = p3(color)
            return stop(r, g, b, a)
        }
        switch fill {
        case .solid(let c): return [(colorStop(c), Float(0))]
        case .gradient(let a, let b, _): return [(colorStop(a), Float(0)), (colorStop(b), Float(1))]
        case .automaticGradient(let color):
            // The automatic shade is computed after conversion to Display P3
            // but before rounding the two colors to the display list's halves.
            let (r, g, b, alpha) = p3(color)
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let k: Float = y <= 0.25 ? 0.2 : y <= 0.5 ? 0.25 : y <= 0.75 ? 0.3 : -0.1
            func shade(_ v: Float) -> Float {
                let m = v + (v - y) * 0.2
                return sat(k < 0 ? m * (1 + k) : m + (1 - m) * k)
            }
            // Clip each shade before computing its monochrome value.
            let lit = stop(shade(r), shade(g), shade(b), alpha)
            let base = stop(r, g, b, alpha)
            return y <= 0.75 ? [(lit, Float(0)), (base, Float(0.7))] : [(base, Float(0.3)), (lit, Float(1))]
        }
    }

    /// The premultiplied mix of the stops at `t`; layers ease each segment (smoothstep).
    static func sample(_ stops: [Stop], at t: Float, smooth: Bool,
                       projected: Bool = false) -> (Float, Float, Float, Float) {
        guard stops.count == 2 else { return stops[0].color }
        let p = stops[0].color, q = stops[1].color
        typealias Color = IconColorPipeline
        let length = stops[1].location - stops[0].location
        let scale = Color.half(1 / length)
        let bias = Color.half(-stops[0].location / length)
        if !smooth {
            // The cover gradient spans 10% ... 90% of the canvas. On the 1024 px
            // target its interior samples land just below the exact half boundary.
            guard t > 0 else { return p }
            guard t < 1 else { return q }
            let x = Color.gradientPosition(t)
            let u = sat(Color.halfFMA(x, scale, bias))
            func mix(_ a: Float, _ b: Float) -> Float {
                IconColorPipeline.mix(a, b, u)
            }
            return (mix(p.0, q.0), mix(p.1, q.1), mix(p.2, q.2), 1)
        }
        // Smooth layer fills store a cubic per premultiplied component. The
        // two high coefficients are rounded before evaluating the polynomial.
        let u = sat(Color.halfFMA(Color.gradientPosition(t, exactScale: projected), scale, bias))
        func cubic(_ a: Float, _ b: Float) -> Float {
            let c = Color.halfFMA(u, Color.half(2 * (a - b)), Color.half(3 * (b - a)))
            return Color.halfFMA(u, Color.half(u * c), a)
        }
        let alpha = cubic(p.3, q.3)
        guard alpha > 0 else { return (0, 0, 0, 0) }
        func channel(_ a: Float, _ b: Float) -> Float {
            cubic(Color.half(a * p.3), Color.half(b * q.3)) / alpha
        }
        return (channel(p.0, q.0), channel(p.1, q.1), channel(p.2, q.2), alpha)
    }

    /// An SVG's gradient and translucency span the drawn shape. A bitmap keeps its full rect.
    static func rowBounds(_ a: [Float]) -> (left: Int, top: Int, height: Int)? {
        var left = n, top = n, bottom = -1
        for y in 0..<n {
            let row = y * n
            for x in 0..<n where a[row + x] > 0 {
                left = min(left, x); top = min(top, y); bottom = y
                break
            }
        }
        return bottom < top ? nil : (left, top, bottom - top + 1)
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

    static func sat(_ x: Float) -> Float { min(max(x, 0), 1) }

    // MARK: render

    struct Output {
        let bgra: [UInt8]
        let gray16: [UInt8]?
    }

    static func render(model: IconComposerCompiler.IconModel, images: [String: IconComposerCompiler.LoadedImage],
                       appearance: Appearance?) -> Output {
        var distances = IconDistance.Cache()
        return render(model: model, images: images, appearance: appearance, distances: &distances)
    }

    static func render(model: IconComposerCompiler.IconModel, images: [String: IconComposerCompiler.LoadedImage],
                       appearance: Appearance?, distances: inout IconDistance.Cache) -> Output {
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
        let noise = IconColorPipeline.noise
        // A backdrop read adds a one-pixel border to the working target.
        let inset = model.groups.contains { group in
            C.resolveBlur(group.blurs, appearance: appearance) > 0 && group.opacity(appearance) > 0
                && group.layers.contains { $0.glass(appearance) && images[$0.imageName(appearance)] != nil }
        } ? 1 : 0
        for y in 0..<n {
            let t = (Float(y) + 0.5) * (1.25 / Float(n)) - 0.125
            let c = opaque.map { sample($0, at: t, smooth: false) } ?? (0, 0, 0, 1)
            for x in 0..<n {
                let i = y * n + x, j = (((y + inset) % 32) * 32 + (x + inset) % 32) * 3
                canvas.r[i] = IconColorPipeline.half(c.0 + noise[j])
                canvas.g[i] = IconColorPipeline.half(c.1 + noise[j + 1])
                canvas.b[i] = IconColorPipeline.half(c.2 + noise[j + 2])
            }
        }
        let contrast = fillForRim.map(IconRim.contrast)
        var covered = [Float](repeating: 1, count: count)
        for group in model.groups.reversed() {
            let groupOpacity = group.opacity(appearance)
            guard groupOpacity > 0 else { continue }
            let spec = C.resolveShadow(group.shadows, appearance: appearance)
            let extraPass = group.layers.contains { layer in
                guard let image = images[layer.imageName(appearance)], let drawing = image.drawing else { return false }
                let inherited = appearance == .dark && C.automaticDarkFill(model, layer: layer, lightShape: image.lightShape) != nil
                return drawing.needsOffscreenPaint(replacingFill: inherited || C.resolveFill(layer.fills, appearance: appearance) != nil)
            }
            var shadow = IconShadow(colored: !tinted && spec.kind == "layer-color",
                                    opacity: spec.style == 0 ? 0 : spec.opacity * groupOpacity, extraPass: extraPass,
                                    layerOpacity: group.layers.count == 1 ? C.resolveOpacity(group.layers[0].opacities, appearance: appearance) : 1)
            // An out-of-gamut SVG solid promotes the group's monochrome
            // surface to extended gray. That surface stays in half precision.
            let extended = tinted && group.layers.contains {
                images[$0.imageName(appearance)]?.drawing?.needsExtendedColor == true
            }
            let surface: IconBlend.Surface = tinted && !extended ? .tinted : .color
            var content = Image()
            var glassMask: [Float]?
            var minX = Float.infinity, maxX = -Float.infinity
            var minY = Float.infinity, maxY = -Float.infinity
            for layer in group.layers.reversed() {
                let imageName = layer.imageName(appearance)
                guard let image = images[imageName] else { continue }
                let rect = C.placedRect(image: image, layer: layer, group: group)
                let (ox, oy, pw, ph) = (rect.ox, rect.oy, rect.w, rect.h)
                let inherited = appearance == .dark
                    ? C.automaticDarkFill(model, layer: layer, lightShape: image.lightShape) : nil
                let hasGlass = layer.glass(appearance)
                var silhouette = hasGlass ? glassMask ?? [Float](repeating: 0, count: count) : nil
                if hasGlass { glassMask = nil }
                var placed: Image
                if let drawing = image.drawing {
                    placed = drawing.draw(size: (pw, ph), origin: (ox, oy), replacingFill: inherited != nil,
                                          tinted: tinted, silhouette: &silhouette)
                } else {
                    placed = place(image, size: (pw, ph), origin: (ox, oy),
                                   mask: inherited == nil ? nil : image.darkMask, tinted: tinted)
                    if hasGlass {
                        if imageName.lowercased().hasSuffix(".svg") {
                            for i in 0..<count where placed.a[i] >= 0.002 { silhouette?[i] = 1 }
                        } else {
                            IconDistance.addBitmap(placed.a, to: &silhouette!)
                        }
                    }
                }
                if hasGlass { glassMask = silhouette }
                let fill = inherited ?? C.resolveFill(layer.fills, appearance: appearance)
                if inherited != nil {
                    let peak = placed.a.max() ?? 0
                    if peak > 0.05 {
                        for i in 0..<count where placed.a[i] > 0 { placed.a[i] = min(1, placed.a[i] / peak) }
                    }
                }
                let rows = imageName.lowercased().hasSuffix(".svg")
                    ? rowBounds(placed.a) ?? silhouette.flatMap(rowBounds) : (left: ox, top: oy, height: ph)
                guard let rows else { continue }
                let area = image.drawing?.extent(size: (pw, ph), origin: (ox, oy))
                minX = min(minX, area?.x ?? Float(ox))
                maxX = max(maxX, area?.z ?? Float(ox + pw))
                minY = min(minY, area?.y ?? Float(rows.top))
                maxY = max(maxY, area?.w ?? Float(rows.top + rows.height))
                let layerStops = fill.map { stops($0, monochrome: tinted) }
                if let fillStops = layerStops {
                    let projection = fillStops.count > 1 ? image.drawing?.layerGradient(
                        size: (pw, ph), origin: (ox, oy), viewport: SIMD2(rows.left, rows.top)) : nil
                    for y in 0..<n {
                        let row = sample(fillStops, at: (Float(y - rows.top) + 0.5) / Float(rows.height), smooth: true)
                        for x in 0..<n {
                            let i = y * n + x
                            guard placed.a[i] > 0 else { continue }
                            let c = projection?.sample(x, y).map {
                                sample(fillStops, at: $0.center.z, smooth: true, projected: true)
                            } ?? row
                            let a = placed.a[i] * c.3
                            if fillStops.count > 1 {
                                let j = (((y - rows.top) & 31) * 32 + ((x - rows.left) & 31)) * 3
                                let cover = placed.a[i]
                                func channel(_ value: Float, _ dither: Float) -> Float {
                                    IconColorPipeline.halfFMA(c.3, dither, value * c.3) * cover
                                }
                                placed.r[i] = channel(c.0, noise[j])
                                placed.g[i] = channel(c.1, noise[j + 1])
                                placed.b[i] = channel(c.2, noise[j + 2])
                            } else {
                                placed.r[i] = c.0 * a
                                placed.g[i] = c.1 * a
                                placed.b[i] = c.2 * a
                            }
                            placed.a[i] = a
                        }
                    }
                }
                let opacity = C.resolveOpacity(layer.opacities, appearance: appearance)
                if tinted, fill == nil, image.drawing == nil {
                    for i in 0..<count where placed.a[i] > 0 {
                        let v = IconBlend.luma(IconColorPipeline.half(placed.r[i]), IconColorPipeline.half(placed.g[i]),
                                               IconColorPipeline.half(placed.b[i]))
                        placed.r[i] = v
                        placed.g[i] = v
                        placed.b[i] = v
                    }
                }
                let mode = C.blendModeWord(C.specializedValue(layer.blends, appearance: appearance))
                shadow?.add(image.drawing, placed: placed, size: (pw, ph), origin: (ox, oy), extent: area,
                            rows: (rows.top, rows.height),
                            fill: layerStops, inherited: inherited != nil, mode: mode, opacity: opacity)
                IconBlend.draw(placed, on: &content, mode: mode, surface: surface, opacity: opacity)
            }
            guard minY < maxY else { continue }
            if tinted { IconBlend.resolveTint(&content, extended: extended) }
            let bounds = (minY, maxY - minY)
            shadow?.draw(on: &canvas)
            let tr = C.resolveTranslucency(group.translucency, appearance: appearance)
            let field = glassMask.map { distances.field($0) }
            let blur = C.resolveBlur(group.blurs, appearance: appearance)
            if let field, blur > 0 {
                let backdrop = IconBackdrop(radius: 64 * min(blur, 1), low: SIMD2(minX, minY),
                                            high: SIMD2(maxX, maxY))
                backdrop.apply(to: &canvas, field: field)
            }
            let mask = tr > 0 ? field?.translucency(tr, bounds: bounds) : nil
            IconBlend.draw(content, on: &canvas, mode: group.blendMode(appearance), surface: .canvas,
                           opacity: groupOpacity, mask: mask)
            field?.illuminate(&canvas, specular: group.specular(appearance), brightBackground: contrast == .bright,
                              opacity: groupOpacity, inset: inset)
            let opacityForClip = IconColorPipeline.half(groupOpacity)
            for i in 0..<count where content.a[i] != 0 {
                let k = IconColorPipeline.halfFMA(-content.a[i], opacityForClip, 1)
                covered[i] = IconColorPipeline.half(covered[i] * k)
            }
        }
        if let contrast {
            IconRim.apply(to: &canvas, uncovered: covered, dark: appearance == .dark,
                          contrast: contrast, inset: inset)
        }
        var out = [UInt8](repeating: 255, count: count * 4)
        var converter = IconColorPipeline.Converter()
        let bias = IconColorPipeline.bias
        var monochrome = tinted
        func color(_ i: Int) -> SIMD3<Float> {
            let a = max(canvas.a[i], 1e-6)
            return SIMD3(canvas.r[i] / a, canvas.g[i] / a, canvas.b[i] / a)
        }
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                let rgb = converter.convert(color(i))
                // CoreUI checks for color on the undithered 8-bit image.
                if monochrome {
                    let g = (Int(rgb.y) + 128) / 257
                    monochrome = (Int(rgb.x) + 128) / 257 == g && (Int(rgb.z) + 128) / 257 == g
                }
                let d = Int(bias[(y % 127) * 127 + x % 127])
                out[i * 4] = UInt8((Int(rgb.z) + d) / 257)
                out[i * 4 + 1] = UInt8((Int(rgb.y) + d) / 257)
                out[i * 4 + 2] = UInt8((Int(rgb.x) + d) / 257)
            }
        }
        guard monochrome else { return Output(bgra: out, gray16: nil) }
        var extended = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count {
            let j = i * 4
            out[j] = out[j + 1]
            out[j + 2] = out[j + 1]
            let gray = IconColorPipeline.extendedGray(color(i))
            extended[j] = UInt8(truncatingIfNeeded: gray)
            extended[j + 1] = UInt8(gray >> 8)
            extended[j + 3] = 0x3c // opaque (half 1.0)
        }
        return Output(bgra: out, gray16: extended)
    }
}

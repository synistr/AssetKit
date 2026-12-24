import Foundation

extension SVGPaints.Drawing {
    private typealias Color = IconColorPipeline
    private typealias Pixel = IconBlend.Pixel

    // Discard when sampling a clip mask, after the mask surface is resolved.
    private static let maskThreshold: Float = 0.001

    var needsExtendedColor: Bool {
        func extended(_ element: Element) -> Bool {
            switch element {
            case .group(let children, _), .masked(let children, _, _):
                return children.contains(where: extended)
            case .shape(let shape):
                guard case .solid(let c) = shape.paint else { return false }
                return c.x < 0 || c.x > 1 || c.y < 0 || c.y > 1 || c.z < 0 || c.z > 1
            }
        }
        return elements.contains(where: extended)
    }

    func needsOffscreenPaint(replacingFill: Bool) -> Bool {
        func requiresSurface(_ element: Element) -> Bool {
            switch element {
            case .group(let children, _): return children.contains(where: requiresSurface)
            case .masked: return true
            case .shape(let shape):
                if case .pattern = shape.paint { return !replacingFill }
                return false
            }
        }
        return elements.contains(where: requiresSurface)
    }

    private struct Ramp {
        let start: SIMD2<Float>
        let axis: SIMD2<Float>
        let radial: Bool
        let positions: [Float]?
        let stops: [(offset: Float, color: Pixel)]

        init(_ gradient: Gradient, frame: SIMD4<Float>, scale: Float, origin: SIMD2<Float>,
             viewport: SIMD2<Int>, limit: Int, tinted: Bool) {
            start = gradient.start * scale + origin
            radial = gradient.radial
            let vector = gradient.end - gradient.start
            let direction = IconShaderMath.gradientAxis(vector / gradient.units)
            axis = radial ? .one / (vector * scale) : direction / (gradient.units * scale)
            let k = direction.x == 0 ? 1 : 0
            let length = frame[2 + k] * scale, breadth = frame[3 - k] * scale
            let offset = frame[k] * scale + origin[k] - Float(viewport[k])
            if !radial, direction[k] != 0, direction[1 - k] == 0, length > 0, breadth > 0,
               length == length.rounded(), breadth == breadth.rounded(), offset == offset.rounded() {
                let factor = Double(direction[k]) / Double(gradient.units[k])
                let half = Double(frame[2 + k]) * 0.5
                let center = Float((Double(frame[k]) + half - Double(gradient.start[k])) * factor)
                let delta = Float(half * factor)
                positions = IconProjection.axis(center - delta, center + delta, length: length,
                                                breadth: breadth, origin: offset, count: limit)
            } else {
                positions = nil
            }
            stops = gradient.stops.map { stop in
                let c = stop.linear
                let linear: Color.RGB
                if tinted {
                    let y = IconBlend.luma(Color.half(c.x), Color.half(c.y), Color.half(c.z))
                    linear = .init(repeating: y)
                } else {
                    linear = c
                }
                let rgb = Color.gamma(linear)
                let a = Color.half(stop.alpha)
                return (stop.offset, Pixel(Color.half(rgb.x * a), Color.half(rgb.y * a), Color.half(rgb.z * a), a))
            }
        }

        func interpolate(_ t: Float) -> Pixel {
            if t < stops[0].offset { return stops[0].color }
            for i in 1..<stops.count where t < stops[i].offset {
                let a = stops[i - 1], b = stops[i]
                let u = Color.half((t - a.offset) / (b.offset - a.offset))
                func mix(_ x: Float, _ y: Float) -> Float {
                    Color.mix(x, y, u)
                }
                return Pixel(mix(a.color.x, b.color.x), mix(a.color.y, b.color.y),
                             mix(a.color.z, b.color.z), mix(a.color.w, b.color.w))
            }
            return stops[stops.count - 1].color
        }

        func sample(x: Int, y: Int, origin: SIMD2<Int>) -> Pixel {
            let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
            let d = p - start
            let i = axis.x == 0 ? y - origin.y : x - origin.x
            let t: Float
            if radial {
                // A radial ramp computes distance in the fragment shader.
                // Its half conversion rounds to nearest after scaling.
                let q = axis.x == axis.y ? d : d * axis
                let r = IconShaderMath.radialDistance(q.x, q.y, radius: 0)
                t = Color.half(axis.x == axis.y ? r * axis.x : r)
            } else if let positions, positions.indices.contains(i) {
                t = Color.gradientPosition(positions[i], exactScale: true)
            } else {
                t = Color.gradientPosition(axis == .zero ? 1 : (d * axis).sum(), exactScale: true)
            }
            let c = interpolate(t)
            let j = (((y - origin.y) & 31) * 32 + ((x - origin.x) & 31)) * 3
            let noise = Color.noise
            return Pixel(Color.halfFMA(c.w, noise[j], c.x), Color.halfFMA(c.w, noise[j + 1], c.y),
                         Color.halfFMA(c.w, noise[j + 2], c.z), c.w)
        }
    }

    private static func sample(_ bitmap: Bitmap, u: Float, v: Float, tinted: Bool) -> Pixel {
        let x = GlassRender.sat(u) * Float(bitmap.width) - 0.5
        let y = GlassRender.sat(v) * Float(bitmap.height) - 0.5
        let left = Int(floor(x)), top = Int(floor(y))
        func read(_ i: Int, _ j: Int) -> Pixel {
            let x = min(bitmap.width - 1, max(0, i)), y = min(bitmap.height - 1, max(0, j))
            let c = bitmap.pixels[y * bitmap.width + x]
            let a = Float(c.a) / 255
            return Pixel(Float(c.r) * a, Float(c.g) * a, Float(c.b) * a, Float(c.a))
        }
        let a = ((x - Float(left)) * 256).rounded() / 256
        let b = ((y - Float(top)) * 256).rounded() / 256
        let ab = a * b
        let upper = read(left, top) * (1 - a - b + ab) + read(left + 1, top) * (a - ab)
        let lower = read(left, top + 1) * (b - ab) + read(left + 1, top + 1) * ab
        let sum = upper + lower
        let p = Pixel(IconFilter.unormSample(sum.x), IconFilter.unormSample(sum.y),
                      IconFilter.unormSample(sum.z), IconFilter.unormSample(sum.w)) * bitmap.opacity
        if tinted {
            let gray = IconBlend.luma(p.x, p.y, p.z)
            return Pixel(gray, gray, gray, Color.half(p.w))
        }
        return Pixel(Color.half(p.x), Color.half(p.y), Color.half(p.z), Color.half(p.w))
    }

    /// A shape's signed distance is normalized by its padded extent. Derivatives
    /// are taken across the matching horizontal and vertical pairs of a 2×2 quad.
    private struct Circle {
        let projection: IconProjection
        let radius: Float
        let halfWidth: Float
        let mask: Bool
        let strokeOpacity: Float

        init(center: SIMD2<Float>, radius: Float, stroke: Float, start: SIMD2<Int>, limit: Int, mask: Bool,
             gradientHeight: Float? = nil, scale: Float = 1) {
            let extent = ceilf(center.x + radius) - floorf(center.x - radius)
            // The stroke is expanded in local coordinates. Its padding
            // includes one device pixel even on a reduced shadow surface.
            let pixel = IconShaderMath.primitiveInverse(scale)
            let pad = stroke * 0.5 / scale + pixel
            let localRadius = radius / scale
            let size = mask ? (radius + extent) * 2 : localRadius * 2 + 2 * pad
            let inverse = IconShaderMath.primitiveInverse(size)
            let width = stroke > 0 ? max(pixel * 0.5, stroke * 0.5 / scale) : 0
            strokeOpacity = stroke > 0 && stroke < 1 ? Color.half(stroke) : 1
            // Small primitives use a single quad. Larger ones draw the
            // curved boundary as a strip around the solid interior.
            let strip = !mask && 4 * radius * localRadius > 4096
            let edge = max(0, localRadius - width) * 0.29289323 + pad
            let inset: Float = strip && edge < localRadius ? (edge + pad) * (1 / size) : 0
            let aspect = size * inverse
            self.mask = mask
            self.radius = localRadius * inverse
            halfWidth = width * inverse
            if mask && limit == GlassRender.n {
                let high = (center + radius).rounded(.up).clamped(lowerBound: .zero, upperBound: .init(repeating: Float(limit)))
                let low = (center - radius).rounded(.down).clamped(lowerBound: .zero, upperBound: .init(repeating: Float(limit)))
                let bounds = high - low
                projection = IconProjection(maskCenter: center, side: size, aspect: aspect, origin: start,
                                            extent: SIMD2<Int>(bounds) &+ SIMD2(repeating: 2))
            } else {
                let stripInset = SIMD2(inset * IconShaderMath.reciprocal(aspect), inset)
                projection = IconProjection(center: center, size: .init(repeating: size * scale),
                                            inset: stripInset, origin: start, limit: limit,
                                            aspect: aspect, gradientHeight: gradientHeight)
            }
        }

        func coverage(_ x: Int, _ y: Int) -> Float? {
            guard let quad = projection.sample(x, y) else { return nil }
            func distance(_ v: SIMD4<Float>) -> Float {
                let d = IconShaderMath.radialDistance(v.x, v.y, radius: radius)
                return halfWidth > 0 ? abs(d) - halfWidth : d
            }
            let value = SVGPaints.Drawing.smoothProduct(distance(quad.center), distance(quad.horizontal),
                                                       distance(quad.vertical), opacity: strokeOpacity)
            return mask && Color.half(value) < SVGPaints.Drawing.maskThreshold ? 0 : value
        }
    }

    // A direct primitive carries the layer's gradient through the same
    // triangles as its outline. Even an axial gradient can vary across a row
    // where the interpolated coordinate is exactly on a half-float boundary.
    func layerGradient(size: (Int, Int), origin: (Int, Int), viewport: SIMD2<Int>) -> IconProjection? {
        guard elements.count == 1, case .shape(let shape) = elements[0], shape.ellipse,
              shape.frame.z == shape.frame.w else { return nil }
        let (scale, dx, dy) = transform(size: size, origin: origin)
        let r = shape.frame.z * scale * 0.5
        let stroke = shape.strokeWidth * scale
        let center = SIMD2(dx + shape.frame.x * scale, dy + shape.frame.y * scale) + r
        return Circle(center: center, radius: r, stroke: stroke, start: viewport, limit: GlassRender.n,
                      mask: false, gradientHeight: 2 * r + stroke).projection
    }

    private static func coverage(_ x: Int, _ y: Int, center: SIMD2<Float>, radii: SIMD2<Float>,
                                 ellipse: Bool, halfWidth: Float, origin: SIMD2<Int>, circle: Circle? = nil,
                                 outline: Bool = false) -> Float {
        let nextX = ((x - origin.x) ^ 1) + origin.x
        let nextY = ((y - origin.y) ^ 1) + origin.y
        func edge(_ d: Float) -> Float { halfWidth > 0 ? abs(d) - halfWidth : d }
        let px = abs(Float(x) + 0.5 - center.x) - radii.x
        let py = abs(Float(y) + 0.5 - center.y) - radii.y
        if !ellipse {
            // A gradient stroke clips paint to a path with two contours.
            // Thin boxes also use pixel area instead of an edge derivative.
            if outline || (halfWidth == 0 && min(radii.x, radii.y) < 1.25) {
                func area(_ pad: Float) -> Float {
                    let a = min(2 * max(0, radii.x + pad), GlassRender.sat(0.5 - px + pad))
                    let b = min(2 * max(0, radii.y + pad), GlassRender.sat(0.5 - py + pad))
                    return a * b
                }
                if !outline { return Color.half(area(0)) }
                // The inner contour crosses itself at a miter. Its signed
                // area includes a triangle between the two offset edges.
                var winding = area(halfWidth) - area(-halfWidth)
                let u = px + halfWidth, v = py + halfWidth
                if min(u, v) > -0.5 && max(px, py) < 0.5 && winding < 1 {
                    let a = max(0, u - 0.5), b = max(0, v - 0.5)
                    let c = u + 0.5, d = v + 0.5
                    func triangle(_ x: Float, _ y: Float) -> Float {
                        let side = max(0, halfWidth - x - y)
                        return side * side * 0.5
                    }
                    winding += triangle(a, b) - triangle(c, b) - triangle(a, d) + triangle(c, d)
                }
                return Color.half(GlassRender.sat(winding))
            }
            let d = edge(max(px, py))
            if d <= -1 { return 1 }
            if d >= 1 { return 0 }
            let dx = max(abs(Float(nextX) + 0.5 - center.x) - radii.x, py)
            let dy = max(px, abs(Float(nextY) + 0.5 - center.y) - radii.y)
            return smooth(d, edge(dx), edge(dy), rectangle: true)
        }
        if let circle {
            let q = (px + radii.x) * (px + radii.x) + (py + radii.y) * (py + radii.y)
            let outer = radii.x + halfWidth + 1
            let inner = radii.x - halfWidth - 1
            if q >= outer * outer { return 0 }
            if inner >= 0 && q <= inner * inner { return halfWidth > 0 ? 0 : 1 }
            if let value = circle.coverage(x, y) { return value }
        }
        let side = (radii.x + halfWidth) * 2 + 2
        let radius = radii.x / side
        func distance(_ x: Int, _ y: Int) -> Float {
            let u = (Float(x) + 0.5 - center.x) / side
            let v = (Float(y) + 0.5 - center.y) / side * (radii.x / radii.y)
            let d = IconShaderMath.radialDistance(u, v, radius: radius)
            return halfWidth > 0 ? abs(d) - halfWidth / side : d
        }
        let d = distance(x, y)
        if abs(d) > 2 / min(side, radii.y * 2 + 2) { return d < 0 ? 1 : 0 }
        return smooth(d, distance(nextX, y), distance(x, nextY))
    }

    private static func smooth(_ d: Float, _ x: Float, _ y: Float, rectangle: Bool = false,
                               opacity: Float = 1) -> Float {
        Color.half(smoothProduct(d, x, y, rectangle: rectangle, opacity: opacity))
    }

    // A clip renders both t²(3−2t) and 1−t²(3−2t) from the same
    // factors. Keep the product until each result can be rounded once.
    private static func smoothProduct(_ d: Float, _ x: Float, _ y: Float, rectangle: Bool = false,
                                      opacity: Float) -> Float {
        let w = Color.half(abs(d - x) + abs(d - y))
        if w == 0 { return d < 0 ? opacity : 0 }
        let ramp = rectangle ? 0.5 - Color.half(d / w) : IconShaderMath.coverageRamp(d, width: w)
        let t = Color.half(GlassRender.sat(ramp))
        // The shader scales the square before the final smoothstep multiply.
        let square = Color.half(Color.half(t * t) * opacity)
        return square * Color.half(3 - 2 * t)
    }

    private func transform(size: (Int, Int), origin: (Int, Int)) -> (Float, Float, Float) {
        let scale = min(Float(size.0) / viewBox.z, Float(size.1) / viewBox.w)
        let dx = Float(origin.0) + (Float(size.0) - scale * viewBox.z) * 0.5 - viewBox.x * scale
        let dy = Float(origin.1) + (Float(size.1) - scale * viewBox.w) * 0.5 - viewBox.y * scale
        return (scale, dx, dy)
    }

    // The glass shader takes the geometric extent, including strokes,
    // before it is rounded out to the layer's offscreen pixel bounds.
    func extent(size: (Int, Int), origin: (Int, Int), pixel: Float = 0) -> SIMD4<Float>? {
        let (scale, dx, dy) = transform(size: size, origin: origin)
        let clip = SIMD4<Float>(Float(origin.0), Float(origin.1),
                                Float(origin.0 + size.0), Float(origin.1 + size.1))
        var bounds = SIMD4<Float>(.infinity, .infinity, -.infinity, -.infinity)
        func include(_ items: [Element]) {
            for item in items {
                switch item {
                case .group(let children, _), .masked(let children, _, _): include(children)
                case .shape(let shape):
                    let r = shape.frame, d = shape.strokeWidth * 0.5
                    let margin = pixel * (shape.path?.fontSize != nil ? 1 : shape.stroke?.projectedMargin ?? 0)
                    let left = max(clip.x, dx + scale * (r.x - d) - margin)
                    let top = max(clip.y, dy + scale * (r.y - d) - margin)
                    let right = min(clip.z, dx + scale * (r.x + r.z + d) + margin)
                    let bottom = min(clip.w, dy + scale * (r.y + r.w + d) + margin)
                    guard left < right, top < bottom else { continue }
                    bounds.x = min(bounds.x, left)
                    bounds.y = min(bounds.y, top)
                    bounds.z = max(bounds.z, right)
                    bounds.w = max(bounds.w, bottom)
                }
            }
        }
        include(elements)
        return bounds.y < bounds.w && bounds.x < bounds.z ? bounds : nil
    }

    func draw(size: (Int, Int), origin: (Int, Int), replacingFill: Bool, tinted: Bool,
              silhouette: inout [Float]?, side: Int = GlassRender.n,
              zoom: Float = 1, offset: SIMD2<Float> = .zero, clipFill: Bool = false,
              shadowOrigin: SIMD2<Int> = .zero) -> GlassRender.Image {
        let (scale, dx, dy) = transform(size: size, origin: origin)
        // A fill on a compound shape is drawn as a rectangle through a mask.
        // Each pass computes derivatives in its own coordinate system.
        let isCurved = elements.contains {
            if case .shape(let shape) = $0 { return shape.ellipse || shape.path?.fontSize != nil }
            return false
        }
        let stroked = elements.contains {
            if case .shape(let shape) = $0 { return shape.stroke != nil }
            return false
        }
        if clipFill, elements.count > 1 || includesReference || isCurved || stroked, let bounds = extent(size: size, origin: origin) {
            let lo = SIMD2(bounds.x, bounds.y) * zoom + offset
            let hi = SIMD2(bounds.z, bounds.w) * zoom + offset
            let direct = elements.count == 1 && isCurved && !includesReference
            let start = direct ? .zero : SIMD2(Int(floor(lo.x)) - 1, Int(floor(lo.y)) - 1)
            var mask = draw(elements, scale: scale * zoom, dx: dx * zoom + offset.x, dy: dy * zoom + offset.y,
                            replacingFill: replacingFill, tinted: tinted, silhouette: &silhouette, side: side, start: start,
                            end: direct ? nil : SIMD2(Int(ceil(hi.x)) + 1, Int(ceil(hi.y)) + 1), maskFill: direct)
            let center = (hi + lo) * 0.5, radii = (hi - lo) * 0.5
            for i in mask.a.indices where mask.a[i] != 0 {
                let a = Self.coverage(i % side, i / side, center: center, radii: radii,
                                      ellipse: false, halfWidth: 0, origin: .zero)
                mask.a[i] = Color.half(mask.a[i] * a)
            }
            return mask
        }
        let area = zoom == 1 ? extent(size: size, origin: origin) : nil
        let end = area.map { SIMD2(Int(min(Float(side), max(0, $0.z.rounded(.up)))), Int(min(Float(side), max(0, $0.w.rounded(.up))))) }
        let start = area.map { SIMD2(Int(min(Float(side), max(0, $0.x))), Int(min(Float(side), max(0, $0.y)))) } ?? .zero
        return draw(elements, scale: scale * zoom, dx: dx * zoom + offset.x, dy: dy * zoom + offset.y,
                    replacingFill: replacingFill, tinted: tinted, silhouette: &silhouette, side: side, start: start, end: end,
                    byteCoverage: side != GlassRender.n, shadowOrigin: shadowOrigin)
    }

    private func draw(_ elements: [Element], scale: Float, dx: Float, dy: Float,
                      replacingFill: Bool, tinted: Bool, silhouette: inout [Float]?, side n: Int,
                      start: SIMD2<Int>, end: SIMD2<Int>? = nil, maskFill: Bool = false, byteCoverage: Bool = false,
                      shadowOrigin: SIMD2<Int> = .zero) -> GlassRender.Image {
        var image = GlassRender.Image(count: n * n)
        for element in elements {
            let shape: Shape
            switch element {
            case .shape(let item): shape = item
            case .group(let children, let opacity):
                let group = draw(children, scale: scale, dx: dx, dy: dy, replacingFill: replacingFill,
                                 tinted: tinted, silhouette: &silhouette, side: n, start: start, end: end)
                IconBlend.draw(group, on: &image, mode: 0, surface: .color, opacity: opacity)
                continue
            case .masked(let children, let mask, let alpha):
                var coverage = silhouette == nil ? nil : [Float](repeating: 0, count: n * n)
                let source = draw(children, scale: scale, dx: dx, dy: dy, replacingFill: replacingFill,
                                  tinted: tinted, silhouette: &coverage, side: n, start: start, end: end)
                var unused: [Float]?
                let matte = draw(mask, scale: scale, dx: dx, dy: dy, replacingFill: false,
                                 tinted: false, silhouette: &unused, side: n, start: start, end: end)
                var values = matte.a
                for i in values.indices {
                    if !alpha { values[i] = GlassRender.sat(IconBlend.luma(matte.r[i], matte.g[i], matte.b[i])) }
                    if let coverage, let old = silhouette?[i], coverage[i] != 0 {
                        let a = Color.half(coverage[i] * values[i])
                        silhouette?[i] = Color.halfFMA(old, Color.half(1 - a), a)
                    }
                }
                IconBlend.draw(source, on: &image, mode: 0, surface: .color, opacity: 1, mask: values)
                continue
            }
            let ramp: Ramp?
            var bitmap: Bitmap?
            var pattern: Pattern?
            let value: Pixel
            switch shape.paint {
            case .pattern(let source):
                pattern = source
                ramp = nil
                var c = source.color
                if tinted {
                    let gray = IconBlend.luma(c.x, c.y, c.z)
                    c = Pixel(gray, gray, gray, c.w)
                }
                value = Pixel(Color.half(c.x * c.w), Color.half(c.y * c.w), Color.half(c.z * c.w), c.w)
            case .bitmap(let source):
                bitmap = source
                ramp = nil
                value = .zero
            case .gradient(let gradient):
                ramp = Ramp(gradient, frame: shape.frame, scale: scale, origin: SIMD2(dx, dy),
                            viewport: start, limit: n, tinted: tinted)
                value = .zero
            case .solid(var paint):
                ramp = nil
                if tinted {
                    let gray = IconBlend.luma(paint.x, paint.y, paint.z)
                    paint = Pixel(gray, gray, gray, paint.w)
                }
                value = Pixel(Color.half(paint.x * paint.w), Color.half(paint.y * paint.w),
                              Color.half(paint.z * paint.w), paint.w)
            case nil:
                guard replacingFill || silhouette != nil else { continue }
                ramp = nil
                value = replacingFill ? .one : .zero
            }
            let rect = shape.frame * scale
            let left = dx + rect.x, right = left + rect.z
            let top = dy + rect.y, bottom = top + rect.w
            // Thin strokes keep a one-pixel distance field. The original
            // width controls coverage after the shader's smoothstep.
            let width = shape.strokeWidth * scale
            let strokeAlpha = width > 0 && width < 1 ? Color.half(width) : 1
            let halfWidth: Float = width > 0 ? max(width * 0.5, 0.5) : 0
            guard left - halfWidth < Float(n), top - halfWidth < Float(n),
                  right + halfWidth > 0, bottom + halfWidth > 0 else { continue }
            let aligned = halfWidth == 0 && !shape.ellipse && shape.path == nil && left == left.rounded() && top == top.rounded()
                && right == right.rounded() && bottom == bottom.rounded()
            let margin: Float = halfWidth + (aligned || n == GlassRender.n ? 0 : 1)
            let x0 = Int(max(0, left - margin).rounded(.down)), x1 = Int(min(Float(n), right + margin).rounded(.up))
            let y0 = Int(max(0, top - margin).rounded(.down)), y1 = Int(min(Float(n), bottom + margin).rounded(.up))
            let radii = SIMD2(rect.z, rect.w) * 0.5
            let center = SIMD2(left, top) + radii
            let circular = shape.ellipse && radii.x == radii.y && radii.x > 0
            let clipOrigin = start &- SIMD2(repeating: 1)
            let clippedStroke = circular && replacingFill && n == GlassRender.n && elements.count > 1
            let projectedStroke = n != GlassRender.n && width > 0
            let viewport = projectedStroke && byteCoverage ? shadowOrigin : (clippedStroke ? clipOrigin : start)
            let circle = circular ? Circle(center: center, radius: radii.x, stroke: width,
                                           start: viewport, limit: n, mask: maskFill,
                                           scale: projectedStroke ? scale : 1) : nil
            let glass = circular && silhouette != nil
                ? Circle(center: center, radius: radii.x, stroke: width, start: clipOrigin,
                         limit: n, mask: elements.count == 1 && width == 0)
                : nil
            let shift = SIMD2(dx - Float(x0), dy - Float(y0))
            let glyph = shape.path.flatMap { outline in
                outline.fontSize != nil && n == GlassRender.n && (replacingFill || silhouette != nil)
                    ? outline.reversedGlyph() : nil
            }
            let outline = replacingFill ? glyph ?? shape.path : shape.path
            let clippedLine = shape.stroke?.isSegment == true && n == GlassRender.n
            let local = SIMD2(x0, y0)
            let lineOrigin = clippedLine && replacingFill ? clipOrigin : start
            let pathOrigin = n == GlassRender.n ? SIMD2<Float>(local &- start) : .zero
            let pathViewport = n == GlassRender.n ? (end ?? SIMD2(n, n)) &- start : nil
            let path = outline?.raster(scale: scale, offset: shift, width: x1 - x0, height: y1 - y0,
                                       origin: pathOrigin, viewport: pathViewport)
                ?? shape.stroke?.raster(scale: scale, offset: shift, width: x1 - x0, height: y1 - y0, origin: lineOrigin &- local)
            // The glass pass re-rasterizes geometric paths in a surface
            // with a one-pixel border, then clips to the fractional frame.
            let vectorMask: [Float]?
            if silhouette != nil, let outline, outline.fontSize == nil, n == GlassRender.n {
                vectorMask = outline.raster(scale: scale, offset: shift, width: x1 - x0, height: y1 - y0,
                                            origin: SIMD2<Float>(local &- clipOrigin),
                                            viewport: pathViewport.map { $0 &+ 2 })
            } else if silhouette != nil, let stroke = shape.stroke, !replacingFill || !clippedLine {
                vectorMask = stroke.raster(scale: scale, offset: shift, width: x1 - x0, height: y1 - y0,
                                           origin: clipOrigin &- local)
            } else {
                vectorMask = nil
            }
            let clipSize = radii * 2 + 2
            let inverse = IconShaderMath.primitiveInverse(clipSize.y)
            let vectorClip = (vectorMask != nil || (clippedLine && replacingFill)) && !aligned
                ? IconProjection(center: center, size: clipSize, inset: .zero, origin: clipOrigin,
                                 limit: n, aspect: clipSize.x * inverse) : nil
            func clipped(_ alpha: Float, _ x: Int, _ y: Int) -> Float {
                guard let vectorClip else { return alpha }
                guard alpha >= Self.maskThreshold, let quad = vectorClip.sample(x, y) else { return 0 }
                func distance(_ v: SIMD4<Float>) -> Float {
                    max(abs(v.x) - radii.x * inverse, abs(v.y) - radii.y * inverse)
                }
                return Self.smooth(distance(quad.center), distance(quad.horizontal),
                                   distance(quad.vertical), opacity: alpha)
            }
            let glyphMask = silhouette == nil ? nil : glyph?.raster(
                scale: scale, offset: shift + 1, width: x1 - x0 + 2, height: y1 - y0 + 2)
            let rectStroke = !shape.ellipse && width > 0
            let clipRect = rectStroke && ((left - halfWidth) != (left - halfWidth).rounded() ||
                (top - halfWidth) != (top - halfWidth).rounded() ||
                (right + halfWidth) != (right + halfWidth).rounded() ||
                (bottom + halfWidth) != (bottom + halfWidth).rounded())
            let separate = glass != nil || rectStroke || (path == nil && (start.x | start.y) & 1 != 0)
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let i = y * n + x
                    let j = (y - y0) * (x1 - x0) + x - x0
                    var coverage = path?[j] ??
                        (aligned ? 1 : Self.coverage(x, y, center: center, radii: radii,
                                                   ellipse: shape.ellipse, halfWidth: halfWidth, origin: start,
                                                   circle: circle, outline: rectStroke && ramp != nil))
                    let product = coverage
                    if circle != nil { coverage = Color.half(product) }
                    else if strokeAlpha < 1 { coverage = Color.half(coverage * strokeAlpha) }
                    if clippedStroke && coverage < Self.maskThreshold { coverage = 0 }
                    guard coverage > 0 || glyphMask != nil || vectorMask != nil || (separate && silhouette != nil) else { continue }
                    if clippedLine && replacingFill { coverage = clipped(coverage, x, y) }
                    // The glass mask renders the path in opaque white, even
                    // when the color pass uses a translucent gradient.
                    if let previous = silhouette?[i] {
                        let mask = vectorMask.map { clipped($0[j], x, y) } ??
                            glyphMask?[(y - y0 + 1) * (x1 - x0 + 2) + x - x0 + 1] ??
                            (separate && !aligned
                                ? Self.coverage(x, y, center: center, radii: radii, ellipse: shape.ellipse,
                                                halfWidth: halfWidth, origin: rectStroke ? clipOrigin : .zero,
                                                circle: glass) : coverage)
                        let a = (glass != nil || glyphMask != nil) && Color.half(mask) < Self.maskThreshold ? 0 : Color.half(mask)
                        if a != 0 {
                            let alpha: Float
                            if clipRect {
                                let extent = Self.coverage(x, y, center: center, radii: radii + halfWidth,
                                                           ellipse: false, halfWidth: 0, origin: .zero)
                                alpha = Color.half(a * extent)
                            } else {
                                alpha = !rectStroke && glass == nil && halfWidth > 0 && separate ? Color.half(a * a) : a
                            }
                            let inverse = Color.half(1 - (glass == nil ? alpha : mask))
                            silhouette?[i] = Color.halfFMA(previous, inverse, alpha)
                        }
                    }
                    guard coverage > 0 else { continue }
                    var pixel = ramp?.sample(x: x, y: y, origin: start) ?? value
                    if let bitmap {
                        pixel = Self.sample(bitmap, u: (Float(x) + 0.5 - left) / rect.z,
                                            v: (Float(y) + 0.5 - top) / rect.w, tinted: tinted)
                    }
                    if let pattern {
                        let tile = pattern.tile * scale
                        let item = pattern.rect * scale
                        let tx = dx + tile.x + floorf((Float(x) + 0.5 - dx - tile.x) / tile.z) * tile.z
                        let ty = dy + tile.y + floorf((Float(y) + 0.5 - dy - tile.y) / tile.w) * tile.w
                        let minX = tx + item.x, minY = ty + item.y
                        let maxX = minX + item.z, maxY = minY + item.w
                        if minX.rounded() == minX, minY.rounded() == minY,
                           maxX.rounded() == maxX, maxY.rounded() == maxY {
                            if Float(x) < minX || Float(y) < minY || Float(x) >= maxX || Float(y) >= maxY { continue }
                        } else {
                            let half = SIMD2(item.z, item.w) * 0.5
                            let c = SIMD2(minX, minY) + half
                            coverage *= Self.coverage(x, y, center: c, radii: half, ellipse: false,
                                                      halfWidth: 0, origin: start)
                        }
                    }
                    if pixel.w == 0 { continue }
                    if coverage != 1 {
                        pixel = Pixel(Color.half(pixel.x * coverage), Color.half(pixel.y * coverage),
                                      Color.half(pixel.z * coverage), Color.half(pixel.w * coverage))
                    }
                    if image.a[i] != 0, pixel.w != 1 {
                        // Direct shadow draws read the previous coverage from
                        // an 8-bit surface. An intermediate clip keeps half precision.
                        let alpha = byteCoverage ? IconBlend.unorm8(image.a[i]) : image.a[i]
                        let under = Pixel(image.r[i], image.g[i], image.b[i], alpha)
                        pixel = IconBlend.combine(pixel, with: under, mode: 0, surface: .color)
                        // A replacement fill reads only the clip's alpha.
                        if circle != nil && replacingFill && !byteCoverage && value.w == 1 {
                            pixel.w = Color.halfFMA(alpha, Color.half(1 - product), coverage)
                        }
                    }
                    image.r[i] = pixel.x
                    image.g[i] = pixel.y
                    image.b[i] = pixel.z
                    image.a[i] = pixel.w
                }
            }
        }
        return image
    }
}

import Foundation

/// A shadow is a second draw of the group's layers. RenderBox applies the
/// displacement before rasterization and filters the smaller 8-bit surface.
struct IconShadow {
    typealias Image = GlassRender.Image
    private typealias Color = IconColorPipeline
    private static let kernel = IconFilter.blurKernel(sigma: 5.25, reduced: false)
    private static let reducedKernel = IconFilter.blurKernel(sigma: 5.25, reduced: true)
    private let scale: Float
    private let side: Int
    private let offset: Float
    private let extraPass: Bool
    private let colored: Bool
    private let opacity: Float
    private let layerOpacity: Float
    private var content: Image
    private var bounds = SIMD4<Float>(.infinity, .infinity, -.infinity, -.infinity)

    init?(colored: Bool, opacity: Float, extraPass: Bool, layerOpacity: Float) {
        guard opacity > 0 else { return nil }
        // An intermediate mask is drawn at twice the resolution of the
        // Gaussian filter. Reserve the same support in canvas coordinates.
        let factor = extraPass ? 2 : 1
        self.extraPass = extraPass
        self.scale = Float(15 * factor) / 64
        self.side = 274 * factor
        self.offset = Float(17 * factor) + 16 * scale
        self.content = Image(count: side * side)
        self.colored = colored
        self.layerOpacity = Color.half(layerOpacity)
        self.opacity = Color.half(opacity * (colored ? 0.5 : 0.1))
    }

    mutating func add(_ drawing: SVGPaints.Drawing?, placed: Image, size: (Int, Int), origin: (Int, Int),
                      extent: SIMD4<Float>?, rows: (top: Int, height: Int), fill: [GlassRender.Stop]?, inherited: Bool,
                      mode: UInt32, opacity: Float) {
        // Direct draws include the sampling margin of each primitive.
        // A fill through a separate mask uses the unexpanded mask bounds.
        let direct = fill == nil ? drawing?.extent(size: size, origin: origin, pixel: 1 / scale) : nil
        let frame = direct ?? extent ?? SIMD4(Float(origin.0), Float(origin.1),
                                               Float(origin.0 + size.0), Float(origin.1 + size.1))
        bounds.x = min(bounds.x, frame.x)
        bounds.y = min(bounds.y, frame.y)
        bounds.z = max(bounds.z, frame.z)
        bounds.w = max(bounds.w, frame.w)
        var image: Image
        if let drawing {
            var unused: [Float]?
            image = drawing.draw(size: size, origin: origin, replacingFill: inherited, tinted: false,
                                 silhouette: &unused, side: side, zoom: scale,
                                 offset: SIMD2(repeating: offset), clipFill: fill != nil,
                                 shadowOrigin: cropOrigin)
            if let fill {
                let peak = inherited ? image.a.max() ?? 0 : 1
                let k: Float = peak > 0.05 ? 1 / peak : 1
                for y in 0..<side {
                    let t = ((Float(y) + 0.5 - offset) / scale - Float(rows.top)) / Float(rows.height)
                    let c = GlassRender.sample(fill, at: t, smooth: true)
                    for x in 0..<side {
                        let i = y * side + x
                        let a = min(1, image.a[i] * k) * c.3
                        image.a[i] = a
                        image.r[i] = c.0 * a
                        image.g[i] = c.1 * a
                        image.b[i] = c.2 * a
                    }
                }
            }
        } else {
            image = reduce(placed)
        }
        // An isolated layer's opacity is applied after filtering, when
        // the shadow is scaled up and written to its final texture.
        IconBlend.draw(image, on: &content, mode: mode, surface: .color, opacity: layerOpacity == 1 ? opacity : 1)
    }

    private func reduce(_ source: Image) -> Image {
        let n = GlassRender.n
        let factor = extraPass ? 2 : 4
        let level = n / factor
        // A bitmap uses a reduced mip level before the displaced cubic
        // draw. Both the mip level and the shadow target store UNorm8.
        let axis = (0..<side).map { x -> (Int, SIMD4<Float>) in
            let p = (Float(x) + 0.5 - offset) / (Float(factor) * scale)
            let u = (p * 256).rounded() / 256 - 0.5
            let i = Int(u.rounded(.down))
            let t = u - Float(i)
            return (i, SIMD4(GlassRender.keys(t + 1), GlassRender.keys(t),
                             GlassRender.keys(1 - t), GlassRender.keys(2 - t)))
        }
        func plane(_ data: [Float]) -> [Float] {
            var mip = [Float](repeating: 0, count: level * level)
            for y in 0..<level {
                for x in 0..<level {
                    var sum: Float = 0
                    for row in 0..<factor {
                        let j = (y * factor + row) * n + x * factor
                        var line = data[j] + data[j + 1]
                        if factor == 4 { line = line + data[j + 2] + data[j + 3] }
                        sum += line
                    }
                    let average = Color.half(sum / Float(factor * factor))
                    mip[y * level + x] = (GlassRender.sat(average) * 255).rounded(.toNearestOrEven)
                }
            }
            var result = [Float](repeating: 0, count: side * side)
            for y in 0..<side {
                let (top, v) = axis[y]
                guard top >= -1, top < level else { continue }
                for x in 0..<side {
                    let (left, u) = axis[x]
                    guard left >= -1, left < level else { continue }
                    var sample: Float = 0
                    for j in 0..<4 {
                        let row = min(level - 1, max(0, top + j - 1)) * level
                        var line: Float = 0
                        for k in 0..<4 {
                            line.addProduct(mip[row + min(level - 1, max(0, left + k - 1))], u[k])
                        }
                        sample.addProduct(line, v[j])
                    }
                    result[y * side + x] = IconFilter.unormSample(sample)
                }
            }
            return result
        }
        var image = Image(count: side * side)
        image.a = plane(source.a)
        image.r = plane(source.r)
        image.g = plane(source.g)
        image.b = plane(source.b)
        return image
    }

    private func blur(_ plane: [Float]) -> [Float] {
        if extraPass {
            let small = IconFilter.reduce(plane, side: side, bytes: true)
            let result = IconFilter.blur(small, side: side / 2, taps: Self.reducedKernel, bytes: true)
            return IconFilter.expand(result, side: side, bytes: true)
        }
        return IconFilter.blur(plane, side: side, taps: Self.kernel, bytes: true)
    }

    private func sample(_ plane: [Float], _ x: IconFilter.Axis, _ y: IconFilter.Axis) -> Float {
        let value = IconFilter.sample(plane, side: side, x, y, bytes: true)
        return IconBlend.unorm8(Color.half(value * layerOpacity))
    }

    // The blurred texture is a crop of the displaced group. Its quad
    // snaps to the subpixel grid before interpolation. Even a small shift
    // changes which way a half-precision filter weight rounds.
    private var cropLow: SIMD2<Float> {
        let factor = extraPass ? 2 : 1
        let low = SIMD2(bounds.x, bounds.y) + 16
        let a = low * scale - Float(15 * factor)
        return a.clamped(lowerBound: .zero, upperBound: .init(repeating: Float(240 * factor - 1)))
    }

    private var cropOrigin: SIMD2<Int> {
        let factor = extraPass ? 2 : 1
        // GaussianBlur expands the region of interest by 1.5 texels
        // before rounding out. The sampler needs one more texel outside it.
        return (17 * factor - 1) &+ SIMD2<Int>((cropLow - 1.5).rounded(.down))
    }

    private func shadowAxes() -> ([IconFilter.Axis], [IconFilter.Axis]) {
        let n = GlassRender.n
        let factor = extraPass ? 2 : 1
        let start = cropLow.rounded(.down)
        let high = SIMD2(bounds.z, bounds.w) + 16
        let b = (high * scale).rounded(.up) + Float(15 * factor)
        let end = b.clamped(lowerBound: start + 1, upperBound: .init(repeating: Float(240 * factor)))
        let pixelSize = 1 / scale
        let offset = start * pixelSize
        let span = (end - start) * pixelSize
        let left = (offset * 256).rounded(.toNearestOrEven) / 256
        let right = ((offset + span) * 256).rounded(.toNearestOrEven) / 256
        let size = right - left
        func axis(_ i: Int) -> [IconFilter.Axis] {
            let origin = cropOrigin[i]
            let border = 17 * factor + Int(start[i]) - origin
            let length = end[i] - start[i]
            let texture = Float((Int(length) + border + 3 + 31) & ~31)
            // The image transform is stored as floats in pixels, inverted
            // in double precision, then applied to clip-space coordinates.
            let extent = Double(texture * span[i] / length)
            let shift = offset[i] - span[i] * Float(border) / length
            let midpoint = Float(n) * 0.5
            let ratio = Float(Double(midpoint) / extent)
            let bias = Float((Double(midpoint) - Double(shift)) / extent)
            let clip = offset[i] / midpoint - 1
            let first = bias.addingProduct(clip, ratio)
            let last = bias.addingProduct(clip + span[i] / midpoint, ratio)
            let positions = IconProjection.axis(first, last, length: size[i], breadth: size[1 - i],
                                                origin: left[i], count: n)
            return positions.map { IconFilter.Axis($0 * texture, limit: side, origin: origin) }
        }
        return (axis(0), axis(1))
    }

    mutating func draw(on canvas: inout Image) {
        let n = GlassRender.n
        let (horizontal, vertical) = shadowAxes()
        if colored {
            for i in content.a.indices where content.a[i] > 0 {
                let a = content.a[i]
                let s = Color.RGB(content.r[i], content.g[i], content.b[i]) / a
                let c = Color.displayP3(s) * a
                content.r[i] = Color.half(c.x)
                content.g[i] = Color.half(c.y)
                content.b[i] = Color.half(c.z)
            }
            content.r = blur(content.r)
            content.g = blur(content.g)
            content.b = blur(content.b)
        }
        let mask = blur(content.a)
        for y in 0..<n {
            let v = vertical[y]
            for x in 0..<n {
                let u = horizontal[x]
                let a = sample(mask, u, v)
                guard a > 0 else { continue }
                let i = y * n + x
                let delta = Color.half(1 - Color.halfFMA(a, opacity, 1))
                canvas.r[i] = Color.half(canvas.r[i] + delta)
                canvas.g[i] = Color.half(canvas.g[i] + delta)
                canvas.b[i] = Color.half(canvas.b[i] + delta)
                if colored {
                    let c = Color.RGB(sample(content.r, u, v), sample(content.g, u, v),
                                      sample(content.b, u, v))
                    let s = Color.loadDisplayP3(c / a)
                    let weight = Color.half(a * opacity)
                    canvas.r[i] = Color.halfFMA(s.x, weight, canvas.r[i])
                    canvas.g[i] = Color.halfFMA(s.y, weight, canvas.g[i])
                    canvas.b[i] = Color.halfFMA(s.z, weight, canvas.b[i])
                }
            }
        }
    }
}

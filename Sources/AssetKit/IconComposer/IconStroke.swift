import Foundation

/// A straight stroke is a transformed box. A chain of segments shares
/// miter vertices at its joins.
struct IconStroke {
    typealias Point = SIMD2<Float>
    private typealias Color = IconColorPipeline
    private let joints: [Point]
    private let radius: Float
    let frame: SIMD4<Float>
    var isSegment: Bool { joints.count == 2 }

    // An oblique segment is rasterized as a rotated rectangle. Project
    // its one-pixel antialiasing margin onto the two device axes.
    var projectedMargin: Float {
        guard isSegment else { return 0 }
        let d = joints[1] - joints[0]
        guard d.x != 0, d.y != 0 else { return 0 }
        return (abs(d.x) + abs(d.y)) / sqrtf((d * d).sum())
    }

    init?(points: [Point], width: Float, closed: Bool, miterLimit: Float) {
        guard points.count > 1, width > 0 else { return nil }
        var directions: [Point] = []
        for i in 1...points.count {
            if !closed, i == points.count { break }
            let delta = points[i % points.count] - points[i - 1]
            let length = sqrtf((delta * delta).sum())
            guard length > 0, length.isFinite else { return nil }
            directions.append(delta / length)
        }
        let r = width / 2
        var lo = points[0], hi = lo
        for i in points.indices {
            let a = directions[i == 0 ? (closed ? directions.count - 1 : 0) : i - 1]
            let b = directions[min(i, directions.count - 1)]
            let k = 1 + (a * b).sum()
            guard k > 0 else { return nil }
            let bisector = (a + b) / k
            guard (bisector * bisector).sum() <= miterLimit * miterLimit else { return nil }
            let normal = Point(-bisector.y, bisector.x)
            let dx = r * abs(normal.x), dy = r * abs(normal.y)
            lo = .init(min(lo.x, points[i].x - dx), min(lo.y, points[i].y - dy))
            hi = .init(max(hi.x, points[i].x + dx), max(hi.y, points[i].y + dy))
        }
        self.joints = closed ? points + [points[0]] : points
        self.radius = r
        self.frame = .init(lo.x, lo.y, hi.x - lo.x, hi.y - lo.y)
    }

    private static func smooth(_ value: Float) -> Float {
        let t = Color.half(GlassRender.sat(value))
        return Color.half(Color.half(t * t) * Color.half(3 - 2 * t))
    }

    func raster(scale: Float, offset: Point, width: Int, height: Int, origin: SIMD2<Int>) -> [Float] {
        let r = radius * scale
        var result = [Float](repeating: 0, count: width * height)
        if joints.count == 2 {
            let p = joints[0] * scale + offset, q = joints[1] * scale + offset
            let axis = q - p, length = sqrtf((axis * axis).sum())
            guard length > 0 else { return result }
            // The stroke is a rotated rectangle. Its antialiasing strip
            // and solid interior have independent interpolation planes.
            let size = Point(length + 2, 2 * r + 2)
            let inverse = IconShaderMath.primitiveInverse(size.y)
            let aspect = size.x * inverse
            let amount: Float = length * r * 2 > 4096 && min(length, 2 * r) > 2 ? 2 / size.y : 0
            let inset = Point(amount * IconShaderMath.reciprocal(aspect), amount)
            let projection = IconProjection(center: (p + q) * 0.5, size: size, inset: inset, origin: origin,
                                            limit: max(width, height), aspect: aspect, direction: axis / length)
            let radii = Point(length * 0.5, r) * inverse
            func distance(_ v: SIMD4<Float>) -> Float {
                max(abs(v.x) - radii.x, abs(v.y) - radii.y)
            }
            for y in 0..<height {
                for x in 0..<width {
                    guard let quad = projection.sample(x, y) else { continue }
                    let d = distance(quad.center)
                    let f = Color.half(abs(distance(quad.horizontal) - d) + abs(distance(quad.vertical) - d))
                    result[y * width + x] = f == 0 ? (d < 0 ? 1 : 0)
                        : Self.smooth(IconShaderMath.coverageRamp(d, width: f))
                }
            }
            return result
        }
        let closed = joints.first == joints.last
        let aa = 1 / scale
        let extent = radius + aa * 0.5
        let shift = (offset - Point(origin)) / scale
        func dot(_ a: Point, _ b: Point) -> Float { (a.x * b.x).addingProduct(a.y, b.y) }
        func normal(_ v: Point) -> Point { Point(-v.y, v.x) }
        func unit(_ v: Point) -> Point { v * IconShaderMath.inverseRoot(dot(v, v)) }

        // Line and join coverage accumulate independently in the same mask.
        // Each quad carries its own local distance coordinates through setup.
        func rasterize(_ p: Point, _ deltas: [Point], _ values: [Point], distance: (Point) -> Float) {
            let positions = deltas.map { (p + $0) * scale }
            var xl = width, xr = 0, yl = height, yr = 0
            for point in positions {
                guard abs(point.x) < 0x1p24, abs(point.y) < 0x1p24 else { return }
                xl = min(xl, Int(floorf(point.x)) + origin.x)
                xr = max(xr, Int(ceilf(point.x)) + origin.x)
                yl = min(yl, Int(floorf(point.y)) + origin.y)
                yr = max(yr, Int(ceilf(point.y)) + origin.y)
            }
            guard xl < width, xr > 0, yl < height, yr > 0 else { return }
            let quad = IconProjection(positions: positions, values: values, origin: origin, width: width, height: height)
            for y in max(0, yl)..<min(height, yr) {
                for x in max(0, xl)..<min(width, xr) {
                    let i = y * width + x
                    guard result[i] < 1, let v = quad.sample(x, y)?.center else { continue }
                    let d = distance(Point(v.x, v.y))
                    let coverage = Self.smooth((aa * 0.5 - d) * scale)
                    result[i] = max(result[i], coverage)
                }
            }
        }

        for i in 1..<joints.count {
            let p = joints[i - 1] + shift, q = joints[i] + shift
            let delta = q - p
            let square = dot(delta, delta)
            guard square > 0 else { continue }
            let inverse = IconShaderMath.inverseRoot(square)
            let axis = delta * inverse, side = normal(axis)
            let low = !closed && i == 1, high = !closed && i == joints.count - 1
            var length = square * inverse
            let trimStart = low && length > aa
            if trimStart { length -= aa }
            if high && length > aa { length -= aa }
            let start = trimStart ? p + axis * aa : p
            let u = low ? -extent : 0, v = high ? length + extent : length
            let base = side * extent
            let corners = [(-base).addingProduct(axis, Point(repeating: u)),
                           (-base).addingProduct(axis, Point(repeating: v)),
                           base.addingProduct(axis, Point(repeating: v)),
                           base.addingProduct(axis, Point(repeating: u))]
            rasterize(start, corners, corners.map { Point(dot($0, axis), dot($0, side)) }) { sample in
                var d = abs(sample.y)
                if low, sample.x < 0 { d = max(d, radius - sample.x - aa) }
                if high, sample.x > length { d = max(d, radius + (sample.x - length) - aa) }
                return d - max(radius, aa * 0.5)
            }

            guard !high else { continue }
            let next = unit(joints[i + 1 == joints.count ? 1 : i + 1] + shift - q)
            let turn = dot(normal(next), axis)
            guard abs(turn) >= 0.05 else { continue }
            let sign: Float = turn > 0 ? 1 : -1
            let a = side * (sign * radius), b = normal(next) * (sign * radius)
            let u1 = axis * -sign, u2 = next * -sign
            let denom = dot(normal(u2), u1)
            let offset = dot(normal(a - b), u2) * (IconShaderMath.reciprocal(abs(denom)) * sign)
            let tip = a.addingProduct(u1, Point(repeating: offset))
            let extra = normal(unit(axis + next)) * (sign * aa)
            let join = [-extra, side * (sign * extent), tip + extra, normal(next) * (sign * extent)]
            rasterize(q, join, join) { sample in
                max(dot(normal(u1), a - sample), dot(normal(u2), b - sample))
            }
        }
        if r < 0.5 {
            let alpha = Color.half(2 * r)
            for i in result.indices { result[i] = Color.half(result[i] * alpha) }
        }
        return result
    }
}

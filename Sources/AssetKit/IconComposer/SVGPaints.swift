import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Whether an unfilled Icon Composer SVG layer is light, so that it takes
/// the light background's fill in dark (`automaticDarkFill`). actool 27.3
/// doesn't look at pixels: the layer is light when every color the SVG
/// paints has a lightness of 0.85 or more (`IconComposerCompiler.isLight`),
/// whatever its coverage, opacity or visibility. A white square with a black
/// one hidden under it, clipped away, at opacity 0, of size 0, with
/// `display="none"` or outside the canvas is not light; neither is 97 %
/// white beside 3 % black. An SVG that paints no color is light.
///
/// What counts, from the probes: the fill (black unless set) and stroke of
/// each shape, `<text>` included, in the root `<svg>`, nested `<svg>`s, `<g>`s
/// and top-level `<symbol>`s; a `<use>` of a shape, with the `<use>`'s own
/// fill inherited; every stop of a gradient a shape paints with, through its
/// `href` chain. Not counted: the content of `<defs>`, `<a>`, `<switch>`,
/// `<clipPath>`, `<mask>`, `<pattern>` and `<marker>`, `<tspan>`s, a `<use>` of
/// a `<symbol>`, unused gradients, a fill set on a group without shapes,
/// `<image>`, `transparent`, `currentColor` without a `color`, unknown color
/// names (`rebeccapurple` among them), a `url()` to nothing without a
/// fallback. Properties come from the `style` attribute, then the attribute,
/// then the `<style>` sheet (`StyleSheet`): actool takes a `fill="#fff"` over
/// a class rule that says black, even an `!important` one.
enum SVGPaints {
    typealias Color = IconComposerCompiler.IconColor

    struct Layer {
        var light: Bool
        var raster: Data
        var darkMask: Data?
        var tinted: Data?
        var drawing: Drawing?
    }

    static func isLight(_ data: Data) -> Bool { layer(data).light }

    /// Keep the vector source intact. Only the copy handed to librsvg needs
    /// Icon Composer's paint precedence and its sRGB representation of color().
    static func layer(_ data: Data) -> Layer {
        let tree = TreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = tree
        // FoundationXML can return true after reporting a well-formedness error.
        guard parser.parse(), parser.parserError == nil, let root = tree.root else {
            return Layer(light: false, raster: data)
        }
        var ids: [String: Node] = [:]
        var css = ""
        func index(_ node: Node) {
            if let id = node.attributes["id"], ids[id] == nil { ids[id] = node }
            if node.name == "style" { css += node.text + "\n" }
            node.children.forEach(index)
        }
        index(root)
        let walk = Walk(ids: ids, sheet: StyleSheet(css))
        let light = walk.colors(root).allSatisfy { IconComposerCompiler.isLight(.solid($0)) }
        let drawing = drawing(root, walk: walk)
        var changes = false
        for symbol in root.children where symbol.name == "symbol" {
            // A top-level symbol draws in place even without a use.
            symbol.qualifiedName = "g"
            changes = true
        }
        var needsMask = false, needsTint = false
        func prepare(_ node: Node) {
            let paint = walk.properties(node)
            node.overrides = walk.overrides(node, paint: paint, hasCSS: !css.isEmpty)
            if !node.overrides.isEmpty { changes = true }
            if light && node.replaceFill { needsMask = true }
            if node.name == "stop", let value = paint["stop-color"], let c = stopColor(value) {
                node.stop = c
                if c.x != c.y || c.y != c.z {
                    node.overrides += ";stop-color:\(rgb(c)) !important"
                    node.tint = rgb(SIMD4(repeating: c.w))
                    needsTint = true
                    changes = true
                }
            }
            node.children.forEach(prepare)
            if node.name.hasSuffix("Gradient"), walk.premultiply(node) { changes = true }
        }
        prepare(root)
        return Layer(light: light, raster: changes ? root.svg() : data,
                     darkMask: needsMask ? root.svg(mask: true) : nil,
                     tinted: needsTint ? root.svg(tinted: true) : nil, drawing: drawing)
    }

    /// Preserve vector paint and coverage until the layer has been composited.
    /// Flattening to 8-bit straight RGBA here would quantize opacity twice.
    struct Drawing {
        let viewBox: SIMD4<Float>
        let elements: [Element]
        var includesReference = false

        enum Element {
            case shape(Shape)
            case group([Element], opacity: Float)
            case masked([Element], mask: [Element], alpha: Bool)
        }

        struct Shape {
            let frame: SIMD4<Float>
            let ellipse: Bool
            let paint: Paint?
            var strokeWidth: Float = 0
            var path: IconPath?
            var stroke: IconStroke?
        }

        enum Paint {
            case solid(SIMD4<Float>)
            case gradient(Gradient)
            case bitmap(Bitmap)
            case pattern(Pattern)
        }

        struct Pattern {
            let tile: SIMD4<Float>
            let rect: SIMD4<Float>
            let color: SIMD4<Float>
        }

        struct Bitmap {
            let width, height: Int
            let pixels: [IconComposerCompiler.Pixel]
            let opacity: Float
        }

        struct Gradient {
            var start, end: SIMD2<Float>
            var stops: [Stop]
            var radial = false
            var units: SIMD2<Float> = .one
        }

        struct Stop {
            let offset: Float
            let linear: SIMD3<Float>
            let alpha: Float
        }
    }

    private static func drawing(_ root: Node, walk: Walk) -> Drawing? {
        func length(_ raw: String?) -> Float? {
            guard var raw else { return nil }
            if raw.hasSuffix("px") { raw.removeLast(2) }
            guard let n = Float(raw), n.isFinite else { return nil }
            return n
        }
        let view: SIMD4<Float>
        if let box = root.attributes["viewBox"] {
            let values = box.split { $0 == "," || $0.isWhitespace }.compactMap { length(String($0)) }
            guard values.count == 4 else { return nil }
            view = SIMD4(values[0], values[1], values[2], values[3])
        } else {
            guard let w = length(root.attributes["width"]), let h = length(root.attributes["height"]) else { return nil }
            view = SIMD4(0, 0, w, h)
        }
        guard view.z > 0, view.w > 0, root.attributes["preserveAspectRatio"] == nil else { return nil }
        func fraction(_ raw: String) -> Float? {
            if raw.hasSuffix("%") { return length(String(raw.dropLast())).map { $0 / 100 } }
            return length(raw)
        }
        func gradient(_ node: Node, frame: SIMD4<Float>) -> Drawing.Gradient? {
            var attributes: [String: String] = [:]
            var stops = [Drawing.Stop]()
            var seen = Set<ObjectIdentifier>()
            var next: Node? = node
            while let g = next, seen.insert(ObjectIdentifier(g)).inserted {
                guard g.name == node.name, ["linearGradient", "radialGradient"].contains(g.name) else { return nil }
                attributes.merge(g.attributes) { first, _ in first }
                if stops.isEmpty {
                    for child in g.children where child.name == "stop" {
                        let style = walk.properties(child)
                        guard let t = fraction(child.attributes["offset"] ?? "0"),
                              let a = fraction(style["stop-opacity"] ?? child.attributes["stop-opacity"] ?? "1"),
                              let rgb = linearStop(style["stop-color"] ?? "black") else { return nil }
                        let offset = max(stops.last?.offset ?? 0, min(t, 1))
                        stops.append(.init(offset: offset, linear: rgb, alpha: GlassRender.sat(a)))
                    }
                }
                next = walk.reference(g.attributes["href"] ?? g.attributes["xlink:href"])
            }
            guard !stops.isEmpty, attributes["gradientTransform"] == nil,
                  (attributes["spreadMethod"] ?? "pad") == "pad" else { return nil }
            let user = attributes["gradientUnits"] == "userSpaceOnUse"
            func coordinate(_ key: String, _ axis: Int, _ fallback: String) -> Float? {
                let raw = attributes[key] ?? fallback
                guard let v = fraction(raw) else { return nil }
                if user && !raw.hasSuffix("%") { return v }
                let box = user ? view : frame
                return box[axis] + v * box[axis + 2]
            }
            if node.name == "radialGradient" {
                guard attributes["fx"] == nil, attributes["fy"] == nil, attributes["fr"] == nil,
                      let cx = coordinate("cx", 0, "50%"), let cy = coordinate("cy", 1, "50%"),
                      let r = fraction(attributes["r"] ?? "50%"), r > 0 else { return nil }
                let center = SIMD2(cx, cy)
                let radii: SIMD2<Float>
                if user {
                    let diagonal = sqrtf((view.z * view.z + view.w * view.w) * 0.5)
                    let relative = attributes["r"]?.hasSuffix("%") ?? true
                    radii = .init(repeating: relative ? diagonal * r : r)
                } else {
                    radii = SIMD2(frame.z, frame.w) * r
                }
                return Drawing.Gradient(start: center, end: center + radii, stops: stops, radial: true)
            }
            guard let x1 = coordinate("x1", 0, "0"), let y1 = coordinate("y1", 1, "0"),
                  let x2 = coordinate("x2", 0, "100%"), let y2 = coordinate("y2", 1, "0") else { return nil }
            return Drawing.Gradient(start: SIMD2(x1, y1), end: SIMD2(x2, y2), stops: stops,
                                    units: user ? .one : SIMD2(frame.z, frame.w))
        }
        var elements = [Drawing.Element]()
        var includesReference = false
        var references = Set<ObjectIdentifier>()
        func visit(_ node: Node, parent: Walk.Inherited, fillOpacity: Float, into output: inout [Drawing.Element],
                   insideMask: Bool = false) -> Bool {
            let attributes = node.attributes
            let style = walk.properties(node)
            let own = walk.inherit(node, parent)
            func value(_ key: String) -> String? { style[key] ?? attributes[key] }
            for key in ["transform", "filter", "mix-blend-mode"] where value(key) != nil {
                return false
            }
            if !insideMask, let mask = value("mask"), mask != "none" {
                guard let target = walk.reference(mask), target.name == "mask",
                      (target.attributes["maskContentUnits"] ?? "userSpaceOnUse") == "userSpaceOnUse",
                      ["x", "y", "width", "height", "transform"].allSatisfy({ target.attributes[$0] == nil }),
                      references.insert(ObjectIdentifier(target)).inserted else { return false }
                defer { references.remove(ObjectIdentifier(target)) }
                let inherited = walk.inherit(target, .init())
                var source = [Drawing.Element](), matte = [Drawing.Element]()
                guard visit(node, parent: parent, fillOpacity: fillOpacity, into: &source, insideMask: true),
                      target.children.allSatisfy({ visit($0, parent: inherited, fillOpacity: 1, into: &matte) })
                else { return false }
                let alpha = (walk.properties(target)["mask-type"] ?? target.attributes["mask-type"]) == "alpha"
                output.append(.masked(source, mask: matte, alpha: alpha))
                return true
            }
            if value("clip-path") != nil && node.name != "rect" { return false }
            switch node.name {
            case "defs", "style", "title", "desc", "metadata", "linearGradient", "radialGradient",
                 "pattern", "mask", "clipPath", "marker", "a", "switch":
                return true
            case "svg", "g", "use", "symbol":
                guard let opacity = fraction(value("opacity") ?? "1") else { return false }
                var inherited = fillOpacity
                if let raw = value("fill-opacity") {
                    guard let alpha = fraction(raw) else { return false }
                    inherited = GlassRender.sat(alpha)
                }
                let children: [Node]
                if node.name == "use" {
                    guard let target = walk.reference(attributes["href"] ?? attributes["xlink:href"]),
                          length(value("x") ?? "0") == 0, length(value("y") ?? "0") == 0 else { return false }
                    if target.name == "svg" {
                        includesReference = true
                        return true
                    }
                    guard references.insert(ObjectIdentifier(node)).inserted else { return false }
                    children = [target]
                } else {
                    children = node.children
                }
                defer { if node.name == "use" { references.remove(ObjectIdentifier(node)) } }
                let viewport = node !== root && node.name == "svg"
                if !viewport && opacity >= 1 {
                    return children.allSatisfy { visit($0, parent: own, fillOpacity: inherited, into: &output) }
                }
                var group = [Drawing.Element]()
                guard children.allSatisfy({ visit($0, parent: own, fillOpacity: inherited, into: &group) }) else { return false }
                if viewport {
                    guard value("viewBox") == nil, length(value("x") ?? "0") == 0, length(value("y") ?? "0") == 0,
                          let width = length(value("width")), let height = length(value("height")) else { return false }
                    for child in group {
                        guard case .shape(let shape) = child else { return false }
                        let r = shape.frame, d = shape.strokeWidth / 2
                        guard r.x >= d, r.y >= d, r.x + r.z + d <= width, r.y + r.w + d <= height else { return false }
                    }
                    if opacity >= 1 {
                        output.append(contentsOf: group)
                        return true
                    }
                }
                if !group.isEmpty { output.append(.group(group, opacity: max(0, opacity))) }
                return true
            case "image":
                guard let link = attributes["href"] ?? attributes["xlink:href"],
                      link.hasPrefix("data:image/png;base64,"),
                      let x = length(value("x") ?? "0"), let y = length(value("y") ?? "0"),
                      let w = length(value("width")), let h = length(value("height")),
                      let opacity = fraction(value("opacity") ?? "1"),
                      let png = Data(base64Encoded: String(link.dropFirst("data:image/png;base64,".count))),
                      let image = try? IconComposerCompiler.decodePNG(png) else { return false }
                guard w > 0, h > 0 else { return true }
                let fit = value("preserveAspectRatio") ?? "xMidYMid meet"
                guard ["xMidYMid", "xMidYMid meet", "none"].contains(fit) else { return false }
                let scale = min(w / Float(image.width), h / Float(image.height))
                let dw = fit == "none" ? w : scale * Float(image.width)
                let dh = fit == "none" ? h : scale * Float(image.height)
                let r = SIMD4(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh)
                let texture = Drawing.Bitmap(width: image.width, height: image.height, pixels: image.pixels,
                                             opacity: GlassRender.sat(opacity))
                output.append(.shape(.init(frame: r, ellipse: false, paint: .bitmap(texture))))
                return true
            case "rect", "circle", "ellipse", "line", "text", "polygon", "polyline", "path": break
            default: return false
            }
            let frame: SIMD4<Float>
            var path: IconPath?
            var stroke: IconStroke?
            if node.name == "text" {
                guard own.stroke == "none", value("text-anchor") == nil, value("dx") == nil, value("dy") == nil,
                      value("font-weight") == nil, value("font-style") == nil,
                      ["serif", "Times New Roman", "Times"].contains(value("font-family") ?? "serif"),
                      let x = length(value("x") ?? "0"), let y = length(value("y") ?? "0"),
                      let size = length(value("font-size") ?? "16"),
                      node.children.allSatisfy({ $0.name == "tspan" && $0.children.isEmpty &&
                          $0.attributes.keys.allSatisfy { $0 == "fill" || $0 == "stroke" } }) else { return false }
                let string = node.text + node.children.map { $0.text + $0.tail }.joined()
                guard let outline = IconText.outline(string, origin: SIMD2(x, y), size: size, family: value("font-family") ?? "serif"),
                      let r = outline.frame else { return false }
                path = outline
                // Include one sampling pixel plus the maximum growth of the
                // glyph on each axis. These bounds drive the glass gradient.
                let dilation = min(0.3, size * 0.0158)
                let xInset = 1 + dilation, yInset = 1 + 2 * dilation
                frame = SIMD4(r.x - xInset, r.y - yInset, r.z + 2 * xInset, r.w + 2 * yInset)
            } else if ["line", "polygon", "polyline", "path"].contains(node.name) {
                guard (value("fill-rule") ?? "nonzero") == "nonzero" else { return false }
                let points: [SIMD2<Float>]?
                var closed = node.name == "polygon"
                if node.name == "line" {
                    guard let x = length(value("x1") ?? "0"), let y = length(value("y1") ?? "0"),
                          let u = length(value("x2") ?? "0"), let v = length(value("y2") ?? "0") else { return false }
                    points = [.init(x, y), .init(u, v)]
                } else {
                    let isPath = node.name == "path"
                    guard let raw = value(isPath ? "d" : "points"),
                          let parsed = IconPath.parse(raw, commands: isPath) else { return false }
                    points = parsed.points
                    closed = closed || parsed.closed
                    if parsed.points == nil || (parsed.points?.count ?? 0) > 2 { path = parsed.fill }
                }
                if let points, points.count < 2 { return true }
                if own.stroke != "none" {
                    guard let points, value("stroke-dasharray") == nil, value("vector-effect") == nil,
                          (value("stroke-linecap") ?? "butt") == "butt", (value("stroke-linejoin") ?? "miter") == "miter",
                          let width = length(own.strokeWidth ?? "1"), let limit = length(value("stroke-miterlimit") ?? "4"),
                          let line = IconStroke(points: points, width: width, closed: closed, miterLimit: limit) else { return false }
                    stroke = line
                }
                if let path, let bounds = path.fillFrame {
                    frame = bounds
                } else if let stroke {
                    frame = stroke.frame
                } else {
                    return true
                }
            } else if node.name == "rect" {
                guard value("rx") == nil, value("ry") == nil,
                      let x = length(value("x") ?? "0"), let y = length(value("y") ?? "0"),
                      let w = length(value("width")), let h = length(value("height")) else { return false }
                if let clip = value("clip-path") {
                    guard let def = walk.reference(clip), def.name == "clipPath",
                          def.attributes["transform"] == nil, def.attributes["clipPathUnits"] != "objectBoundingBox",
                          def.children.count == 1, let box = def.children.first, box.name == "rect",
                          box.attributes["transform"] == nil, box.attributes["rx"] == nil, box.attributes["ry"] == nil,
                          own.stroke == "none", !own.fill.hasPrefix("url("),
                          let u = length(box.attributes["x"] ?? "0"), let v = length(box.attributes["y"] ?? "0"),
                          let cw = length(box.attributes["width"]), let ch = length(box.attributes["height"]) else { return false }
                    let left = max(x, u), top = max(y, v)
                    frame = SIMD4(left, top, min(x + w, u + cw) - left, min(y + h, v + ch) - top)
                } else {
                    frame = SIMD4(x, y, w, h)
                }
            } else {
                guard let cx = length(value("cx") ?? "0"), let cy = length(value("cy") ?? "0"),
                      let rx = length(value("rx") ?? value("r")), let ry = length(value("ry") ?? value("r")) else {
                    return false
                }
                frame = SIMD4(cx - rx, cy - ry, 2 * rx, 2 * ry)
            }
            guard frame.z > 0, frame.w > 0 else { return true }
            guard let opacity = fraction(value("opacity") ?? "1") else { return false }
            func paint(_ raw: String, alpha: Float, stroke: Bool = false) -> Drawing.Paint? {
                if raw == "none" { return nil }
                let src = raw.lowercased() == "currentcolor" ? own.color ?? "black" : raw
                let fill = !stroke && walk.unsupportedFill(src) ? "black" : src
                if fill.hasPrefix("url("), let target = walk.reference(fill) {
                    if target.name == "pattern" {
                        let tile = target.attributes
                        guard tile["patternUnits"] == "userSpaceOnUse", tile["patternTransform"] == nil,
                              (tile["patternContentUnits"] ?? "userSpaceOnUse") == "userSpaceOnUse",
                              tile["viewBox"] == nil, target.children.count == 1,
                              let box = target.children.first, box.name == "rect",
                              let x = length(tile["x"] ?? "0"), let y = length(tile["y"] ?? "0"),
                              let w = length(tile["width"]), w > 0, let h = length(tile["height"]), h > 0,
                              references.insert(ObjectIdentifier(target)).inserted else { return nil }
                        defer { references.remove(ObjectIdentifier(target)) }
                        var items = [Drawing.Element]()
                        guard visit(box, parent: walk.inherit(target, .init()), fillOpacity: 1, into: &items),
                              items.count == 1, case .shape(let cell) = items[0],
                              case .solid(var color) = cell.paint else { return nil }
                        color.w *= GlassRender.sat(opacity) * GlassRender.sat(alpha)
                        return .pattern(.init(tile: SIMD4(x, y, w, h), rect: cell.frame, color: color))
                    }
                    if target.name.hasSuffix("Gradient"), target.children.isEmpty,
                       target.attributes["href"] == nil, target.attributes["xlink:href"] == nil {
                        return .solid(.zero)
                    }
                    guard opacity == 1, alpha == 1, let ramp = gradient(target, frame: frame) else { return nil }
                    return .gradient(ramp)
                }
                var paintAlpha: Float = 1
                if fill.contains("/") || fill.lowercased().hasPrefix("rgba") || fill.lowercased().hasPrefix("hsla") {
                    guard fill.hasSuffix(")"),
                          let channel = fill.dropLast().split(whereSeparator: { $0 == "/" || $0 == "," }).last,
                          let a = fraction(channel.trimmingCharacters(in: .whitespaces)) else { return nil }
                    paintAlpha = GlassRender.sat(a)
                }
                guard !(fill.hasPrefix("#") && [5, 9].contains(fill.count)),
                      let solid = color(fill, byteHue: true), solid.components.allSatisfy(\.isFinite) else { return nil }
                let c = solid.components.map(Float.init)
                var rgb = (c[0], c[1], c[2])
                if solid.colorSpaceID == 3 { rgb = GlassRender.convert(rgb, GlassRender.p3ToSRGB) }
                let h = IconColorPipeline.half
                let a = GlassRender.sat(opacity) * GlassRender.sat(alpha) * paintAlpha
                return .solid(SIMD4(h(rgb.0), h(rgb.1), h(rgb.2), h(a)))
            }
            if let line = stroke {
                guard let amount = fraction(own.strokeOpacity ?? "1"),
                      let color = paint(own.stroke, alpha: amount, stroke: true) else { return false }
                if let path {
                    guard let alpha = fraction(value("fill-opacity") ?? String(fillOpacity)) else { return false }
                    let fill = paint(own.fill, alpha: alpha)
                    guard own.fill == "none" || fill != nil else { return false }
                    output.append(.shape(.init(frame: frame, ellipse: false, paint: fill, path: path)))
                }
                output.append(.shape(.init(frame: line.frame, ellipse: false, paint: color, stroke: line)))
                return true
            }
            var alpha = fillOpacity
            if let raw = value("fill-opacity") {
                guard let a = fraction(raw) else { return false }
                alpha = a
            }
            let fill = paint(own.fill, alpha: alpha)
            guard own.fill == "none" || fill != nil else { return false }
            let ellipse = node.name == "circle" || node.name == "ellipse"
            output.append(.shape(.init(frame: frame, ellipse: ellipse, paint: fill, path: path)))
            if own.stroke != "none" {
                guard value("stroke-dasharray") == nil, value("vector-effect") == nil,
                      (value("stroke-linejoin") ?? "miter") == "miter",
                      let width = length(own.strokeWidth ?? "1"), width >= 0 else { return false }
                guard width > 0 else { return true }
                guard let amount = fraction(own.strokeOpacity ?? "1"),
                      let stroke = paint(own.stroke, alpha: amount, stroke: true) else { return false }
                output.append(.shape(.init(frame: frame, ellipse: ellipse, paint: stroke, strokeWidth: width)))
            }
            return true
        }
        guard visit(root, parent: .init(), fillOpacity: 1, into: &elements) else { return nil }
        return Drawing(viewBox: view, elements: elements, includesReference: includesReference)
    }

    // MARK: - Document

    final class Node {
        let name: String
        var qualifiedName: String
        let attributes: [String: String]
        var children: [Node] = []
        var text = ""
        var tail = ""
        var overrides = ""
        var replaceFill = false
        var tint: String?
        var stop: SIMD4<Double>?

        init(name: String, attributes: [String: String]) {
            qualifiedName = name
            self.name = name.split(separator: ":").last.map(String.init) ?? name
            self.attributes = attributes
        }

        /// Preserve mixed text, namespaces and non-paint styles when passing
        /// an adjusted copy to librsvg. XMLParser has already decoded entities.
        func svg(mask: Bool = false, tinted: Bool = false) -> Data {
            var xml = ""
            func escape(_ value: String) -> String {
                value.replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
                    .replacingOccurrences(of: "\"", with: "&quot;")
            }
            func write(_ node: Node) {
                xml += "<" + node.qualifiedName
                var attributes = node.attributes
                var style = node.overrides
                if mask && node.replaceFill { style += ";fill:white !important" }
                if tinted, let gray = node.tint { style += ";stop-color:\(gray) !important" }
                if !style.isEmpty { attributes["style", default: ""] += style }
                for (key, value) in attributes { xml += " \(key)=\"\(escape(value))\"" }
                xml += ">" + escape(node.text)
                node.children.forEach(write)
                xml += "</" + node.qualifiedName + ">" + escape(node.tail)
            }
            write(self)
            return Data(xml.utf8)
        }

        var classes: [Substring] { attributes["class"]?.split(whereSeparator: \.isWhitespace) ?? [] }
    }

    private final class TreeBuilder: NSObject, XMLParserDelegate {
        var root: Node?
        private var stack: [Node] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            let node = Node(name: name, attributes: attributes)
            if let parent = stack.last { parent.children.append(node) } else { root = node }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            stack.removeLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if let last = stack.last?.children.last { last.tail += string }
            else { stack.last?.text += string }
        }

        func parser(_ parser: XMLParser, foundCDATA data: Data) {
            self.parser(parser, foundCharacters: String(decoding: data, as: UTF8.self))
        }
    }

    // MARK: - Walk

    /// `text` paints its own fill; its `tspan`s don't count.
    private static let shapes: Set = ["rect", "circle", "ellipse", "line", "polyline", "polygon", "path", "text"]
    /// The only elements walked into: not `a`, `switch`, `defs`, `clipPath`,
    /// `mask`, `pattern` or `marker`.
    private static let containers: Set = ["svg", "g", "symbol"]

    private struct Walk {
        let ids: [String: Node]
        let sheet: StyleSheet

        struct Inherited {
            var fill = "black"
            var stroke = "none"
            var color: String?
            var strokeWidth: String?
            var strokeOpacity: String?
        }

        func colors(_ root: Node) -> [Color] {
            var out: [Color] = []
            func walk(_ node: Node, _ parent: Inherited) {
                let own = inherit(node, parent)
                if shapes.contains(node.name) {
                    node.replaceFill = own.fill == "none"
                    out += paint(own.fill, color: own.color) + paint(own.stroke, color: own.color)
                } else if node.name == "use" {
                    // A `<use>` of a shape counts; of a `<symbol>` it doesn't.
                    guard let target = reference(node.attributes["href"] ?? node.attributes["xlink:href"]),
                          shapes.contains(target.name) else { return }
                    let shown = inherit(target, own)
                    out += paint(shown.fill, color: shown.color) + paint(shown.stroke, color: shown.color)
                } else if containers.contains(node.name) {
                    for child in node.children { walk(child, own) }
                }
            }
            walk(root, Inherited())
            return out
        }

        func inherit(_ node: Node, _ parent: Inherited) -> Inherited {
            let properties = properties(node)
            func value(_ key: String, _ inherited: String?) -> String? {
                guard let value = properties[key] else { return inherited }
                return value == "inherit" ? inherited : value
            }
            return Inherited(fill: value("fill", parent.fill) ?? "black", stroke: value("stroke", parent.stroke) ?? "none",
                             color: value("color", parent.color), strokeWidth: value("stroke-width", parent.strokeWidth),
                             strokeOpacity: value("stroke-opacity", parent.strokeOpacity))
        }

        /// The element "#id" (or "url(#id)") names.
        func reference(_ link: String?) -> Node? {
            guard let link, let hash = link.firstIndex(of: "#") else { return nil }
            let id = link[link.index(after: hash)...].prefix { $0 != ")" }
            return ids[String(id).trimmingCharacters(in: .whitespaces)]
        }

        /// Style attribute over attributes over the style sheet.
        func properties(_ node: Node) -> [String: String] {
            var out = sheet.declarations(for: node)
            // Stops use presentation attributes and inline style only.
            if node.name == "stop" { out.removeValue(forKey: "stop-color") }
            for key in ["fill", "stroke", "color", "stop-color", "stroke-width", "stroke-opacity"] {
                if let value = node.attributes[key] { out[key] = value.trimmingCharacters(in: .whitespaces) }
            }
            if let style = node.attributes["style"] { out.merge(StyleSheet.declarations(style)) { $1 } }
            return out
        }

        // The lightness check can accept a color that the renderer paints
        // black, e.g. #ffffff00. Apply the same rule to both drawing paths.
        func unsupportedFill(_ value: String) -> Bool {
            let lower = value.lowercased()
            if lower.allSatisfy(\.isLetter), !["none", "currentcolor", "inherit"].contains(lower) {
                return SVGPaints.namedColors[lower] == nil
            }
            return (lower.hasPrefix("color(") && lower.contains("/"))
                || (lower.hasPrefix("#") && [5, 9].contains(lower.count))
                || (lower.hasPrefix("url(") && reference(value) == nil)
        }

        /// A sheet cannot override a presentation attribute in Icon Composer.
        /// Pin the resolved paint inline so librsvg cannot reapply its own
        /// selector ordering. Leave geometry, opacity and line styles alone.
        func overrides(_ node: Node, paint: [String: String], hasCSS: Bool) -> String {
            if node.name == "a" || node.name == "switch" { return ";display:none !important" }
            if node.name == "use", reference(node.attributes["href"] ?? node.attributes["xlink:href"])?.name == "svg" {
                return ";display:none !important"
            }
            if node.name == "tspan" { return ";fill:inherit !important;stroke:inherit !important" }
            var style = ""
            for key in ["display", "visibility"] where node.attributes[key] != nil || paint[key] != nil {
                style += key == "display" ? ";display:inline !important" : ";visibility:visible !important"
            }
            for key in ["color", "fill", "stroke", "stop-color"] {
                let stop = key == "stop-color"
                if stop && node.name != "stop" { continue }
                let value = paint[key] ?? (stop ? "black" : "inherit")
                let lower = value.lowercased()
                let draw: String
                if lower.hasPrefix("color(") || lower.hasPrefix("hsl(") {
                    draw = SVGPaints.rasterColor(lower) ?? value
                } else if key == "fill", unsupportedFill(value) {
                    draw = "black"
                } else {
                    draw = value
                }
                if hasCSS || draw != value { style += ";\(key):\(draw) !important" }
            }
            return style
        }

        /// Interpolate premultiplied stop colors. librsvg interpolates straight
        /// RGB and alpha separately. Subdivide only where those curves diverge.
        func premultiply(_ gradient: Node) -> Bool {
            struct Stop {
                var t, a: Double
                var color: SIMD4<Double> // RGB and the gray for the tinted appearance
            }
            func fraction(_ text: String) -> Double? {
                let v = text.hasSuffix("%") ? Double(text.dropLast()).map { $0 / 100 } : Double(text)
                guard let v, v.isFinite else { return nil }
                return min(1, max(0, v))
            }
            func read(_ node: Node) -> Stop? {
                let p = properties(node)
                guard let t = fraction(node.attributes["offset"] ?? "0"),
                      let a = fraction(p["stop-opacity"] ?? node.attributes["stop-opacity"] ?? "1"),
                      let rgb = node.stop ?? (p["stop-color"] == nil ? .zero : nil) else { return nil }
                return Stop(t: t, a: a, color: rgb)
            }
            var children: [Node] = []
            func insert(_ stop: Stop, name: String) {
                let c = stop.color
                let node = Node(name: name, attributes: ["offset": String(stop.t)])
                node.overrides = ";stop-opacity:\(stop.a) !important;stop-color:\(rgb(c)) !important"
                node.tint = rgb(SIMD4(repeating: c.w))
                children.append(node)
            }
            func between(_ l: Stop, _ r: Stop, _ name: String) {
                guard l.a != r.a, l.color != r.color, l.t < r.t else { return }
                if l.a == 0 { insert(Stop(t: l.t, a: 0, color: r.color), name: name); return }
                if r.a == 0 { insert(Stop(t: r.t, a: 0, color: l.color), name: name); return }
                // Error is t(1-t) Δalpha Δcolor, maximal at the midpoint.
                // Keep it below a quarter of one 8-bit level before rasterization.
                let difference = (l.color - r.color) * (l.a - r.a)
                guard max(difference.max(), -difference.min()) * 255 > 1 else { return }
                let color = (l.color * l.a + r.color * r.a) / (l.a + r.a)
                let m = Stop(t: (l.t + r.t) / 2, a: (l.a + r.a) / 2, color: color)
                between(l, m, name)
                insert(m, name: name)
                between(m, r, name)
            }
            var last: Stop?
            for node in gradient.children {
                if node.name == "stop" {
                    let stop = read(node)
                    if let last, let stop { between(last, stop, node.qualifiedName) }
                    last = stop
                }
                children.append(node)
            }
            guard children.count != gradient.children.count else { return false }
            gradient.children = children
            return true
        }

        func paint(_ value: String, color: String?) -> [Color] {
            let value = value.trimmingCharacters(in: .whitespaces)
            let lower = value.lowercased()
            if lower == "none" { return [] }
            if lower == "currentcolor" { return color.flatMap(SVGPaints.color).map { [$0] } ?? [] }
            if lower.hasPrefix("url(") {
                guard let close = value.firstIndex(of: ")") else { return [] }
                if let target = reference(String(value[...close])) {
                    return target.name.hasSuffix("Gradient") ? stops(target) : []
                }
                let fallback = value[value.index(after: close)...].trimmingCharacters(in: .whitespaces)
                return fallback.isEmpty ? [] : paint(fallback, color: color)
            }
            return SVGPaints.color(value).map { [$0] } ?? []
        }

        /// The stops of a gradient and of every gradient its href chain names.
        func stops(_ gradient: Node) -> [Color] {
            var out: [Color] = []
            var seen: Set<ObjectIdentifier> = []
            var next: Node? = gradient
            while let node = next, node.name.hasSuffix("Gradient"), seen.insert(ObjectIdentifier(node)).inserted {
                for stop in node.children where stop.name == "stop" {
                    let properties = properties(stop)
                    let value = properties["stop-color"] ?? "black"
                    out += value.lowercased() == "currentcolor" ? paint(value, color: properties["color"])
                        : SVGPaints.color(value).map { [$0] } ?? []
                }
                next = reference(node.attributes["href"] ?? node.attributes["xlink:href"])
            }
            return out
        }
    }

    // MARK: - Style sheet

    /// The rules of the SVG's `<style>` elements, as actool 27.3 reads them
    /// (probes): a selector is one tag, `.class` or `#id`; a selector of
    /// several parts counts by its last one, whatever the parts before it
    /// match (`h .a` and `g > .a` are `.a`; `g>.a` is one part and left out).
    /// Lists work. Compounds (`rect.a`, `.a.b`), `*`, attribute selectors and
    /// pseudo-classes are left out. Unlike CSS, a tag rule wins over an id
    /// rule, which wins over a class rule; of class rules the one for the
    /// class written last in the `class` attribute wins, and of rules for one
    /// selector the later.
    struct StyleSheet {
        enum Selector: Equatable {
            case className(Substring), id(Substring), tag(Substring)
        }

        var rules: [(selector: Selector, declarations: [String: String])] = []

        init(_ text: String) {
            var css = text
            while let open = css.range(of: "/*") {
                let close = css.range(of: "*/", range: open.upperBound..<css.endIndex)
                css.removeSubrange(open.lowerBound..<(close?.upperBound ?? css.endIndex))
            }
            for block in css.split(separator: "}") {
                let parts = block.split(separator: "{", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let declarations = Self.declarations(String(parts[1]))
                for selector in parts[0].split(separator: ",") {
                    guard let selector = Self.selector(selector) else { continue }
                    rules.append((selector, declarations))
                }
            }
        }

        private static func selector(_ text: Substring) -> Selector? {
            guard let last = text.split(whereSeparator: \.isWhitespace).last,
                  last.allSatisfy({ $0.isLetter || $0.isNumber || "-_.#".contains($0) }) else { return nil }
            let name = last.dropFirst()
            switch last.first {
            case ".": return name.isEmpty || name.contains(where: { ".#".contains($0) }) ? nil : .className(name)
            case "#": return name.isEmpty || name.contains(where: { ".#".contains($0) }) ? nil : .id(name)
            default: return last.contains(where: { ".#".contains($0) }) ? nil : .tag(last)
            }
        }

        static func declarations(_ text: String) -> [String: String] {
            var out: [String: String] = [:]
            for item in text.split(separator: ";") {
                let kv = item.split(separator: ":", maxSplits: 1)
                guard kv.count == 2 else { continue }
                var value = kv[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if let important = value.range(of: "!important") { value = String(value[..<important.lowerBound]) }
                out[kv[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
                    = value.trimmingCharacters(in: .whitespaces)
            }
            return out
        }

        func declarations(for node: Node) -> [String: String] {
            var out: [String: String] = [:]
            var selectors = node.classes.map(Selector.className)
            if let id = node.attributes["id"] { selectors.append(.id(Substring(id))) }
            selectors.append(.tag(Substring(node.name)))
            for selector in selectors {
                for rule in rules where rule.selector == selector { out.merge(rule.declarations) { $1 } }
            }
            return out
        }
    }

    // MARK: - Colors

    private static func rgb(_ c: SIMD4<Double>) -> String {
        func byte(_ v: Double) -> Int { Int((v * 255).rounded()) }
        return "rgb(\(byte(c.x)),\(byte(c.y)),\(byte(c.z)))"
    }

    private static func linearStop(_ value: String) -> SIMD3<Float>? {
        guard !value.contains("/"), !value.lowercased().hasPrefix("rgba"), !value.lowercased().hasPrefix("hsla"),
              let color = color(value, byteHue: true), color.components.allSatisfy(\.isFinite) else { return nil }
        let c = color.components.map(Float.init)
        return IconColorPipeline.gradientStop(.init(c[0], c[1], c[2]), displayP3: color.colorSpaceID == 3)
    }

    private static func stopColor(_ value: String) -> SIMD4<Double>? {
        guard let c = linearStop(value) else { return nil }
        let y = 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
        func gamma(_ x: Float) -> Double { Double(GlassRender.toGamma(GlassRender.sat(x))) }
        return SIMD4(gamma(c.x), gamma(c.y), gamma(c.z), gamma(y))
    }

    /// The rasterizer accepts color() without a slash alpha and interprets
    /// the hue of hsl() as a byte. A hue of 120 draws (0, 255, 210).
    private static func rasterColor(_ value: String) -> String? {
        if value.contains("/") { return value.hasPrefix("color(") ? "black" : nil }
        guard let color = color(value, byteHue: true), color.components.allSatisfy(\.isFinite) else { return nil }
        let c = color.components.map(Float.init)
        var rgb = (c[0], c[1], c[2])
        if color.colorSpaceID == 3 { rgb = GlassRender.convert(rgb, GlassRender.p3ToSRGB) }
        let bytes = [rgb.0, rgb.1, rgb.2].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "rgb(\(bytes[0]),\(bytes[1]),\(bytes[2]))"
    }

    /// A CSS color: `#rgb`, `#rrggbb` (with or without alpha), `rgb()`,
    /// `rgba()`, `hsl()`, `hsla()`, `color(display-p3 …)`, `color(srgb …)`
    /// and the CSS names but `rebeccapurple`. Alpha is left out, as actool leaves it out (black at
    /// opacity 0 still counts). nil for `transparent` and what isn't a color.
    static func color(_ text: String) -> Color? { color(text, byteHue: false) }

    private static func color(_ text: String, byteHue: Bool) -> Color? {
        let text = text.trimmingCharacters(in: .whitespaces).lowercased()
        func rgb(_ r: Double, _ g: Double, _ b: Double, space: UInt8 = 1) -> Color {
            Color(colorSpaceID: space, components: [r, g, b].map { min(max($0, 0), 1) } + [1])
        }
        if text.hasPrefix("#") {
            let hex = Array(text.dropFirst())
            guard hex.allSatisfy(\.isHexDigit) else { return nil }
            func digits(_ i: Int, _ n: Int) -> Double {
                Double(Int(String(hex[i..<i + n]), radix: 16)!) / (n == 1 ? 15 : 255)
            }
            switch hex.count {
            case 3, 4: return rgb(digits(0, 1), digits(1, 1), digits(2, 1))
            case 6, 8: return rgb(digits(0, 2), digits(2, 2), digits(4, 2))
            default: return nil
            }
        }
        guard let open = text.firstIndex(of: "("), text.hasSuffix(")") else {
            return namedColors[text].flatMap { color("#" + $0) }
        }
        let function = text[..<open]
        let arguments = text[text.index(after: open)..<text.index(before: text.endIndex)]
            .split { $0 == "," || $0 == "/" || $0.isWhitespace }.map(String.init)
        func number(_ s: String, percentScale: Double = 1) -> Double? {
            s.hasSuffix("%") ? Double(s.dropLast()).map { $0 / 100 * percentScale } : Double(s)
        }
        switch function {
        case "rgb", "rgba":
            guard arguments.count >= 3 else { return nil }
            let c = arguments.prefix(3).map { s in s.hasSuffix("%") ? number(s) : Double(s).map { $0 / 255 } }
            guard let r = c[0], let g = c[1], let b = c[2] else { return nil }
            return rgb(r, g, b)
        case "hsl", "hsla":
            guard arguments.count >= 3, let h = Double(arguments[0].replacingOccurrences(of: "deg", with: "")),
                  let s = number(arguments[1]), let l = number(arguments[2]) else { return nil }
            let degrees = byteHue ? min(max(h, 0), 255) * 360 / 255 : h
            func f(_ n: Double) -> Double {
                let k = (n + degrees / 30).truncatingRemainder(dividingBy: 12)
                return l - s * min(l, 1 - l) * max(-1, min(k - 3, 9 - k, 1))
            }
            return rgb(f(0), f(8), f(4))
        case "color":
            guard arguments.count >= 4, let r = number(arguments[1]), let g = number(arguments[2]),
                  let b = number(arguments[3]) else { return nil }
            switch arguments[0] {
            case "display-p3": return rgb(r, g, b, space: 3)
            case "srgb": return rgb(r, g, b)
            default: return nil
            }
        default:
            return nil
        }
    }

    /// The CSS named colors, but `rebeccapurple`, which actool 27.3 doesn't know.
    static let namedColors: [String: String] = {
        let table = """
        aliceblue f0f8ff antiquewhite faebd7 aqua 00ffff aquamarine 7fffd4 azure f0ffff beige f5f5dc
        bisque ffe4c4 black 000000 blanchedalmond ffebcd blue 0000ff blueviolet 8a2be2 brown a52a2a
        burlywood deb887 cadetblue 5f9ea0 chartreuse 7fff00 chocolate d2691e coral ff7f50 cornflowerblue 6495ed
        cornsilk fff8dc crimson dc143c cyan 00ffff darkblue 00008b darkcyan 008b8b darkgoldenrod b8860b
        darkgray a9a9a9 darkgreen 006400 darkgrey a9a9a9 darkkhaki bdb76b darkmagenta 8b008b
        darkolivegreen 556b2f darkorange ff8c00 darkorchid 9932cc darkred 8b0000 darksalmon e9967a
        darkseagreen 8fbc8f darkslateblue 483d8b darkslategray 2f4f4f darkslategrey 2f4f4f darkturquoise 00ced1
        darkviolet 9400d3 deeppink ff1493 deepskyblue 00bfff dimgray 696969 dimgrey 696969 dodgerblue 1e90ff
        firebrick b22222 floralwhite fffaf0 forestgreen 228b22 fuchsia ff00ff gainsboro dcdcdc
        ghostwhite f8f8ff gold ffd700 goldenrod daa520 gray 808080 green 008000 greenyellow adff2f grey 808080
        honeydew f0fff0 hotpink ff69b4 indianred cd5c5c indigo 4b0082 ivory fffff0 khaki f0e68c lavender e6e6fa
        lavenderblush fff0f5 lawngreen 7cfc00 lemonchiffon fffacd lightblue add8e6 lightcoral f08080
        lightcyan e0ffff lightgoldenrodyellow fafad2 lightgray d3d3d3 lightgreen 90ee90 lightgrey d3d3d3
        lightpink ffb6c1 lightsalmon ffa07a lightseagreen 20b2aa lightskyblue 87cefa lightslategray 778899
        lightslategrey 778899 lightsteelblue b0c4de lightyellow ffffe0 lime 00ff00 limegreen 32cd32
        linen faf0e6 magenta ff00ff maroon 800000 mediumaquamarine 66cdaa mediumblue 0000cd mediumorchid ba55d3
        mediumpurple 9370db mediumseagreen 3cb371 mediumslateblue 7b68ee mediumspringgreen 00fa9a
        mediumturquoise 48d1cc mediumvioletred c71585 midnightblue 191970 mintcream f5fffa mistyrose ffe4e1
        moccasin ffe4b5 navajowhite ffdead navy 000080 oldlace fdf5e6 olive 808000 olivedrab 6b8e23
        orange ffa500 orangered ff4500 orchid da70d6 palegoldenrod eee8aa palegreen 98fb98 paleturquoise afeeee
        palevioletred db7093 papayawhip ffefd5 peachpuff ffdab9 peru cd853f pink ffc0cb plum dda0dd
        powderblue b0e0e6 purple 800080 red ff0000 rosybrown bc8f8f royalblue 4169e1
        saddlebrown 8b4513 salmon fa8072 sandybrown f4a460 seagreen 2e8b57 seashell fff5ee sienna a0522d
        silver c0c0c0 skyblue 87ceeb slateblue 6a5acd slategray 708090 slategrey 708090 snow fffafa
        springgreen 00ff7f steelblue 4682b4 tan d2b48c teal 008080 thistle d8bfd8 tomato ff6347
        turquoise 40e0d0 violet ee82ee wheat f5deb3 white ffffff whitesmoke f5f5f5 yellow ffff00
        yellowgreen 9acd32
        """
        let tokens = table.split(whereSeparator: \.isWhitespace)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: tokens.count, by: 2).map {
            (String(tokens[$0]), String(tokens[$0 + 1]))
        })
    }()
}

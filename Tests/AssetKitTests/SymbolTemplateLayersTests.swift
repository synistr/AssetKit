import Foundation
import Testing
@testable import AssetKit

/// An editor-saved template (the IceCubes rocket, written by Inkscape):
/// relative path commands and three weight layers of one size class. Apple's
/// actool embeds each layer with a viewBox equal to the bounds of ALL path
/// points, control points included, and keys the layers by weight.
@Suite("Symbol template layers")
struct SymbolTemplateLayersTests {
    private let template = """
    <svg xmlns="http://www.w3.org/2000/svg" version="1.1">
      <g id="Guides">
        <line id="Baseline-S" x1="0" x2="9" y1="30" y2="30"/>
        <line id="Capline-S" x1="0" x2="9" y1="20" y2="20"/>
      </g>
      <g id="Symbols">
        <g id="Ultralight-S"><path d="m 10,20 c 5,0 10,5 10,10 l -20,0 z"/></g>
        <g id="Regular-S"><path d="m 10,20 c 5,0 10,5 10,10 l -20,0 z"/></g>
        <g id="Black-S"><path d="m 10,20 c 5,0 10,5 10,10 l -20,0 z"/></g>
      </g>
    </svg>
    """

    @Test("Layers are keyed by the weight in their id")
    func weights() throws {
        let parsed = try SymbolTemplate.parse(Data(template.utf8), asset: "rocket", filename: "rocket.svg")
        #expect(parsed.layers.map(\.weight) == [1, 4, 9])
        #expect(parsed.layers.map(\.sizeClass) == [1, 1, 1])
    }

    @Test("Relative commands accumulate from the current point and control points count")
    func relativeBounds() throws {
        let parsed = try SymbolTemplate.parse(Data(template.utf8), asset: "rocket", filename: "rocket.svg")
        let b = SymbolTemplate.bounds(of: parsed.layers[1].children)
        // Points: (10,20); controls (15,20) (20,25); end (20,30); l -20,0 -> (0,30); z returns to (10,20).
        #expect(b.minX == 0)
        #expect(b.maxX == 20)
        #expect(b.minY == 20)
        #expect(b.maxY == 30)
    }

    private func bounds(ofPath d: String) throws -> SymbolTemplate.Bounds {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg"><g id="Guides">
        <line id="Baseline-S" y1="30"/><line id="Capline-S" y1="20"/></g>
        <g id="Symbols"><g id="Regular-S"><path d="\(d)"/></g></g></svg>
        """
        let parsed = try SymbolTemplate.parse(Data(svg.utf8), asset: "arc", filename: "arc.svg")
        return SymbolTemplate.bounds(of: parsed.layers[0].children)
    }

    @Test("A semicircle arc reaches the top of its ellipse, not just its end points")
    func semicircleArc() throws {
        // Sweep 1 runs from 180 degrees through 270 (the top, y = 0 in SVG's y-down space) to 360.
        func near(_ b: SymbolTemplate.Bounds, _ x0: Double, _ x1: Double, _ y0: Double, _ y1: Double) -> Bool {
            abs(b.minX - x0) < 1e-9 && abs(b.maxX - x1) < 1e-9 && abs(b.minY - y0) < 1e-9 && abs(b.maxY - y1) < 1e-9
        }
        #expect(near(try bounds(ofPath: "M0 10 A10 10 0 0 1 20 10"), 0, 20, 0, 10))
        #expect(near(try bounds(ofPath: "M0 10 A10 10 0 0 0 20 10"), 0, 20, 10, 20))
        #expect(near(try bounds(ofPath: "m0 10 a10 10 0 0 1 20 0"), 0, 20, 0, 10))
    }

    @Test("A large arc takes the center that gives the long way round")
    func largeArc() throws {
        // From (0,10) to (10,0), radius 10, large arc, sweep 1: center (0,0), angles 90 to 360 degrees.
        let b = try bounds(ofPath: "M0 10 A10 10 0 1 1 10 0")
        #expect(abs(b.minX + 10) < 1e-9 && abs(b.maxX - 10) < 1e-9)
        #expect(abs(b.minY + 10) < 1e-9 && abs(b.maxY - 10) < 1e-9)
    }

    private func layer(_ layerTransform: String, _ content: String) throws -> SymbolTemplate.Layer {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg"><g id="Guides">
        <line id="Baseline-S" y1="30"/><line id="Capline-S" y1="20"/></g>
        <g id="Symbols"><g id="Regular-S" transform="\(layerTransform)">\(content)</g></g></svg>
        """
        return try SymbolTemplate.parse(Data(svg.utf8), asset: "scaled", filename: "scaled.svg").layers[0]
    }

    private func expect(_ b: SymbolTemplate.Bounds, _ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) {
        #expect(abs(b.minX - x0) < 1e-9 && abs(b.minY - y0) < 1e-9 && abs(b.maxX - x1) < 1e-9 && abs(b.maxY - y1) < 1e-9)
    }

    /// Generated templates draw each layer on a small grid and scale it up:
    /// `translate(1120 1159) scale(4.6)` around a 24-unit icon.
    @Test("A layer's own scale sizes the drawing", arguments: [
        "translate(100 50) scale(4)", "translate(100, 50) scale(4, 4)", "matrix(4 0 0 4 100 50)",
    ])
    func layerScale(transform: String) throws {
        let layer = try layer(transform, #"<path d="M2 3 L12 3 L12 23 Z"/>"#)
        #expect(layer.translation == (100, 50))
        let b = SymbolTemplate.bounds(of: layer)
        expect(b, 8, 12, 48, 92)
        let svg = String(decoding: SymbolTemplate.rewrittenSVG(layer: layer, bounds: b, scale: 0.17), as: UTF8.self)
        #expect(svg.contains(#"viewBox="0 0 6.8 13.6""#))
        #expect(svg.contains(#"<g id="s" transform="matrix(0.68 0 0 0.68 -1.36 -2.04)"><path d="M2 3L12 3L12 23Z"/>"#))
    }

    @Test("A translate-only layer is written as before")
    func translateOnly() throws {
        let layer = try layer("translate(100 50)", #"<g id="n" transform="translate(1 2)"><path d="M2 3 L12 23"/></g>"#)
        let b = SymbolTemplate.bounds(of: layer)
        expect(b, 3, 5, 13, 25)
        let svg = String(decoding: SymbolTemplate.rewrittenSVG(layer: layer, bounds: b, scale: 0.17), as: UTF8.self)
        #expect(svg.contains(#"<g id="s" transform="matrix(0.17 0 0 0.17 -0.51 -0.85)"><g id="n" transform="translate(1, 2)">"#))
    }

    @Test("A nested group's scale, and the stroke it widens, count and survive the rewrite")
    func nestedScale() throws {
        let layer = try layer(
            "scale(2)", #"<g id="n" transform="translate(10 0) scale(3)" stroke="black" stroke-width="2"><path d="M0 0 L5 5"/></g>"#)
        let b = SymbolTemplate.bounds(of: layer)
        // Path: 6x scale, moved by 2 * 10. Stroke: half of 2, times 6.
        expect(b, 14, -6, 56, 36)
        let svg = String(decoding: SymbolTemplate.rewrittenSVG(layer: layer, bounds: b, scale: 0.17), as: UTF8.self)
        #expect(svg.contains(#"transform="translate(10 0) scale(3)""#))
    }

    /// The drawing Apple's actool (Xcode 27.3) embeds for these templates, byte for byte.
    @Test("Scaled layers are written as Apple's actool writes them", arguments: [
        ("translate(1120 1159) scale(4.6)", #"<path d="M2 4L22 4L22 20L2 20Z"/>"#,
         #"viewBox="0 0 15.64 12.512"><g id="s" transform="matrix(0.782 0 0 0.782 -1.564 -3.128)">"#),
        ("matrix(4.6 0 0 4.6 1120 1159)", #"<path d="M2 4L22 4L22 20L2 20Z"/>"#,
         #"viewBox="0 0 15.64 12.512"><g id="s" transform="matrix(0.782 0 0 0.782 -1.564 -3.128)">"#),
        ("translate(1120 1159) scale(4.6 3)", #"<path d="M2 4L22 4L22 20L2 20Z"/>"#,
         #"viewBox="0 0 15.64 8.16"><g id="s" transform="matrix(0.782 0 0 0.51 -1.564 -2.04)">"#),
        ("translate(1120 1159)", #"<g id="n" transform="translate(5 3) scale(4)"><path d="M2 4L22 4L22 20L2 20Z"/></g>"#,
         #"viewBox="0 0 13.6 10.88"><g id="s" transform="matrix(0.17 0 0 0.17 -2.21 -3.23)">"#),
        ("translate(1120 1159)", #"<path d="M2 4L22 4L22 20L2 20Z" transform="translate(5 3) scale(4)"/>"#,
         #"viewBox="0 0 13.6 10.88"><g id="s" transform="matrix(0.17 0 0 0.17 -2.21 -3.23)">"#),
        ("translate(1120 1159)", #"<path d="M10 20L90 20L90 60L10 60Z" transform="rotate(90 50 50)"/>"#,
         #"viewBox="0 0 6.8 13.6"><g id="s" transform="matrix(0.17 0 0 0.17 -6.8 -1.7)">"#),
        ("translate(1120 1159) scale(4.6)",
         #"<g id="n" stroke="black" stroke-width="2"><path d="M2 4L22 4L22 20L2 20Z"/></g>"#,
         #"viewBox="0 0 17.204 14.076"><g id="s" transform="matrix(0.782 0 0 0.782 -0.782 -2.346)">"#),
    ])
    func appleOutput(transform: String, content: String, head: String) throws {
        let layer = try layer(transform, content)
        let svg = SymbolTemplate.rewrittenSVG(layer: layer, bounds: SymbolTemplate.bounds(of: layer), scale: 0.17)
        #expect(String(decoding: svg, as: UTF8.self) == """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg version="1.1" \(head)\(content)</g></svg>

        """)
    }

    @Test("A rotation about a point keeps that point in place")
    func rotation() throws {
        let layer = try layer("translate(0 0)", #"<path transform="rotate(90 10 10)" d="M10 10 L20 10"/>"#)
        expect(SymbolTemplate.bounds(of: layer), 10, 10, 10, 20)
    }
}

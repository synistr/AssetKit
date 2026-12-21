import Foundation
import Testing
@testable import AssetKit

/// Pixels of the pre-rendered (flat) icon against the same icons compiled by Apple's actool 27.3
/// (Xcode 27.3), read from its Assets.car. Apple's output carries ±1 from its ICC conversion.
@Suite("Icon Composer pre-render")
struct FlatIconTests {
    typealias C = IconComposerCompiler

    static let p3Red = "display-p3:1.00000,0.00000,0.00000,1.00000"
    static let p3Green = "display-p3:0.00000,1.00000,0.00000,1.00000"
    static let p3Blue = "display-p3:0.00000,0.00000,1.00000,1.00000"
    static let p3Yellow = "display-p3:1.00000,1.00000,0.00000,1.00000"

    /// A 1024 px layer image, `color` inside the square 212...811, clear around it.
    static func square(_ color: (UInt8, UInt8, UInt8) = (255, 255, 255)) -> C.LoadedImage {
        var pixels = [C.Pixel](repeating: C.Pixel(), count: 1024 * 1024)
        for y in 212..<812 {
            for x in 212..<812 { pixels[y * 1024 + x] = C.Pixel(r: color.0, g: color.1, b: color.2, a: 255) }
        }
        return C.LoadedImage(width: 1024, height: 1024, pixels: pixels)
    }

    /// The pre-render of an icon with `fill` and one group holding `layer` (no glass, shadow or
    /// translucency unless `group` says so), as RGB rows.
    static func render(fill: Any, layer: [String: Any]? = nil, group: [String: Any] = [:], image: C.LoadedImage = square(),
                       appearance: Appearance? = nil) throws -> (Int, Int) -> [Int] {
        var groups: [[String: Any]] = []
        if let layer {
            let base: [String: Any] = ["image-name": "shape.png", "name": "shape", "glass": false]
            let plain: [String: Any] = ["layers": [base.merging(layer) { $1 }],
                                        "shadow": ["kind": "none", "opacity": 0], "translucency": ["enabled": false, "value": 0]]
            groups.append(plain.merging(group) { $1 })
        }
        let model = try C.parseModel(["groups": groups, "fill": fill])
        let bgra = C.render(model: model, images: ["shape.png": image], appearance: appearance)
        return { x, y in let i = (y * 1024 + x) * 4; return [Int(bgra[i + 2]), Int(bgra[i + 1]), Int(bgra[i])] }
    }

    static func near(_ pixel: [Int], _ expected: [Int], within tolerance: Int = 2) -> Bool {
        zip(pixel, expected).allSatisfy { abs($0 - $1) <= tolerance }
    }

    @Test("A gradient background mixes its stops in extended sRGB, Display P3 ones unclipped", arguments: [
        ([p3Red, p3Green], [74, 101, 0]),
        (["srgb:1.00000,0.00000,0.00000,1.00000", "srgb:0.00000,0.00000,1.00000,1.00000"], [127, 0, 128]),
    ])
    func gradientBackground(stops: [String], apple: [Int]) throws {
        let pixel = try Self.render(fill: ["linear-gradient": stops])
        #expect(Self.near(pixel(512, 512), apple), "\(pixel(512, 512))")
    }

    @Test("A half-transparent layer blends in extended sRGB", arguments: [
        (p3Red, p3Green, [74, 101, 0]),
        (p3Blue, p3Yellow, [127, 127, 89]),
        ("srgb:1.00000,0.00000,0.00000,1.00000", "srgb:0.00000,1.00000,0.00000,1.00000", [126, 128, 0]),
    ])
    func halfTransparentLayer(color: String, background: String, apple: [Int]) throws {
        let pixel = try Self.render(fill: ["solid": background], layer: ["fill": ["solid": color], "opacity": 0.5])
        #expect(Self.near(pixel(512, 512), apple), "\(pixel(512, 512))")
    }

    @Test("Tinted grays an image by its sRGB values and a fill by its own components", arguments: [
        (nil, [54, 54, 54]),
        (p3Red, [54, 54, 54]),
        (p3Green, [183, 183, 183]),
        ("display-p3:0.20000,0.60000,0.60000,1.00000", [131, 131, 131]),
    ] as [(String?, [Int])])
    func tinted(color: String?, apple: [Int]) throws {
        let layer: [String: Any] = color.map { ["fill": ["solid": $0]] } ?? [:]
        let pixel = try Self.render(fill: ["solid": "display-p3:0.00000,0.00000,0.00000,1.00000"], layer: layer,
                                    image: Self.square((255, 0, 0)), appearance: .tinted)
        #expect(Self.near(pixel(512, 512), apple), "\(pixel(512, 512))")
    }

    @Test("An automatic-gradient background is RenderBox's: lighter at the top, or darker at the bottom for a light color",
          arguments: [
        ("display-p3:0.30000,0.30000,0.30000,1.00000", [[118, 118, 118], [98, 98, 98], [76, 77, 76], [76, 77, 76]]),
        ("display-p3:0.00000,0.00000,0.00000,1.00000", [[47, 47, 47], [25, 25, 24], [0, 0, 0], [0, 0, 0]]),
        ("srgb:0.12549,0.25098,0.37647,1.00000", [[70, 100, 130], [52, 83, 114], [32, 64, 96], [32, 64, 95]]),
        ("display-p3:0.50000,0.25000,0.10000,1.00000", [[175, 103, 63], [157, 82, 37], [138, 59, 9], [138, 59, 8]]),
        ("display-p3:0.80000,0.80000,0.80000,1.00000", [[204, 205, 204], [202, 202, 202], [192, 192, 192], [184, 184, 183]]),
        ("display-p3:1.00000,1.00000,1.00000,1.00000", [[255, 255, 255], [253, 253, 253], [240, 240, 240], [230, 230, 229]]),
        ("display-p3:0.60000,0.80000,1.00000,1.00000", [[139, 206, 255], [136, 204, 255], [122, 195, 251], [113, 188, 244]]),
    ])
    func automaticGradientBackground(color: String, apple: [[Int]]) throws {
        let pixel = try Self.render(fill: ["automatic-gradient": color])
        for (y, expected) in zip([150, 400, 700, 900], apple) {
            #expect(Self.near(pixel(512, y), expected), "row \(y): \(pixel(512, y))")
        }
    }
}

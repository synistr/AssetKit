import Foundation
import Testing
@testable import AssetKit

/// Scratch, never committed: compiles every .icon in $PROBES into $PROBES_OUT/<name>/Assets.car, as the probe
/// workflow does with Apple's actool (iphoneos, iPhone and iPad).
@Suite("Probe compile")
struct ProbeCompile {
    @Test func compileProbes() async throws {
        guard let dir = ProcessInfo.processInfo.environment["PROBES"],
              let out = ProcessInfo.processInfo.environment["PROBES_OUT"] else { return }
        let fm = FileManager.default
        let empty = URL(fileURLWithPath: out).appendingPathComponent("empty.xcassets")
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        try Data(#"{"info":{"author":"xcode","version":1}}"#.utf8).write(to: empty.appendingPathComponent("Contents.json"))
        for item in try fm.contentsOfDirectory(atPath: dir).sorted() where item.hasSuffix(".icon") {
            let name = String(item.dropLast(5))
            let target = URL(fileURLWithPath: out).appendingPathComponent(name)
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            do {
                let result = try await XCAssetCompiler(deploymentTarget: "18.0").compile(
                    catalog: empty, appIconName: name,
                    iconComposer: .init(name: name, directory: URL(fileURLWithPath: dir).appendingPathComponent(item),
                                        idioms: ["iphone", "ipad"]))
                try result.carData.write(to: target.appendingPathComponent("Assets.car"))
            } catch {
                try Data("\(error)".utf8).write(to: target.appendingPathComponent("error.txt"))
            }
        }
    }
}

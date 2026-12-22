import Foundation
import Metal

enum Failure: Error { case unavailable, badData, encode, render, outputExists }
let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let data = try Data(contentsOf: cwd.appendingPathComponent("witness.bin"))
guard !data.isEmpty, data.count % 32 == 0, data.count <= 256 * 64 * 32 else { throw Failure.badData }
guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue(),
      let input = data.withUnsafeBytes({ gpu.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
else { throw Failure.unavailable }
print("GPU",gpu.name,"edges",data.count/32)
let source = try String(contentsOf: cwd.appendingPathComponent("edges.metal"), encoding: .utf8)
let lib = try gpu.makeLibrary(source: source, options: nil)
func run(_ mode: String, _ formats: [MTLPixelFormat], _ accumulating: Bool) throws {
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = lib.makeFunction(name: "edgeVertex")
    descriptor.fragmentFunction = lib.makeFunction(name: accumulating ? "sumEdges":"details")
    let render = MTLRenderPassDescriptor()
    var textures = [MTLTexture]()
    for (i, format) in formats.enumerated() {
        let color = descriptor.colorAttachments[i]!
        color.pixelFormat = format
        color.isBlendingEnabled = accumulating
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .one
        let config = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: 256, height: 64, mipmapped: false)
        config.usage = .renderTarget
        config.storageMode = .shared
        guard let texture = gpu.makeTexture(descriptor: config) else { throw Failure.unavailable }
        textures.append(texture)
        let att = render.colorAttachments[i]!
        att.texture = texture
        att.loadAction = .clear
        att.storeAction = .store
        att.clearColor = MTLClearColorMake(0,0,0,0)
    }
    let pipeline = try gpu.makeRenderPipelineState(descriptor: descriptor)
    guard let cb = queue.makeCommandBuffer(), let e = cb.makeRenderCommandEncoder(descriptor: render) else { throw Failure.encode }
    e.setRenderPipelineState(pipeline)
    e.setVertexBuffer(input, offset: 0, index: 0)
    var flag: UInt32 = accumulating ? 1:0
    e.setVertexBytes(&flag, length: 4, index: 1)
    e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: data.count/32)
    e.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    if let error = cb.error { throw error }
    guard cb.status == .completed else { throw Failure.render }
    for (i,texture) in textures.enumerated() {
        let stride = texture.pixelFormat == .rg16Float ? 4 : texture.pixelFormat == .rg32Float ? 8 : 16
        var output = Data(count: 256*64*stride)
        output.withUnsafeMutableBytes {
            texture.getBytes($0.baseAddress!, bytesPerRow: 256*stride, from: MTLRegionMake2D(0,0,256,64), mipmapLevel: 0)
        }
        let url = cwd.appendingPathComponent("\(mode)-\(i).bin")
        try output.write(to: url, options: .withoutOverwriting)
        print(url.lastPathComponent,output.count)
    }
}
try run("terms", [.rgba32Float, .rgba32Float], false)
try run("narrow", [.rg16Float], true)
try run("wide", [.rg32Float], true)

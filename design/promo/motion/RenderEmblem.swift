import Foundation
import Metal

// swiftc -O RenderEmblem.swift -o /tmp/roost-emblem
// /tmp/roost-emblem Emblem.metal | ffmpeg -f rawvideo -pixel_format rgba -video_size 1152x896 -framerate 30 -i - -c:v prores_ks -profile:v 4 -pix_fmt yuva444p10le emblem.mov
let width = 1152, height = 896
guard CommandLine.arguments.count == 2, let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
    throw NSError(domain: "Roost GPU renderer unavailable", code: 1)
}
let source = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let library = try gpu.makeLibrary(source: source, options: nil)
let pipeline = try gpu.makeComputePipelineState(function: library.makeFunction(name: "film")!)
let count = width * height * 4
let pixels = gpu.makeBuffer(length: count, options: .storageModeShared)!
for frame in 0..<144 {
    try autoreleasepool {
        var info = SIMD4<Float>(Float(width), Float(height), Float(frame)/30, 0)
        let command = queue.makeCommandBuffer()!
        let encoder = command.makeComputeCommandEncoder()!
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(pixels, offset: 0, index: 0)
        encoder.setBytes(&info, length: MemoryLayout.size(ofValue: info), index: 1)
        encoder.dispatchThreads(MTLSize(width: width,height: height,depth: 1), threadsPerThreadgroup: MTLSize(width: 16,height: 8,depth: 1))
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        try FileHandle.standardOutput.write(contentsOf: Data(bytesNoCopy: pixels.contents(), count: count, deallocator: .none))
    }
}

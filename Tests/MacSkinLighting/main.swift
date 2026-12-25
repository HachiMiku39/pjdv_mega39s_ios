// Run with the path to a patched Mac MetalCache/b-… directory.
import Foundation
import Metal

guard CommandLine.arguments.count == 2, let device = MTLCreateSystemDefaultDevice() else {
  fatalError("The test requires a Mac with Metal and a staged Mac shader cache directory.")
}
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
let queue = device.makeCommandQueue()!
let lights: [SIMD3<Float>] = [
  .zero, .one, .init(0.1, 0.5, 0.9), .init(1.3, 0.55, 0.2), .init(3, 3, 3), .init(0, 0, 1),
  .init(0.02, 0.02, 0.02),
]
let samples = 2049
for k in ["90852c50e9f95f0f", "0d90f1c8c28b24fc"] {
  let src = try String(contentsOf: dir.appendingPathComponent(k + "_b.metallib"), encoding: .utf8)
  _ = try device.makeLibrary(source: src, options: nil)
  let start = src.range(of: "const float3 pjdvKey =")!.lowerBound
  // Execute the actual staged math. Only the descriptor and input registers
  // are supplied by the test kernel. No copy of either guest shader is stored.
  let finish = src.range(of: " += pjdvSkinBounce.x;", range: start..<src.endIndex)!.lowerBound
  let snippet = src[start..<finish].split(separator: "\n", omittingEmptySubsequences: false)
    .dropLast().joined(separator: "\n")
    .replacingOccurrences(of: "(*spvDescriptorSet0.fp_c4)._m0[14].xyz", with: "key")
  let kernel = """
    #include <metal_stdlib>
    using namespace metal;
    kernel void checkSkin(constant float3 &key [[buffer(0)]],device float4 *o [[buffer(1)]],uint n [[thread_position_in_grid]]) {
        const float3 pjdvDiffuse = float3(float(n)/1024.0f);
        \(snippet)
        const float3 old = pjdvFill + pjdvLift * float3(1.02f, 0.94f, 0.74f) *
            smoothstep(0.0f, 0.18f, pjdvY);
        float3 delta = pjdvSkinBounce - old;
        o[n] = float4(pjdvDiffuse + pjdvSkinBounce, max(max(pjdvLift.r,pjdvLift.g),pjdvLift.b));
        o[n + \(samples)] = float4(delta, pjdvY);
    }
    """
  let lib = try device.makeLibrary(source: kernel, options: nil)
  let p = try device.makeComputePipelineState(function: lib.makeFunction(name: "checkSkin")!)
  let out = device.makeBuffer(length: samples * 2 * 16, options: .storageModeShared)!
  var worst: Float = 1
  // Test the neutral input ramp under seven key lights including blackout,
  // deep blue, warm, dim and overbright. Output must remain ordered.
  for var key in lights {
    let buf = queue.makeCommandBuffer()!
    let e = buf.makeComputeCommandEncoder()!
    e.setComputePipelineState(p)
    e.setBytes(&key, length: 16, index: 0)
    e.setBuffer(out, offset: 0, index: 1)
    e.dispatchThreads(
      .init(width: samples, height: 1, depth: 1),
      threadsPerThreadgroup: .init(width: 32, height: 1, depth: 1))
    e.endEncoding()
    buf.commit()
    buf.waitUntilCompleted()
    precondition(buf.status == .completed)
    let a = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: samples * 2)
    var last: Float = 0
    for i in 0..<samples {
      let s = a[i]
      let delta = a[i + samples]
      for c in 0..<3 {
        precondition(delta[c] >= -0.00001 && delta[c] <= 0.12670)
        if i == 0 || i >= 1536 { precondition(abs(delta[c]) < 0.00001) }
        if i == 384 && key == .one { precondition(delta[c] > 0.055) }
      }
      let y = 0.2126 * s.x + 0.7152 * s.y + 0.0722 * s.z
      let t = Float(i) / 1024
      precondition(y.isFinite && s.w >= 0 && s.w <= 0.22223)
      precondition(s.x >= t && s.y >= t && s.z >= t)
      if i == 0 || i >= 1536 { precondition(s.x == t && s.y == t && s.z == t) }
      if i > 0 { worst = min(worst, (y - last) * 1024) }
      last = y
    }
  }
  print(
    device.name, k, samples * lights.count, "grayscale ramp samples, min output luminance slope",
    worst)
  precondition(worst > 0)
}

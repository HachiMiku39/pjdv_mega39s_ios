import Foundation
import Metal

// Run on a Mac with the original and the staged 3018065550fbd346_b.metallib files.
// The inputs are local. Texture, camera parameters and vertex shader are synthetic.
precondition(CommandLine.arguments.count == 3, "expected original and staged MSL paths")
let device = MTLCreateSystemDefaultDevice()!
let queue = device.makeCommandQueue()!
let vertex = """
  struct PVVertex { float4 pos [[position]]; float4 uv [[user(locn0)]]; };
  vertex PVVertex sampleVS(uint n [[vertex_id]]) {
      float2 pt = float2((n<<1)&2, n&2);
      return {float4(pt*2.0f-1.0f,0,1),float4(pt,0,1)};
  }
  """
func buffer(_ size: Int) -> MTLBuffer {
  device.makeBuffer(length: size, options: .storageModeShared)!
}
let depth = device.makeTexture(
  descriptor: MTLTextureDescriptor.texture2DDescriptor(
    pixelFormat: .r32Float, width: 1920, height: 1080, mipmapped: false))!
var data = (0..<(1920 * 1080)).map { idx -> Float in
  let z = UInt32(truncatingIfNeeded: idx) &* 747_796_405 &+ 2_891_336_453
  // Vary the local focus and depth gradient, including areas near zero.
  let band = Float((idx % 1920) / 30) / 64
  return 0.5 + 0.5 * (band + Float(z) / Float(UInt32.max) / 64)
}
depth.replace(
  region: MTLRegionMake2D(0, 0, 1920, 1080), mipmapLevel: 0, withBytes: &data, bytesPerRow: 1920 * 4
)
let tex = MTLTextureDescriptor.texture2DDescriptor(
  pixelFormat: .rg16Float, width: 64, height: 36, mipmapped: false)
tex.usage = [.renderTarget]
tex.storageMode = .shared
let target = device.makeTexture(descriptor: tex)!
let c0 = buffer(4096)
let c3 = buffer(256)
// support_buffer._m5[1].x for this exact revision is the resolution scale.
c0.contents().storeBytes(of: Float(1), toByteOffset: 208, as: Float.self)
let constants = c3.contents().bindMemory(to: Float.self, capacity: 64)
let sd = MTLSamplerDescriptor()
sd.supportArgumentBuffers = true
let sampler = device.makeSamplerState(descriptor: sd)!
func make(_ path: String) throws -> (MTLRenderPipelineState, MTLBuffer) {
  let src = try String(contentsOfFile: path, encoding: .utf8)
  let lib = try device.makeLibrary(source: src + "\n" + vertex, options: nil)
  let pd = MTLRenderPipelineDescriptor()
  pd.vertexFunction = lib.makeFunction(name: "sampleVS")!
  let frag = lib.makeFunction(name: "main0")!
  pd.fragmentFunction = frag
  pd.colorAttachments[0].pixelFormat = .rg16Float
  let pipeline = try device.makeRenderPipelineState(descriptor: pd)
  let ae = frag.makeArgumentEncoder(bufferIndex: 0)
  let args = buffer(ae.encodedLength)
  ae.setArgumentBuffer(args, offset: 0)
  ae.setBuffer(c0, offset: 0, index: 0)
  ae.setBuffer(c3, offset: 0, index: 1)
  ae.setTexture(depth, index: 2)
  ae.setSamplerState(sampler, index: 3)
  return (pipeline, args)
}
let psos = try CommandLine.arguments.dropFirst().map(make)
let pass = MTLRenderPassDescriptor()
pass.colorAttachments[0].texture = target
pass.colorAttachments[0].loadAction = .dontCare
pass.colorAttachments[0].storeAction = .store
func test(_ index: Int, repeatCount: Int) -> ([UInt16], Double) {
  let cb = queue.makeCommandBuffer()!
  let (pso, ab) = psos[index]
  for _ in 0..<repeatCount {
    let e = cb.makeRenderCommandEncoder(descriptor: pass)!
    e.setRenderPipelineState(pso)
    e.setFragmentBuffer(ab, offset: 0, index: 0)
    e.useResource(depth, usage: .read, stages: .fragment)
    e.useResource(c0, usage: .read, stages: .fragment)
    e.useResource(c3, usage: .read, stages: .fragment)
    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    e.endEncoding()
  }
  cb.commit()
  cb.waitUntilCompleted()
  precondition(cb.status == .completed)
  var result = [UInt16](repeating: 0, count: 64 * 36 * 2)
  target.getBytes(&result, bytesPerRow: 64 * 4, from: MTLRegionMake2D(0, 0, 64, 36), mipmapLevel: 0)
  return (result, (cb.gpuEndTime - cb.gpuStartTime) * 1000 / Double(repeatCount))
}
for n in [0, 1, 2, 3, 4, 5, 6, 7, 8, 16, 20, 30] {
  constants[16] = Float(bitPattern: UInt32(n))
  constants[0] = 19.9998
  constants[1] = 0.000166667
  constants[8] = 0.175
  constants[9] = 0.026
  constants[10] = -32
  constants[11] = 1.0
  var reference = [UInt16]()
  for i in psos.indices {
    let (plane, _) = test(i, repeatCount: 1)
    if i == 0 { reference = plane }
    let diff = zip(reference, plane).filter { $0 != $1 }.count
    precondition(diff == 0, "\(n)\t\(i)\t\(diff)")
  }
  if n == 20 || n == 30 {
    precondition(Set(reference).count > 10, "empty or constant target")
    var times = Array(repeating: [Double](), count: psos.count)
    for round in 0..<9 {
      for j in psos.indices {
        let k = (j + round) % psos.count
        times[k].append(test(k, repeatCount: 6).1)
      }
    }
    print("width", n, "median ms", times.map { $0.sorted()[4] }, "unique", Set(reference).count)
  }
}
print("Exact RG16 match on all cases")

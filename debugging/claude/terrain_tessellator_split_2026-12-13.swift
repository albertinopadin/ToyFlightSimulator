// Which diagonal does Metal's tessellator split each terrain cell along? Measured, because it is
// not documented, and terrain collision depends on it: the CPU height query must reproduce the
// two flat triangles the GPU draws per cell (plans/claude/procedural_terrain_collision_2026-12-13.md,
// "Design decisions", "The split of a cell"; TerrainHeightField.cellIsSplitAlongDiagonal00To11).
//
// What it does. It draws a small grid of quad patches top-down into an r32Float texture, with
// the same control-point order as TerrainObject.createControlPoints, the same u/v mix as
// tessellation_vertex (Tessellation.metal), six half-float factors of 4.0 per patch and per-patch
// factors, as TerrainObject and TessellationPipeline set them. Each vertex's "height" is
// column × row of its sample. That value is exact at whole samples, and at a cell's centre the
// two possible splits differ by 0.5, so every pixel says which split its cell was drawn with.
// Nothing from the engine is compiled in: Metal and Foundation only, no app, no window.
//
// Build & run from the repo root (prints to the terminal, writes no files):
//   swiftc -O debugging/claude/terrain_tessellator_split_2026-12-13.swift -o /tmp/terrain_tessellator_split
//   /tmp/terrain_tessellator_split
//
// Expected output (Apple M1 Max, macOS 27.2, 2026-12-13), the same for all three runs
// (pow2 with 2 × 2 patches, integer with 2 × 2 patches, pow2 with one patch):
//
//   row 0: \ \ / /        '\' = split along 00-11 (low x, low z to high x, high z)
//   row 1: \ \ / /        '/' = split along 10-01
//   row 2: / / \ \        rows are z (increasing downwards), columns are x
//   row 3: / / \ \
//
// with "uncovered 0, neither 0, worst error of chosen split 0.0", and a last line
// "RESULT: every cell is split toward the centre of its patch". In words: in the two quadrants of
// a patch where column and row are both in the low half or both in the high half, the split is
// 00-11; in the other two it is 10-01.
//
// If the last line says the rule does NOT hold (the program then exits with status 1), the
// tessellator's triangulation has changed on this machine or OS, and
// TerrainHeightField.cellIsSplitAlongDiagonal00To11 no longer matches what is drawn: wheels will
// float or sink between samples by up to several meters. Re-derive the rule from the printed grid.
//
// Corner names: 00 is a cell's low-x, low-z corner, 10 its high-x, low-z corner, 01 its low-x,
// high-z corner, 11 its high-x, high-z corner. u runs along +x and v along +z inside the cell.

import Metal
import Foundation

let shaderSource = """
#include <metal_stdlib>
using namespace metal;
struct ControlPoint { float3 position [[attribute(0)]]; };
struct VOut { float4 position [[position]]; float height; };
struct Params { float2 size; float2 samplesPerSideMinusOne; };
[[patch(quad, 4)]]
vertex VOut tess_vertex(patch_control_point<ControlPoint> controlPoints [[stage_in]],
                        constant Params &params [[buffer(1)]],
                        float2 patchCoord [[position_in_patch]]) {
    // The mix of tessellation_vertex, unchanged.
    float u = patchCoord.x;
    float v = patchCoord.y;
    float2 top = mix(controlPoints[0].position.xz, controlPoints[1].position.xz, u);
    float2 bottom = mix(controlPoints[3].position.xz, controlPoints[2].position.xz, u);
    float2 interpolated = mix(top, bottom, v);
    float2 positionAcrossTerrain = (interpolated + params.size / 2.0) / params.size;
    float2 sampleCoordinate = positionAcrossTerrain * params.samplesPerSideMinusOne;
    VOut out;
    // Top-down: local x to clip x, local z to clip y.
    out.position = float4(interpolated.x / (params.size.x / 2.0), interpolated.y / (params.size.y / 2.0), 0.5, 1.0);
    // Not a plane: the two splits of a cell interpolate it differently.
    out.height = sampleCoordinate.x * sampleCoordinate.y;
    return out;
}
fragment float4 tess_fragment(VOut in [[stage_in]]) { return float4(in.height, 0, 0, 1); }
"""

struct Params { var size: SIMD2<Float>; var samplesPerSideMinusOne: SIMD2<Float> }

/// TerrainObject.createControlPoints, copied: four points per patch, in this order.
func createControlPoints(patchesH: Int, patchesV: Int, width: Float, height: Float) -> [SIMD3<Float>] {
    var points: [SIMD3<Float>] = []
    let w = 1 / Float(patchesH), h = 1 / Float(patchesV)
    for row in 0..<patchesV {
        for index in 0..<patchesH {
            let column = Float(index)
            let left = w * column, bottom = h * Float(row)
            let right = w * column + w, top = h * Float(row) + h
            points.append([left, 0, top]); points.append([right, 0, top])
            points.append([right, 0, bottom]); points.append([left, 0, bottom])
        }
    }
    return points.map { [$0.x * width - width / 2, 0, $0.z * height - height / 2] }
}

/// The rule the collision code uses (TerrainHeightField.cellIsSplitAlongDiagonal00To11), repeated
/// here so that this file compiles by itself: with 4 cells per patch edge, a cell is split along
/// 00-11 when its column and its row are both in the low half of the patch or both in the high half.
func expectedSplitAlongDiagonal00To11(column: Int, row: Int) -> Bool {
    let cellsPerPatchEdge = 4
    let cellsPerHalfPatch = cellsPerPatchEdge / 2
    return ((column % cellsPerPatchEdge) < cellsPerHalfPatch) == ((row % cellsPerPatchEdge) < cellsPerHalfPatch)
}

/// Draws the patches and prints the split of every cell. Returns true when every cell was drawn
/// with one split only and that split is the expected one.
func run(factor: Float, partition: MTLTessellationPartitionMode, patchesPerSide: Int, label: String) -> Bool {
    let device = MTLCreateSystemDefaultDevice()!
    let library = try! device.makeLibrary(source: shaderSource, options: nil)
    let cellsPerPatch = 4
    let cellsPerSide = patchesPerSide * cellsPerPatch
    let size = Float(cellsPerSide)                        // sample spacing 1
    let pixels = 128 * cellsPerSide                       // 128 pixels per cell
    let controlPoints = createControlPoints(patchesH: patchesPerSide, patchesV: patchesPerSide, width: size, height: size)
    let cpBuffer = device.makeBuffer(bytes: controlPoints, length: MemoryLayout<SIMD3<Float>>.stride * controlPoints.count)!
    let patchCount = patchesPerSide * patchesPerSide
    // MTLQuadTessellationFactorsHalf: four edge factors and two inside factors per patch.
    var factors = [Float16](repeating: Float16(factor), count: patchCount * 6)
    let factorBuffer = device.makeBuffer(bytes: &factors, length: MemoryLayout<Float16>.stride * factors.count)!

    let vd = MTLVertexDescriptor()
    vd.attributes[0].format = .float3; vd.attributes[0].offset = 0; vd.attributes[0].bufferIndex = 0
    vd.layouts[0].stride = MemoryLayout<SIMD3<Float>>.stride
    vd.layouts[0].stepFunction = .perPatchControlPoint

    let pd = MTLRenderPipelineDescriptor()
    pd.vertexDescriptor = vd
    pd.vertexFunction = library.makeFunction(name: "tess_vertex")
    pd.fragmentFunction = library.makeFunction(name: "tess_fragment")
    pd.colorAttachments[0].pixelFormat = .r32Float
    pd.tessellationFactorStepFunction = .perPatch
    pd.maxTessellationFactor = 64
    pd.tessellationPartitionMode = partition
    let pipeline = try! device.makeRenderPipelineState(descriptor: pd)

    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: pixels, height: pixels, mipmapped: false)
    td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
    let target = device.makeTexture(descriptor: td)!
    let rp = MTLRenderPassDescriptor()
    rp.colorAttachments[0].texture = target
    rp.colorAttachments[0].loadAction = .clear
    rp.colorAttachments[0].clearColor = MTLClearColor(red: -1e6, green: 0, blue: 0, alpha: 1)
    rp.colorAttachments[0].storeAction = .store

    let queue = device.makeCommandQueue()!
    let cb = queue.makeCommandBuffer()!
    let enc = cb.makeRenderCommandEncoder(descriptor: rp)!
    enc.setRenderPipelineState(pipeline)
    enc.setCullMode(.none)
    enc.setVertexBuffer(cpBuffer, offset: 0, index: 0)
    var params = Params(size: [size, size], samplesPerSideMinusOne: [Float(cellsPerSide), Float(cellsPerSide)])
    enc.setVertexBytes(&params, length: MemoryLayout<Params>.stride, index: 1)
    enc.setTessellationFactorBuffer(factorBuffer, offset: 0, instanceStride: 0)
    enc.drawPatches(numberOfPatchControlPoints: 4, patchStart: 0, patchCount: patchCount,
                    patchIndexBuffer: nil, patchIndexBufferOffset: 0, instanceCount: 1, baseInstance: 0)
    enc.endEncoding()
    cb.commit(); cb.waitUntilCompleted()

    var data = [Float](repeating: 0, count: pixels * pixels)
    target.getBytes(&data, bytesPerRow: pixels * 4, from: MTLRegionMake2D(0, 0, pixels, pixels), mipmapLevel: 0)

    // Per cell: how many pixels match each split.
    var votes00to11 = [Int](repeating: 0, count: cellsPerSide * cellsPerSide)
    var votes10to01 = [Int](repeating: 0, count: cellsPerSide * cellsPerSide)
    var neither = 0, uncovered = 0
    var worstErrorOfChosen: Float = 0
    for py in 0..<pixels {
        for px in 0..<pixels {
            let value = data[py * pixels + px]
            if value < -1e5 { uncovered += 1; continue }
            // pixel centre -> clip -> sample coordinates (clip y is up; texture row 0 is the top)
            let clipX = (Float(px) + 0.5) / Float(pixels) * 2 - 1
            let clipY = 1 - (Float(py) + 0.5) / Float(pixels) * 2
            let sx = (clipX * size / 2 + size / 2), sz = (clipY * size / 2 + size / 2)
            let column = min(Int(sx), cellsPerSide - 1), row = min(Int(sz), cellsPerSide - 1)
            let u = sx - Float(column), v = sz - Float(row)
            // Stay away from the cell's edges and from both diagonals, where the two splits agree.
            if u < 0.06 || u > 0.94 || v < 0.06 || v > 0.94 || abs(u - v) < 0.06 || abs(u + v - 1) < 0.06 { continue }
            let h00 = Float(column * row), h10 = Float((column + 1) * row)
            let h01 = Float(column * (row + 1)), h11 = Float((column + 1) * (row + 1))
            // The height each split would draw here.
            let along00to11: Float = u >= v ? h00 + (h10 - h00) * u + (h11 - h10) * v : h00 + (h11 - h01) * u + (h01 - h00) * v
            let along10to01: Float = u + v <= 1 ? h00 + (h10 - h00) * u + (h01 - h00) * v : h11 + (h01 - h11) * (1 - u) + (h10 - h11) * (1 - v)
            let error00to11 = abs(value - along00to11), error10to01 = abs(value - along10to01)
            let tolerance: Float = 2e-3
            let idx = row * cellsPerSide + column
            if error00to11 < tolerance && error10to01 >= tolerance { votes00to11[idx] += 1; worstErrorOfChosen = max(worstErrorOfChosen, error00to11) }
            else if error10to01 < tolerance && error00to11 >= tolerance { votes10to01[idx] += 1; worstErrorOfChosen = max(worstErrorOfChosen, error10to01) }
            else { neither += 1 }
        }
    }

    print("== \(label): factor \(factor), \(patchesPerSide) x \(patchesPerSide) patches, \(pixels) px; uncovered \(uncovered), neither \(neither), worst error of chosen split \(worstErrorOfChosen)")
    print("   rows are z (increasing downwards), columns are x. '\\' = split 00-11, '/' = split 10-01, '?' = mixed, '!' = not the expected split")
    var everyCellAsExpected = uncovered == 0 && neither == 0
    for row in 0..<cellsPerSide {
        var line = "   row \(row): "
        for column in 0..<cellsPerSide {
            let idx = row * cellsPerSide + column
            let a = votes00to11[idx], b = votes10to01[idx]
            let expected00to11 = expectedSplitAlongDiagonal00To11(column: column, row: row)
            if a > 0 && b == 0 {
                line += expected00to11 ? "\\ " : "\\! "
                if !expected00to11 { everyCellAsExpected = false }
            } else if b > 0 && a == 0 {
                line += expected00to11 ? "/! " : "/ "
                if expected00to11 { everyCellAsExpected = false }
            } else {
                line += "?(\(a),\(b)) "
                everyCellAsExpected = false
            }
        }
        print(line)
    }
    return everyCellAsExpected
}

// The engine's pipelines use .pow2; .integer and a single patch are here to show that the result
// does not depend on the partition mode or on a patch's neighbours.
let results = [
    run(factor: 4, partition: .pow2, patchesPerSide: 2, label: "pow2"),
    run(factor: 4, partition: .integer, patchesPerSide: 2, label: "integer"),
    run(factor: 4, partition: .pow2, patchesPerSide: 1, label: "pow2, one patch")
]

if results.allSatisfy({ $0 }) {
    print("RESULT: every cell is split toward the centre of its patch (the rule in TerrainHeightField.cellIsSplitAlongDiagonal00To11 holds)")
} else {
    print("RESULT: the rule does NOT hold on this machine: at least one cell is drawn with another split. See the grids above.")
    exit(1)
}

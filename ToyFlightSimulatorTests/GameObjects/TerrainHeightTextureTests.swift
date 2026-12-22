//
//  TerrainHeightTextureTests.swift
//  ToyFlightSimulatorTests
//
//  The height texture of the procedural terrain. `TerrainObject.makeHeightTexture` copies a
//  baked array of heights into a texture, and `TerrainObject.makeProceduralTerrain` builds a
//  terrain around one. The shader reads the texture one texel at a time with
//  `read(uint2(column, row))`, so two things must hold: the texture stores the Floats
//  unchanged, and element `row * samplesPerSide + column` of the array is texel (column, row).
//
//  One test is about the other height source, the image `mountain.png`. Both sources go
//  through the same shader code and differ only in the numbers of the `Terrain` struct, so
//  the image source must be given the numbers that reproduce the shader as it was before.
//
//  The tests under "follow" are the plan's Milestone 4: `TerrainObject.follow` keeps a
//  procedural terrain under a moving point. They check what one call changes: the centre
//  sample, the baked samples, the texture (a new one, with the old one left as it was) and
//  the stored position. `follow` is handed the focus and the floating-origin offset, so no
//  scene is needed. The rule that decides when to recentre is tested without Metal in
//  ProceduralTerrainTests; here it is only checked that `follow` applies it to each axis.
//  The samples a recentred terrain should hold come from `ProceduralTerrain.bakeHeightSamples`,
//  which ProceduralTerrainTests checks against the plan's numbers: `follow` is asked only
//  whether it bakes the right grid.
//
//  The tests under "collision body" are Milestone 3 of
//  plans/claude/procedural_terrain_collision_2026-12-13.md: a procedural terrain carries a
//  `TerrainRigidBody` made from the same samples as its texture, and `follow` hands that body
//  each new bake. TerrainHeightFieldTests and TerrainCollisionTests check without Metal what
//  the body does with its samples. Here it is checked that the body of a real terrain object
//  has the right samples and is at the right place: after `makeProceduralTerrain`, after a
//  recentre and after a floating-origin shift.
//
//  App-hosted only. `makeHeightTexture` needs a Metal device (`Engine.Device`), and building a
//  `TerrainObject` also loads the Quad model and the grass, cliff and snow textures. Nothing
//  here touches `Engine.renderer`, so the host-app launch race does not apply (the header of
//  AfterburnerEmitterTests describes the same pattern).
//
//  The expected heights of the 129 x 129 grid are not copied from the code under test. They
//  are the numbers ProceduralTerrainTests already uses, from Milestone 2 of
//  plans/claude/procedural_terrain_generation_2026-11-22.md. This file is that plan's
//  Milestone 3, part E, and the app-hosted half of its Milestone 4.
//

import Testing
import Metal
@testable import ToyFlightSimulator

@Suite("TerrainObject: the height texture, the two height sources, following a focus and the collision body", .tags(.gameObjects))
struct TerrainHeightTextureTests {

    /// Reads a rectangle of texels back from a texture that stores one Float per texel.
    /// `column` and `row` name the rectangle's first texel. The result is row by row, like the
    /// array the texture was made from.
    ///
    /// The array starts out as NaN (not a number). NaN is not equal to anything, so a texel
    /// that `getBytes` did not write can never pass for a height.
    private func readFloats(from texture: MTLTexture,
                            column: Int,
                            row: Int,
                            width: Int,
                            height: Int) -> [Float] {
        var values = [Float](repeating: .nan, count: width * height)
        let region = MTLRegion(origin: MTLOrigin(x: column, y: row, z: 0),
                               size: MTLSize(width: width, height: height, depth: 1))
        values.withUnsafeMutableBytes { bytes in
            texture.getBytes(bytes.baseAddress!,
                             bytesPerRow: width * MemoryLayout<Float>.stride,
                             from: region,
                             mipmapLevel: 0)
        }
        return values
    }

    @Test("the texture holds the baked samples unchanged, in row order")
    func textureHoldsTheSamplesInRowOrder() throws {
        // A 9 x 9 grid centred on the origin: sample indices -4 ... 4 on both axes.
        let samplesPerSide = 9
        let heightSamples = ProceduralTerrain.bakeHeightSamples(firstSampleIndexX: -4,
                                                                firstSampleIndexZ: -4,
                                                                samplesPerSide: samplesPerSide,
                                                                sampleSpacing: 100,
                                                                params: ProceduralTerrainParameters())
        try #require(heightSamples.count == samplesPerSide * samplesPerSide)
        // The comparison below can only notice rows in the wrong order if the rows differ.
        let firstRow = Array(heightSamples[0..<samplesPerSide])
        let lastRow = Array(heightSamples[(samplesPerSide - 1) * samplesPerSide..<samplesPerSide * samplesPerSide])
        try #require(firstRow != lastRow)

        let heightTexture = TerrainObject.makeHeightTexture(heightSamples: heightSamples,
                                                            samplesPerSide: samplesPerSide)

        #expect(heightTexture.pixelFormat == .r32Float)
        #expect(heightTexture.width == samplesPerSide)
        #expect(heightTexture.height == samplesPerSide)
        #expect(heightTexture.mipmapLevelCount == 1)

        // `==` on purpose, not a tolerance: an r32Float texel is the same 32 bits as the Float
        // it was made from. A wrong bytesPerRow in makeHeightTexture shifts every row after
        // the first, and reversed rows put the last row first. Both fail here.
        let readBack = readFloats(from: heightTexture, column: 0, row: 0,
                                  width: samplesPerSide, height: samplesPerSide)
        #expect(readBack == heightSamples)
    }

    @Test("texel (column, row) holds element row * samplesPerSide + column")
    func texelAtColumnAndRowIsTheMatchingElement() {
        // Every element says where it is: 1000 * row + column. No two are equal, and swapping
        // row and column changes the number (row 7, column 2 is 7002; the swap is 2007).
        let samplesPerSide = 9
        var heightSamples = [Float](repeating: 0, count: samplesPerSide * samplesPerSide)
        for row in 0..<samplesPerSide {
            for column in 0..<samplesPerSide {
                heightSamples[row * samplesPerSide + column] = Float(1000 * row + column)
            }
        }

        let heightTexture = TerrainObject.makeHeightTexture(heightSamples: heightSamples,
                                                            samplesPerSide: samplesPerSide)

        // One texel at a time, addressed the way the shader's read(uint2(column, row)) does.
        let expectedTexels: [(column: Int, row: Int, value: Float)] = [
            (0, 0,    0),
            (8, 0,    8),  // the end of the first row
            (0, 8, 8000),  // the start of the last row
            (2, 7, 7002),
            (7, 2, 2007),
            (8, 8, 8008),
        ]
        for expected in expectedTexels {
            let texel = readFloats(from: heightTexture, column: expected.column, row: expected.row,
                                   width: 1, height: 1)
            #expect(texel == [expected.value],
                    "texel (column \(expected.column), row \(expected.row)) was \(texel)")
        }
    }

    @Test("the procedural grid has one sample for every vertex at the lowest tessellation factor")
    func samplesPerSideMatchesThePatchGrid() {
        // 32 patches of 4 cells, plus 1, because 128 cells in a row have 129 corners.
        #expect(TerrainObject.proceduralSamplesPerSide == 129)
        #expect(TerrainObject.proceduralSamplesPerSide
                == TerrainObject.patchesPerSide * TerrainObject.cellsPerPatchEdgeAtLowestTessellation + 1)
        // An odd count, so that the grid has a middle sample to centre on.
        #expect(TerrainObject.proceduralSamplesPerSide % 2 == 1)
    }

    @Test("a procedural terrain is a 129 x 129 bake centred on the origin, in meters")
    func proceduralTerrainIsABakeCentredOnTheOrigin() throws {
        let samplesPerSide = 129
        let proceduralTerrain = TerrainObject.makeProceduralTerrain(params: ProceduralTerrainParameters(),
                                                                    sideLength: 12_800)

        // 12,800 m across 128 cells.
        #expect(proceduralTerrain.sampleSpacing == 100)
        #expect(proceduralTerrain.centerSampleIndexX == 0)
        #expect(proceduralTerrain.centerSampleIndexZ == 0)
        if case .procedural = proceduralTerrain.heightSource {
            // expected
        } else {
            Issue.record("the height source was \(proceduralTerrain.heightSource), not .procedural")
        }

        // The grid starts at sample index -64 on both axes, which is (-6400, -6400) m, so the
        // origin is the middle sample. The three heights are the plan's Milestone 2 numbers.
        let heightSamples = proceduralTerrain.heightSamples
        try #require(heightSamples.count == samplesPerSide * samplesPerSide)
        let expectedSamples: [(column: Int, row: Int, height: Float, place: String)] = [
            (0,     0, -328.78198, "(-6400, -6400) m, the first sample"),
            (64,   64, -172.99075, "(0, 0) m, the middle sample"),
            (96,  128,  533.9311,  "(3200, 6400) m, in the last row"),
        ]
        for expected in expectedSamples {
            let bakedSample = heightSamples[expected.row * samplesPerSide + expected.column]
            #expect(abs(bakedSample - expected.height) <= 1e-3,
                    "the sample at \(expected.place) was \(bakedSample) m")
        }

        // The texture the terrain is drawn with holds exactly those samples.
        let heightTexture = proceduralTerrain.heightMap
        #expect(heightTexture.pixelFormat == .r32Float)
        try #require(heightTexture.width == samplesPerSide && heightTexture.height == samplesPerSide)
        let readBack = readFloats(from: heightTexture, column: 0, row: 0,
                                  width: samplesPerSide, height: samplesPerSide)
        #expect(readBack == heightSamples)

        // The texture already holds meters, so the shader's decode
        // (heightOffset + texel * heightScale) must leave a texel as it is.
        #expect(proceduralTerrain.terrain.size == [12_800, 12_800])
        #expect(proceduralTerrain.terrain.heightScale == 1)
        #expect(proceduralTerrain.terrain.heightOffset == 0)
    }

    @Test("the image source decodes a texel as the old shader did: (r * 2 - 1) * height")
    func imageSourceKeepsTheOldHeightDecode() {
        // A height of 3 and not the default 1. With 1, a number that should be multiplied by
        // `height` and is not would still pass, and so would one that is multiplied and
        // should not be.
        let height: Float = 3
        let imageTerrain = TerrainObject(size: [8, 8], height: height)
        let terrain = imageTerrain.terrain

        // r is a texel of the image as the shader sees it, from 0 to 1. The shader now
        // computes heightOffset + r * heightScale. Before the procedural source existed it
        // computed (r * 2 - 1) * height. 0.25 and 0.65 are the texel values at which the old
        // shader changed from grass to rock and from rock to snow when height was 1.
        let texelValues: [Float] = [0, 0.25, 0.5, 0.65, 1]
        for texelValue in texelValues {
            let decodedHeight = terrain.heightOffset + texelValue * terrain.heightScale
            let oldDecodedHeight = (texelValue * 2 - 1) * height
            #expect(abs(decodedHeight - oldDecodedHeight) <= 1e-5,
                    "texel \(texelValue) decodes to \(decodedHeight), the old shader gave \(oldDecodedHeight)")
        }

        // The old shader compared the decoded height with these two literals whatever
        // `height` was, and stretched each colour texture once across the terrain.
        #expect(terrain.grassBelowHeight == -0.5)
        #expect(terrain.snowAboveHeight == 0.3)
        #expect(terrain.colorTextureRepeatCount == 1)
        #expect(terrain.size == [8, 8])

        // The image has no grid of samples in meters: no spacing and no baked heights.
        #expect(imageTerrain.sampleSpacing == nil)
        #expect(imageTerrain.heightSamples.isEmpty)
        if case .heightMapImage = imageTerrain.heightSource {
            // expected
        } else {
            Issue.record("the height source was \(imageTerrain.heightSource), not .heightMapImage")
        }
    }

    // MARK: - follow

    /// The terrain the scene builds: 12,800 m on a side, so 129 samples 100 m apart, centred
    /// on sample (0, 0) and stored at the origin.
    private func makeTerrainCentredOnTheOrigin() -> TerrainObject {
        TerrainObject.makeProceduralTerrain(params: ProceduralTerrainParameters(), sideLength: 12_800)
    }

    /// The bake `follow` should hold after it recentres on the given sample: 129 x 129
    /// samples, 100 m apart, with 64 samples on each side of the centre.
    private func bakeCentredOn(sampleIndexX: Int, sampleIndexZ: Int) -> [Float] {
        ProceduralTerrain.bakeHeightSamples(firstSampleIndexX: sampleIndexX - 64,
                                            firstSampleIndexZ: sampleIndexZ - 64,
                                            samplesPerSide: 129,
                                            sampleSpacing: 100,
                                            params: ProceduralTerrainParameters())
    }

    /// Every texel of a 129 x 129 height texture, row by row.
    private func readAllFloats(from heightTexture: MTLTexture) -> [Float] {
        readFloats(from: heightTexture, column: 0, row: 0, width: 129, height: 129)
    }

    @Test("follow changes nothing while the focus is within 400 m of the centre on both axes")
    func followDoesNothingWithinTheThreshold() {
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()
        let textureBefore = proceduralTerrain.heightMap
        let heightSamplesBefore = proceduralTerrain.heightSamples

        // Exactly at the threshold on both axes: 400 m is 4 samples. The height of the focus
        // (750 m) plays no part.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [400, 750, -400], floatingOriginOffset: .zero)

        #expect(proceduralTerrain.centerSampleIndexX == 0)
        #expect(proceduralTerrain.centerSampleIndexZ == 0)
        #expect(proceduralTerrain.getPosition() == float3(0, 0, 0))
        // `===`: the very same texture object, so no bake happened.
        #expect(proceduralTerrain.heightMap === textureBefore)
        #expect(proceduralTerrain.heightSamples == heightSamplesBefore)
    }

    @Test("past the threshold, follow recentres on the nearest patch, bakes that grid and puts a new texture in place")
    func followRecentresAndBakesANewTexture() throws {
        let samplesPerSide = 129
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()
        let oldTexture = proceduralTerrain.heightMap
        let oldHeightSamples = proceduralTerrain.heightSamples
        try #require(oldHeightSamples.count == samplesPerSide * samplesPerSide)

        // X: 1,000.5 m is 10.005 samples; the nearest multiple of 4 is 12.
        // Z: -450 m is -4.5 samples; the nearest multiple of 4 is -4.
        // The two axes get different answers on purpose, so that a mix-up of X and Z fails.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [1000.5, 750, -450], floatingOriginOffset: .zero)

        #expect(proceduralTerrain.centerSampleIndexX == 12)
        #expect(proceduralTerrain.centerSampleIndexZ == -4)
        // No floating-origin shift has happened (the offset is zero), so the stored position
        // is the centre sample's own position: (12 x 100, 0, -4 x 100) m. The terrain's base
        // stays at height 0; the focus's 750 m is not copied.
        #expect(proceduralTerrain.getPosition() == float3(1200, 0, -400))

        // The samples are the bake of the grid around the new centre, and not the old ones.
        let newHeightSamples = proceduralTerrain.heightSamples
        try #require(newHeightSamples.count == samplesPerSide * samplesPerSide)
        #expect(newHeightSamples == bakeCentredOn(sampleIndexX: 12, sampleIndexZ: -4))
        #expect(newHeightSamples != oldHeightSamples)

        // The ground itself did not move. The sample at the world's origin, -172.99075 m in
        // the plan's Milestone 2, was the middle sample (column 64, row 64) of the old grid.
        // The new grid starts at sample index (12 - 64, -4 - 64) = (-52, -68), so the same
        // sample is now at column 0 - (-52) = 52 and row 0 - (-68) = 68, with the same bits.
        let sampleAtTheOriginBefore = oldHeightSamples[64 * samplesPerSide + 64]
        let sampleAtTheOriginAfter = newHeightSamples[68 * samplesPerSide + 52]
        #expect(abs(sampleAtTheOriginBefore - (-172.99075)) <= 1e-3)
        #expect(sampleAtTheOriginAfter.bitPattern == sampleAtTheOriginBefore.bitPattern)

        // A new texture object holds the new samples. The old texture still holds the old
        // ones: frames that were already encoded read it until they finish on the GPU, so
        // `follow` must not write to it.
        let newTexture = proceduralTerrain.heightMap
        #expect(newTexture !== oldTexture)
        #expect(readAllFloats(from: newTexture) == newHeightSamples)
        #expect(readAllFloats(from: oldTexture) == oldHeightSamples)

        // The same focus again: it is now 1.995 and 0.5 samples from the centre, so nothing
        // is baked and the texture stays the same object.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [1000.5, 750, -450], floatingOriginOffset: .zero)
        #expect(proceduralTerrain.heightMap === newTexture)
        #expect(proceduralTerrain.centerSampleIndexX == 12)
        #expect(proceduralTerrain.centerSampleIndexZ == -4)
    }

    @Test("follow recentres only the axis that is past the threshold")
    func followRecentresOnlyTheAxisPastTheThreshold() {
        // X is past the threshold (10.005 samples) and Z is not (3.99 samples).
        let terrainMovedAlongX = makeTerrainCentredOnTheOrigin()
        terrainMovedAlongX.follow(focusPositionInOriginalFrame: [1000.5, 0, 399], floatingOriginOffset: .zero)
        #expect(terrainMovedAlongX.centerSampleIndexX == 12)
        #expect(terrainMovedAlongX.centerSampleIndexZ == 0)
        #expect(terrainMovedAlongX.getPosition() == float3(1200, 0, 0))
        #expect(terrainMovedAlongX.heightSamples == bakeCentredOn(sampleIndexX: 12, sampleIndexZ: 0))

        // The other way round: Z is past the threshold (-10.005 samples; divided by 4 that is
        // -2.50125, which rounds to -3) and X is not (-3.99 samples).
        let terrainMovedAlongZ = makeTerrainCentredOnTheOrigin()
        terrainMovedAlongZ.follow(focusPositionInOriginalFrame: [-399, 0, -1000.5], floatingOriginOffset: .zero)
        #expect(terrainMovedAlongZ.centerSampleIndexX == 0)
        #expect(terrainMovedAlongZ.centerSampleIndexZ == -12)
        #expect(terrainMovedAlongZ.getPosition() == float3(0, 0, -1200))
        #expect(terrainMovedAlongZ.heightSamples == bakeCentredOn(sampleIndexX: 0, sampleIndexZ: -12))
    }

    @Test("after floating-origin shifts, follow stores the centre minus the offset, and bakes the same ground")
    func followStoresThePositionInTheCurrentFrame() {
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()

        // The plan's small example. The focus is at (52,010, 1,200, -17,190) m in the
        // original frame: 520.1 and -171.9 samples, whose nearest multiples of 4 are 520 and
        // -172. The floating origin has shifted by (52,812, 432, -17,640) m in total.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [52_010, 1_200, -17_190],
                                 floatingOriginOffset: [52_812, 432, -17_640])

        #expect(proceduralTerrain.centerSampleIndexX == 520)
        #expect(proceduralTerrain.centerSampleIndexZ == -172)
        // The centre sample is at (52,000, 0, -17,200) m in the original frame. The stored
        // position is in the current frame: that minus the offset. y is -432 because the
        // terrain's base is at height 0 and the origin has moved 432 m up.
        #expect(proceduralTerrain.getPosition() == float3(-812, -432, 440))
        // The offset moves where the terrain is stored, not which ground it shows: the bake
        // depends on the centre sample alone.
        #expect(proceduralTerrain.heightSamples == bakeCentredOn(sampleIndexX: 520, sampleIndexZ: -172))
        #expect(readAllFloats(from: proceduralTerrain.heightMap) == proceduralTerrain.heightSamples)
    }

    @Test("follow does nothing for the image source")
    func followDoesNothingForTheImageSource() {
        let imageTerrain = TerrainObject(size: [8, 8])
        imageTerrain.setPosition(3, 4, 5)
        let textureBefore = imageTerrain.heightMap

        // 100 km from the centre on both axes: a procedural terrain would recentre.
        imageTerrain.follow(focusPositionInOriginalFrame: [100_000, 0, -100_000], floatingOriginOffset: .zero)

        #expect(imageTerrain.heightMap === textureBefore)
        #expect(imageTerrain.getPosition() == float3(3, 4, 5))
        #expect(imageTerrain.centerSampleIndexX == 0)
        #expect(imageTerrain.centerSampleIndexZ == 0)
        #expect(imageTerrain.heightSamples.isEmpty)
    }

    // MARK: - collision body

    /// The ground under a point as the terrain's collision body sees it: its height in meters
    /// and its unit normal. `worldX` and `worldZ` are in the current floating-origin frame.
    private func groundUnder(worldX: Float,
                             worldZ: Float,
                             of terrain: TerrainObject) throws -> (height: Float, normal: float3) {
        let terrainBody = try #require(terrain.rigidBody as? TerrainRigidBody)
        return try #require(terrainBody.surfaceUnder(worldX: worldX, worldZ: worldZ))
    }

    @Test("a procedural terrain carries a static collision body made from the samples it draws")
    func proceduralTerrainCarriesACollisionBody() throws {
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()

        let terrainBody = try #require(proceduralTerrain.rigidBody as? TerrainRigidBody)
        #expect(terrainBody.gameObject === proceduralTerrain)
        #expect(terrainBody.isStatic)
        #expect(terrainBody.samplesPerSide == 129)
        #expect(terrainBody.sampleSpacing == 100)
        #expect(terrainBody.heightSamples == proceduralTerrain.heightSamples)

        // (0, 0) is the middle sample, the number `proceduralTerrainIsABakeCentredOnTheOrigin`
        // expects there. (30, 60) is where the scene starts the jet: a point inside a triangle,
        // so its height is interpolated. The plan gives -172.39 m; the other digits come from a
        // scratch build of ProceduralTerrain.swift and the physics files without the app.
        let groundAtTheOrigin = try groundUnder(worldX: 0, worldZ: 0, of: proceduralTerrain)
        #expect(approxEqual(groundAtTheOrigin.height, -172.99075, tolerance: 1e-3))
        let groundUnderTheJet = try groundUnder(worldX: 30, worldZ: 60, of: proceduralTerrain)
        #expect(approxEqual(groundUnderTheJet.height, -172.39192, tolerance: 1e-3))
    }

    @Test("follow hands the new bake to the collision body, and the ground under a point stays where it was")
    func followHandsTheNewBakeToTheCollisionBody() throws {
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()
        let terrainBody = try #require(proceduralTerrain.rigidBody as? TerrainRigidBody)
        let heightSamplesBefore = terrainBody.heightSamples
        let groundBefore = try groundUnder(worldX: 30, worldZ: 60, of: proceduralTerrain)

        // The centre moves to sample (12, 0), as in followRecentresOnlyTheAxisPastTheThreshold.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [1000.5, 0, 0], floatingOriginOffset: .zero)
        try #require(proceduralTerrain.getPosition() == float3(1200, 0, 0))

        // The same body, with the samples of the new texture.
        #expect(proceduralTerrain.rigidBody === terrainBody)
        #expect(terrainBody.heightSamples != heightSamplesBefore)
        #expect(terrainBody.heightSamples == proceduralTerrain.heightSamples)
        #expect(terrainBody.maxSampleHeight == proceduralTerrain.heightSamples.max())

        // The ground did not move. This needs both halves of a recentre: old samples at the
        // new position, or new samples at the old one, are another piece of ground 1,200 m
        // away. Not `==`: the point's place in the grid is computed from another centre and
        // rounds differently (the plan measured at most 0.0004 m).
        let groundAfter = try groundUnder(worldX: 30, worldZ: 60, of: proceduralTerrain)
        #expect(approxEqual(groundAfter.height, groundBefore.height, tolerance: 1e-3))
        #expect(approxEqual(groundAfter.normal, groundBefore.normal, tolerance: 1e-5))
    }

    @Test("the image terrain has no collision body")
    func imageTerrainHasNoCollisionBody() {
        // Its heights are texels from 0 to 1 that only the shader turns into a shape.
        #expect(TerrainObject(size: [8, 8]).rigidBody == nil)
    }

    @Test("a floating-origin shift moves the collision body with the terrain node, and so does the recentre after it")
    func collisionBodyMovesWithTheFloatingOrigin() throws {
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()
        let groundBefore = try groundUnder(worldX: 30, worldZ: 60, of: proceduralTerrain)

        // The camera flew more than 1 km: the shift subtracts this offset from every direct
        // child of the scene, the terrain node included. y is not 0, so the ground's stored
        // height changes too.
        let offset: float3 = [1003, -150, 417]
        FloatingOrigin.applyOffset(offset,
                                   directChildrenOfScene: [proceduralTerrain],
                                   cameras: [],
                                   directionalLights: [])

        // The same place on the ground, written in the new frame. A body that kept a position
        // of its own instead of reading the node's would answer for a place 1,086 m away.
        let groundAfterTheShift = try groundUnder(worldX: 30 - offset.x, worldZ: 60 - offset.z, of: proceduralTerrain)
        #expect(approxEqual(groundAfterTheShift.height, groundBefore.height - offset.y, tolerance: 1e-3))
        #expect(approxEqual(groundAfterTheShift.normal, groundBefore.normal, tolerance: 1e-5))

        // The recentre of the next tick: the focus in the original frame, and the new total.
        proceduralTerrain.follow(focusPositionInOriginalFrame: [1000.5, 0, -450],
                                 floatingOriginOffset: offset.toDouble3())
        try #require(proceduralTerrain.centerSampleIndexX == 12 && proceduralTerrain.centerSampleIndexZ == -4)
        let groundAfterTheRecentre = try groundUnder(worldX: 30 - offset.x, worldZ: 60 - offset.z, of: proceduralTerrain)
        #expect(approxEqual(groundAfterTheRecentre.height, groundBefore.height - offset.y, tolerance: 1e-3))
        #expect(approxEqual(groundAfterTheRecentre.normal, groundBefore.normal, tolerance: 1e-5))
    }

    @Test("a sphere dropped on the terrain lands and stays on it through a floating-origin shift and a recentre")
    func droppedSphereStaysOnTheTerrain() throws {
        // The third test sphere of FlightboxWithTerrain and the scene's order inside a tick:
        // follow, then the physics step, then the floating-origin shift.
        let radius: Float = 3
        let proceduralTerrain = makeTerrainCentredOnTheOrigin()
        let sphere = Sphere()
        sphere.setScale(radius)
        let groundUnderTheStart = try groundUnder(worldX: 30, worldZ: 120, of: proceduralTerrain)
        sphere.setPosition([30, groundUnderTheStart.height + radius + 20, 120])
        let sphereBody = SphereRigidBody(gameObject: sphere, collisionRadius: radius)
        sphereBody.mass = 100
        sphereBody.restitution = 0.3

        let terrainBody = try #require(proceduralTerrain.rigidBody)
        let physicsWorld = PhysicsWorld(updateType: .HeckerVerlet)
        physicsWorld.setEntities([terrainBody, sphereBody])

        let ticksPerSecond = 60
        let offset: float3 = [1003, -150, 417]
        var floatingOriginOffset: double3 = .zero
        var greatestDepth: Float = -.infinity
        var smallestDepthAfterSettling: Float = .infinity
        var greatestDepthAfterSettling: Float = -.infinity

        for tick in 0..<15 * ticksPerSecond {
            if tick == 6 * ticksPerSecond {
                proceduralTerrain.follow(focusPositionInOriginalFrame: [1000.5, 0, -450],
                                         floatingOriginOffset: floatingOriginOffset)
                try #require(proceduralTerrain.centerSampleIndexX == 12)
            }

            physicsWorld.update(deltaTime: 1 / Float(ticksPerSecond))

            // How far the sphere reaches below the triangle under its centre. Negative while
            // it is in the air.
            let center = sphere.getPosition()
            let ground = try groundUnder(worldX: center.x, worldZ: center.z, of: proceduralTerrain)
            let depth = radius - (center.y - ground.height) * ground.normal.y
            greatestDepth = max(greatestDepth, depth)
            if tick >= 10 * ticksPerSecond {
                smallestDepthAfterSettling = min(smallestDepthAfterSettling, depth)
                greatestDepthAfterSettling = max(greatestDepthAfterSettling, depth)
            }

            if tick == 4 * ticksPerSecond {
                FloatingOrigin.applyOffset(offset,
                                           directChildrenOfScene: [proceduralTerrain, sphere],
                                           cameras: [],
                                           directionalLights: [])
                floatingOriginOffset += offset.toDouble3()
            }
        }

        // The limits are "a few centimeters" from the plan's completion criteria. A scratch
        // build of the same physics files measured 0.045 m at the landing and then between
        // 0.0055 and 0.0068 m: in contact on every tick, never floating.
        #expect(greatestDepth < 0.1, "the sphere sank \(greatestDepth) m into the ground")
        #expect(smallestDepthAfterSettling >= 0, "the sphere was \(-smallestDepthAfterSettling) m above the ground")
        #expect(greatestDepthAfterSettling < 0.03, "the sphere sank \(greatestDepthAfterSettling) m into the ground")
    }
}

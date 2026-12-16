//
//  TerrainHeightFieldTests.swift
//  ToyFlightSimulatorTests
//
//  Milestone 1 of plans/claude/procedural_terrain_collision_2026-12-13.md: the height of the
//  drawn ground under a point. `TerrainHeightField` turns a square grid of height samples into
//  a surface in three steps, and the tests follow them: which diagonal a cell is split along
//  (`cellIsSplitAlongDiagonal00To11`), the height and slope of one triangle of a cell
//  (`triangleSurface`), and the whole query from a terrain-local position (`surface`). All
//  three are pure (no engine state, no Metal).
//
//  Names used below. A cell is the square between four neighbouring samples. Its corners are
//  named by two digits, the step along X and then the step along Z: `00` is the low-x, low-z
//  corner, `10` the high-x, low-z corner, `01` the low-x, high-z corner and `11` the high-x,
//  high-z corner. `u` and `v` are the position inside the cell, 0 ... 1 along +X and +Z. In the
//  sample array a sample is element `row * samplesPerSide + column`, with columns along +X
//  and rows along +Z, so the `10` corner is the next element and the `01` corner is the
//  element one row further.
//
//  No expected number is copied from the output of the code under test. The cell and the
//  surface numbers are the plan's worked example (corner heights 100, 104, 103 and 101 m,
//  100 m apart), which the comments next to them recompute by hand. The bake tests use the
//  grid the terrain is drawn with: 129 samples per side, 100 m apart, starting at sample
//  index -64, so it spans -6400 ... +6400 m around its centre.
//

import Testing
import simd
@testable import ToyFlightSimulator

@Suite("TerrainHeightField: the split of a cell, one triangle, and the surface under a point", .tags(.physics))
struct TerrainHeightFieldTests {

    // MARK: - cellIsSplitAlongDiagonal00To11

    // A patch is 4 x 4 cells. The diagonal of every cell runs toward the centre of its patch,
    // so the low-low and high-high quadrants split along 00-11 and the other two along 10-01.
    @Test("the split of a cell follows the quadrant of its patch")
    func splitFollowsThePatchQuadrant() {
        let expectedSplitAlong00To11ByRow: [[Bool]] = [
            [true, true, false, false],   // row 0
            [true, true, false, false],   // row 1
            [false, false, true, true],   // row 2
            [false, false, true, true],   // row 3
        ]
        for row in 0..<4 {
            for column in 0..<4 {
                #expect(TerrainHeightField.cellIsSplitAlongDiagonal00To11(column: column, row: row)
                        == expectedSplitAlong00To11ByRow[row][column],
                        "column \(column), row \(row)")
            }
        }

        // The pattern repeats every patch: column 4 is column 0 and row 6 is row 2.
        for row in 0..<4 {
            #expect(TerrainHeightField.cellIsSplitAlongDiagonal00To11(column: 4, row: row)
                    == TerrainHeightField.cellIsSplitAlongDiagonal00To11(column: 0, row: row))
        }
        for column in 0..<4 {
            #expect(TerrainHeightField.cellIsSplitAlongDiagonal00To11(column: column, row: 6)
                    == TerrainHeightField.cellIsSplitAlongDiagonal00To11(column: column, row: 2))
        }
    }

    // Physics does not import the GameObject type, so the number is written twice. This test
    // is what keeps the two copies equal.
    @Test("the patch size is the one the terrain is drawn with")
    func patchSizeMatchesTheTerrainObject() {
        #expect(TerrainHeightField.cellsPerPatchEdge == TerrainObject.cellsPerPatchEdgeAtLowestTessellation)
    }

    // MARK: - triangleSurface

    /// The worked example's cell: corner heights in meters, samples 100 m apart.
    private let workedHeight00: Float = 100
    private let workedHeight10: Float = 104
    private let workedHeight01: Float = 103
    private let workedHeight11: Float = 101
    private let workedSampleSpacing: Float = 100

    /// One triangle of the worked example's cell at (u, v).
    private func workedExampleTriangle(u: Float, v: Float, splitAlong00To11: Bool)
        -> (height: Float, slopeAlongX: Float, slopeAlongZ: Float) {
        TerrainHeightField.triangleSurface(height00: workedHeight00,
                                           height01: workedHeight01,
                                           height10: workedHeight10,
                                           height11: workedHeight11,
                                           u: u,
                                           v: v,
                                           splitAlong00To11: splitAlong00To11,
                                           sampleSpacing: workedSampleSpacing)
    }

    @Test("the worked example's cell under both splits")
    func workedExampleCell() {
        // Split along 00-11.
        // The centre lies on the diagonal, which both triangles share: (100 + 101) / 2.
        let center = workedExampleTriangle(u: 0.5, v: 0.5, splitAlong00To11: true)
        #expect(approxEqual(center.height, 100.5))

        // u >= v: triangle 00, 10, 11. Along the low-z edge the ground rises 104 - 100 = 4,
        // then along the high-x edge 101 - 104 = -3. Height 100 + 4 * 0.7 - 3 * 0.2 = 102.2.
        let nearCorner10 = workedExampleTriangle(u: 0.7, v: 0.2, splitAlong00To11: true)
        #expect(approxEqual(nearCorner10.height, 102.2))
        #expect(approxEqual(nearCorner10.slopeAlongX, 0.04))
        #expect(approxEqual(nearCorner10.slopeAlongZ, -0.03))

        // u < v: triangle 00, 11, 01. Along the low-x edge the ground rises 103 - 100 = 3,
        // then along the high-z edge 101 - 103 = -2. Height 100 - 2 * 0.2 + 3 * 0.7 = 101.7.
        let nearCorner01 = workedExampleTriangle(u: 0.2, v: 0.7, splitAlong00To11: true)
        #expect(approxEqual(nearCorner01.height, 101.7))
        #expect(approxEqual(nearCorner01.slopeAlongX, -0.02))
        #expect(approxEqual(nearCorner01.slopeAlongZ, 0.03))

        // Split along 10-01.
        // u + v <= 1: triangle 00, 10, 01, the one that holds corner 00. It rises 4 along X
        // and 3 along Z, so its slopes are (0.04, 0.03) at all three points.
        // Heights: 100 + 4 * 0.5 + 3 * 0.5 = 103.5, 100 + 4 * 0.7 + 3 * 0.2 = 103.4 and
        // 100 + 4 * 0.2 + 3 * 0.7 = 102.9.
        let pointsInTheTriangleOfCorner00: [(u: Float, v: Float, height: Float)] = [
            (0.5, 0.5, 103.5),
            (0.7, 0.2, 103.4),
            (0.2, 0.7, 102.9),
        ]
        for point in pointsInTheTriangleOfCorner00 {
            let triangle = workedExampleTriangle(u: point.u, v: point.v, splitAlong00To11: false)
            #expect(approxEqual(triangle.height, point.height), "at (\(point.u), \(point.v))")
            #expect(approxEqual(triangle.slopeAlongX, 0.04), "at (\(point.u), \(point.v))")
            #expect(approxEqual(triangle.slopeAlongZ, 0.03), "at (\(point.u), \(point.v))")
        }

        // u + v > 1: triangle 10, 11, 01, measured back from corner 11. It rises
        // 101 - 103 = -2 along X and 101 - 104 = -3 along Z.
        // Height 101 + 2 * (1 - 0.7) + 3 * (1 - 0.6) = 102.8.
        let nearCorner11 = workedExampleTriangle(u: 0.7, v: 0.6, splitAlong00To11: false)
        #expect(approxEqual(nearCorner11.height, 102.8))
        #expect(approxEqual(nearCorner11.slopeAlongX, -0.02))
        #expect(approxEqual(nearCorner11.slopeAlongZ, -0.03))
    }

    // The four heights differ, so a triangle that reads the wrong corner fails here.
    @Test("at each corner of the cell both splits return that corner's sample")
    func cornersReturnTheSamples() {
        let corners: [(u: Float, v: Float, height: Float, name: String)] = [
            (0, 0, workedHeight00, "00"),
            (1, 0, workedHeight10, "10"),
            (0, 1, workedHeight01, "01"),
            (1, 1, workedHeight11, "11"),
        ]
        for splitAlong00To11 in [true, false] {
            for corner in corners {
                let triangle = workedExampleTriangle(u: corner.u, v: corner.v, splitAlong00To11: splitAlong00To11)
                #expect(triangle.height == corner.height,
                        "corner \(corner.name), split along 00-11: \(splitAlong00To11)")
            }
        }
    }

    // Two points 0.0002 of a cell apart, one on each side of the diagonal. The surface has
    // no step there, so their heights differ only by the slope times that distance: at most
    // (4 + 2) m * 0.0001 = 0.0006 m here. The slopes must differ, or the two points were not
    // in different triangles and the test compared a triangle with itself.
    @Test("the two triangles of a cell meet on the diagonal with no step")
    func continuousAcrossTheDiagonal() {
        let distanceFromDiagonal: Float = 1e-4
        for splitAlong00To11 in [true, false] {
            // With v = 0.5, both diagonals cross at u = 0.5.
            let lowSide = workedExampleTriangle(u: 0.5 - distanceFromDiagonal, v: 0.5,
                                                splitAlong00To11: splitAlong00To11)
            let highSide = workedExampleTriangle(u: 0.5 + distanceFromDiagonal, v: 0.5,
                                                 splitAlong00To11: splitAlong00To11)
            #expect(approxEqual(lowSide.height, highSide.height, tolerance: 1e-3),
                    "split along 00-11: \(splitAlong00To11)")
            #expect(lowSide.slopeAlongX != highSide.slopeAlongX,
                    "the two points must lie in different triangles")
        }
    }

    // MARK: - surface

    /// The plan's worked example: 5 x 5 samples (one patch), 100 m apart, every sample 100 m
    /// except the four corners of the cell in column 1, row 0. The grid is written by array
    /// element on purpose. `height10` is one column on from `height00`, so it is element 2;
    /// `height01` is one row on, so it is element 1 + 5 = 6. A grid with those two exchanged
    /// would hide a `surface` that reads them from each other's index.
    static let workedExampleSamplesPerSide = 5
    static func makeWorkedExampleHeightSamples() -> [Float] {
        var heightSamples = [Float](repeating: 100, count: workedExampleSamplesPerSide * workedExampleSamplesPerSide)
        heightSamples[1] = 100   // height00: row 0, column 1
        heightSamples[2] = 104   // height10: row 0, column 2
        heightSamples[6] = 103   // height01: row 1, column 1
        heightSamples[7] = 101   // height11: row 1, column 2
        return heightSamples
    }

    // Local (-30, -180) m. Half the side is 200 m, so the sample coordinates are
    // (-30 + 200) / 100 = 1.7 and (-180 + 200) / 100 = 0.2: column 1, row 0, u = 0.7, v = 0.2.
    // Column 1 and row 0 are both in the low half of the patch, so the split is 00-11, and
    // u >= v picks triangle 00, 10, 11: height 102.2 and slopes (0.04, -0.03), as in
    // workedExampleCell. The normal is (-0.04, 1, 0.03) made unit length:
    // divided by sqrt(1 + 0.0016 + 0.0009) = 1.0012492.
    @Test("the worked example: height and normal of the surface under a point")
    func workedExampleSurface() throws {
        let surface = try #require(TerrainHeightField.surface(heightSamples: Self.makeWorkedExampleHeightSamples(),
                                                              samplesPerSide: Self.workedExampleSamplesPerSide,
                                                              sampleSpacing: 100,
                                                              localX: -30,
                                                              localZ: -180))
        #expect(approxEqual(surface.height, 102.2))
        #expect(approxEqual(surface.normal, [-0.03995, 0.99875, 0.02996]))
        #expect(approxEqual(simd_length(surface.normal), 1, tolerance: 1e-6))
    }

    /// Samples along one side of the grid the terrain is drawn with.
    static let terrainSamplesPerSide = 129
    /// Distance between neighbouring samples of that grid, in meters.
    static let terrainSampleSpacing: Float = 100
    /// Sample index of the grid's low corner on both axes, so that the grid is centred on
    /// sample 0: 64 samples either side.
    static let terrainFirstSampleIndex = -64

    /// The bake the `FlightboxWithTerrain` scene starts with: default parameters, centred on
    /// the origin.
    static func makeTerrainHeightSamples() -> [Float] {
        ProceduralTerrain.bakeHeightSamples(firstSampleIndexX: terrainFirstSampleIndex,
                                            firstSampleIndexZ: terrainFirstSampleIndex,
                                            samplesPerSide: terrainSamplesPerSide,
                                            sampleSpacing: Double(terrainSampleSpacing),
                                            params: ProceduralTerrainParameters())
    }

    // No grid is written by hand here, so this test does not depend on how the corners are
    // named. In the last column and the last row the fraction is 1 and the answer comes from
    // a neighbour of `height00`: exchanged reads of `height10` and `height01` return the
    // wrong sample there (256 samples, up to 59 m off).
    @Test("at the position of every baked sample the surface is that sample")
    func surfaceEqualsTheBakeAtEverySample() throws {
        let heightSamples = Self.makeTerrainHeightSamples()
        let samplesPerSide = Self.terrainSamplesPerSide
        let sampleSpacing = Self.terrainSampleSpacing

        // The middle sample, as a Float (the plan's Milestone 1).
        #expect(heightSamples[64 * samplesPerSide + 64] == -172.99075)

        var samplesThatDiffer = 0
        var samplesOutsideTheGrid = 0
        var largestDifference: Float = 0
        for row in 0..<samplesPerSide {
            for column in 0..<samplesPerSide {
                let localX = Float(column + Self.terrainFirstSampleIndex) * sampleSpacing
                let localZ = Float(row + Self.terrainFirstSampleIndex) * sampleSpacing
                guard let surface = TerrainHeightField.surface(heightSamples: heightSamples,
                                                               samplesPerSide: samplesPerSide,
                                                               sampleSpacing: sampleSpacing,
                                                               localX: localX,
                                                               localZ: localZ) else {
                    samplesOutsideTheGrid += 1
                    continue
                }
                let difference = abs(surface.height - heightSamples[row * samplesPerSide + column])
                if difference > 1e-3 { samplesThatDiffer += 1 }
                largestDifference = max(largestDifference, difference)
            }
        }
        #expect(samplesOutsideTheGrid == 0)
        #expect(samplesThatDiffer == 0, "largest difference \(largestDifference) m")
    }

    // The grid spans -6400 ... +6400 m. Both edges belong to it; the next Float beyond either
    // edge does not (6400.001 is stored as 6400.00098, two Float steps past the edge).
    // NaN compares false with everything and infinity is beyond the edge: both must come back
    // as nil, and neither may reach the conversion to Int, which stops the program for them.
    @Test("outside the grid there is no surface")
    func outsideTheGridIsNothing() {
        let heightSamples = Self.makeTerrainHeightSamples()
        func surface(localX: Float, localZ: Float) -> (height: Float, normal: float3)? {
            TerrainHeightField.surface(heightSamples: heightSamples,
                                       samplesPerSide: Self.terrainSamplesPerSide,
                                       sampleSpacing: Self.terrainSampleSpacing,
                                       localX: localX,
                                       localZ: localZ)
        }

        #expect(surface(localX: 6400, localZ: 0) != nil)
        #expect(surface(localX: 6400.001, localZ: 0) == nil)
        #expect(surface(localX: -6400, localZ: 0) != nil)
        #expect(surface(localX: -6400.001, localZ: 0) == nil)

        #expect(surface(localX: 0, localZ: 6400) != nil)
        #expect(surface(localX: 0, localZ: 6400.001) == nil)
        #expect(surface(localX: 0, localZ: -6400) != nil)
        #expect(surface(localX: 0, localZ: -6400.001) == nil)

        #expect(surface(localX: .nan, localZ: 0) == nil)
        #expect(surface(localX: 0, localZ: .nan) == nil)
        #expect(surface(localX: .infinity, localZ: 0) == nil)
        #expect(surface(localX: 0, localZ: -.infinity) == nil)
    }
}

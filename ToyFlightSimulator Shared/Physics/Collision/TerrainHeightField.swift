//
//  TerrainHeightField.swift
//  ToyFlightSimulator
//
//  Created by Albertino Padin on 12/15/26.
//

/// The height of the drawn ground under a point, computed on the CPU for physics.
///
/// A height field is terrain stored as a square grid of height samples, one per grid point.
/// The GPU draws it as triangles: every cell (the square between four neighbouring samples) is
/// two flat triangles. Between samples the drawn height therefore depends on which diagonal
/// the cell is split along, and physics must use the same triangles or bodies float above the
/// ground in some cells and sink into it in others (on the scene's terrain the two possible
/// splits differ by up to 12.7 m at a cell's centre).
///
/// The query is three steps, one function each:
/// 1. `surface` turns a position into a cell and a place inside it.
/// 2. `cellIsSplitAlongDiagonal00To11` says which diagonal that cell is split along.
/// 3. `triangleSurface` returns the height and slope of the triangle the point is in.
///
/// Names. A cell's corners are named by two digits, the step along X and then the step along
/// Z: `00` is the low-x, low-z corner, `10` the high-x, low-z corner, `01` the low-x, high-z
/// corner and `11` the high-x, high-z corner. The digits are not (row, column).
///
/// Everything here is pure: no engine state and no Metal, so the tests call it directly
/// (`TerrainHeightFieldTests`).
///
/// Plan: plans/claude/procedural_terrain_collision_2026-12-13.md, Milestone 1.
enum TerrainHeightField {
    /// Cells along one edge of a patch (the unit the GPU tessellates) at the lowest
    /// tessellation factor. It must equal `TerrainObject.cellsPerPatchEdgeAtLowestTessellation`.
    /// The number is repeated here because Physics does not use GameObject types;
    /// `TerrainHeightFieldTests.patchSizeMatchesTheTerrainObject` keeps the two equal.
    static let cellsPerPatchEdge = 4  // TerrainObject.cellsPerPatchEdgeAtLowestTessellation

    /// Which diagonal the GPU splits a cell along: true for the diagonal from corner 00 to
    /// corner 11, false for the one from corner 10 to corner 01.
    ///
    /// `column` and `row` count cells from the terrain's low-x, low-z corner, where a patch
    /// starts. Both are 0 or more.
    ///
    /// The rule was measured, not derived: at tessellation factor 4 the diagonal of every cell
    /// runs toward the centre of its patch (see the plan's "The split of a cell" and
    /// debugging/claude/terrain_tessellator_split_2026-12-13.swift, which renders the patch
    /// and reads the split back).
    static func cellIsSplitAlongDiagonal00To11(column: Int, row: Int) -> Bool {
        let cellsPerHalfPatch = cellsPerPatchEdge / 2
        let columnIsInLowHalfOfPatch = (column % cellsPerPatchEdge) < cellsPerHalfPatch
        let rowIsInLowHalfOfPatch = (row % cellsPerPatchEdge) < cellsPerHalfPatch
        // Both low or both high: the diagonal toward the patch's centre is 00-11.
        // One low and one high: it is 10-01.
        return columnIsInLowHalfOfPatch == rowIsInLowHalfOfPatch
    }

    /// Height and slope of the drawn triangle at (u, v) inside one cell.
    ///
    /// - `height00` ... `height11`: the cell's four samples, in meters (see the corner names
    ///   on the type).
    /// - `u`, `v`: the position inside the cell, 0 ... 1 along +X and along +Z.
    /// - `splitAlong00To11`: the cell's diagonal, from `cellIsSplitAlongDiagonal00To11`.
    /// - `sampleSpacing`: the distance between neighbouring samples, in meters.
    ///
    /// Returns the height in meters and the slopes in meters of height per meter along +X and
    /// along +Z. A slope is positive where the ground rises toward +.
    ///
    /// A flat triangle is a piece of a plane, so its height is one corner's height plus a
    /// constant rise per unit of u and per unit of v. A rise is how much the triangle climbs
    /// across the whole cell along one axis, in meters; it is read off the two edges of the
    /// triangle that run along the axes.
    static func triangleSurface(height00: Float,
                                height01: Float,
                                height10: Float,
                                height11: Float,
                                u: Float,
                                v: Float,
                                splitAlong00To11: Bool,
                                sampleSpacing: Float) -> (height: Float, slopeAlongX: Float, slopeAlongZ: Float) {
        var height, riseAlongX, riseAlongZ: Float

        if splitAlong00To11 {
            if u >= v {
                // Triangle 00, 10, 11: along the low-z edge, then up the high-x edge.
                riseAlongX = height10 - height00
                riseAlongZ = height11 - height10
            } else {
                // Triangle 00, 11, 01: up the low-x edge, then along the high-z edge.
                riseAlongX = height11 - height01
                riseAlongZ = height01 - height00
            }

            // Both triangles hold corner 00, so both are measured from it.
            height = height00 + riseAlongX * u + riseAlongZ * v
        } else {
            if u + v <= 1 {
                // Triangle 00, 10, 01: the one that holds corner 00.
                riseAlongX = height10 - height00
                riseAlongZ = height01 - height00
                height = height00 + riseAlongX * u + riseAlongZ * v
            } else {
                // Triangle 10, 11, 01: it does not hold corner 00, so it is measured back
                // from corner 11.
                riseAlongX = height11 - height01
                riseAlongZ = height11 - height10
                height = height11 - riseAlongX * (1 - u) - riseAlongZ * (1 - v)
            }
        }

        return (height, riseAlongX / sampleSpacing, riseAlongZ / sampleSpacing)
    }

    /// The drawn surface under a point.
    ///
    /// - `heightSamples`: the grid, row by row. A sample is element
    ///   `row * samplesPerSide + column`; columns run along +X and rows along +Z. Heights are
    ///   in meters above the terrain's base (the terrain node's height).
    /// - `sampleSpacing`: meters between neighbouring samples.
    /// - `localX`, `localZ`: the point in terrain-local coordinates, which are meters from the
    ///   middle of the grid. The grid spans -halfSideLength ... +halfSideLength on both axes.
    ///
    /// Returns the height in meters above the terrain's base and the unit normal of the
    /// triangle (its y is always positive), or nil when the point is outside the grid.
    static func surface(heightSamples: [Float],
                        samplesPerSide: Int,
                        sampleSpacing: Float,
                        localX: Float,
                        localZ: Float) -> (height: Float, normal: float3)? {
        // The same mapping as the terrain's vertex shader. In Tessellation.metal,
        // tessellation_vertex turns a local position into a sample coordinate and
        // readHeightBetweenSamples then finds the cell and the fraction. A sample coordinate
        // is 0 at the low edge of the grid and samplesPerSide - 1 at the far edge.
        let halfSideLength = Float(samplesPerSide - 1) * sampleSpacing / 2
        let sampleCoordX = (localX + halfSideLength) / sampleSpacing
        let sampleCoordZ = (localZ + halfSideLength) / sampleSpacing
        let lastSampleCoord = Float(samplesPerSide - 1)

        // Outside the grid there is no terrain. Written as "inside, or leave" so that NaN,
        // which compares false with everything, leaves here too. It must come before the
        // conversion to Int below, which stops the program for NaN and for infinity.
        guard sampleCoordX >= 0 && sampleCoordX <= lastSampleCoord &&
              sampleCoordZ >= 0 && sampleCoordZ <= lastSampleCoord else { return nil }

        // The cell is the whole part of the sample coordinate. A point exactly on the far edge
        // belongs to the last cell, with a fraction of 1.
        let column = min(Int(sampleCoordX), samplesPerSide - 2)
        let row = min(Int(sampleCoordZ), samplesPerSide - 2)
        // u and v: where the point is inside the cell, 0 ... 1 along +X and along +Z.
        let u = sampleCoordX - Float(column)
        let v = sampleCoordZ - Float(row)

        // The cell's four samples. One row is samplesPerSide elements long, so + 1 is the next
        // column (one step along +X) and + samplesPerSide is the next row (one step along +Z).
        let indexOfHeight00 = row * samplesPerSide + column
        let height00 = heightSamples[indexOfHeight00]
        let height10 = heightSamples[indexOfHeight00 + 1]                    // next column: high x, low z
        let height01 = heightSamples[indexOfHeight00 + samplesPerSide]       // next row: low x, high z
        let height11 = heightSamples[indexOfHeight00 + samplesPerSide + 1]   // next column and next row

        let split = cellIsSplitAlongDiagonal00To11(column: column, row: row)
        let (height, slopeAlongX, slopeAlongZ) = triangleSurface(height00: height00,
                                                                 height01: height01,
                                                                 height10: height10,
                                                                 height11: height11,
                                                                 u: u,
                                                                 v: v,
                                                                 splitAlong00To11: split,
                                                                 sampleSpacing: sampleSpacing)
        // A surface y = h(x, z) has the normal (-dh/dx, 1, -dh/dz), made unit length.
        let normal = normalize(float3(-slopeAlongX, 1, -slopeAlongZ))
        return (height, normal)
    }
}

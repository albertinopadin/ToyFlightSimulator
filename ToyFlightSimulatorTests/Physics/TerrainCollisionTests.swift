//
//  TerrainCollisionTests.swift
//  ToyFlightSimulatorTests
//
//  Milestones 2 and 4 of plans/claude/procedural_terrain_collision_2026-12-13.md: a terrain
//  body, contacts against it, and a short ray against it. `TerrainRigidBody` is a static body that carries a grid of height
//  samples and no collider shapes. The narrow phase tests a body against it with probes: one
//  sphere against the plane of the triangle directly below its centre
//  (`NarrowPhase.probeVsTerrain`). A sphere is one probe, a capsule its two end spheres, and a
//  box its eight corners as points, of which only the deepest becomes a contact.
//  `NarrowPhase.rayVsTerrain` is the landing-gear struts' ray: it is intersected with the plane
//  of the triangle under its start, then with the plane of the triangle under that first hit.
//
//  Metal-free: every body is detached (`detachedAt:`), so a position is stored on the body and
//  no GameObject exists.
//
//  The first tests call `NarrowPhase.generateContacts` directly and compare with numbers that
//  the comments recompute by hand. The last tests step a `PhysicsWorld` and check behaviour:
//  a flat terrain acts like a plane, a sphere slides down a slope with the acceleration
//  g * sin(slope), and nothing ends up under the terrain the scene draws.
//
//  Three grids are used throughout.
//  - The worked example (`TerrainHeightFieldTests.makeWorkedExampleHeightSamples`): 5 x 5
//    samples 100 m apart, with the terrain node at (1000, -30, 2000) m.
//  - The valley: 3 x 3 samples 100 m apart with heights 20, 0, 20 by column, with the terrain
//    node at (100, 0, 100) m. In world coordinates the ground is 0.2 * |x - 100| m high for
//    x from 0 to 200 and does not change along z. Each side is a plane of slope 0.2, whose
//    unit normal is (-/+0.2, 1, 0) / sqrt(1.04) = (-/+0.19612, 0.98058, 0).
//  - The foot of a hill (the ray tests): 3 x 3 samples 100 m apart with heights 0, 0, 50 by
//    column, with the terrain node at (100, 0, 100) m. The ground is level at height 0 up to
//    x = 100 and then rises 0.5 m per meter. The unit normal of the rising side is
//    (-0.5, 1, 0) / sqrt(1.25) = (-0.44721, 0.89443, 0).
//

import Testing
import simd
@testable import ToyFlightSimulator

@Suite("Terrain collision: a terrain body and the contacts against it", .tags(.physics))
struct TerrainCollisionTests {

    // MARK: - Helpers

    /// The solver the world tests step with: the one `FlightboxWithPhysics` uses. The plan's
    /// measured values (a resting height of 0.9933 m on level ground, for one) are for this
    /// solver. With `.NaiveEuler` the same two tests end at 0.9991 m
    /// (flatTerrainBehavesLikeAPlane) and 0.9968 m (entityOrderDoesNotMatter).
    private static let solver: PhysicsUpdateType = .HeckerVerlet

    /// The plan's worked example as a body.
    private func makeWorkedExampleTerrain() -> TerrainRigidBody {
        TerrainRigidBody(detachedAt: [1000, -30, 2000],
                         heightSamples: TerrainHeightFieldTests.makeWorkedExampleHeightSamples(),
                         samplesPerSide: TerrainHeightFieldTests.workedExampleSamplesPerSide,
                         sampleSpacing: 100)
    }

    /// The valley described at the top of this file.
    private func makeValleyTerrain() -> TerrainRigidBody {
        TerrainRigidBody(detachedAt: [100, 0, 100],
                         heightSamples: [20, 0, 20,
                                         20, 0, 20,
                                         20, 0, 20],
                         samplesPerSide: 3,
                         sampleSpacing: 100)
    }

    /// The foot of a hill described at the top of this file.
    private func makeFootOfAHillTerrain() -> TerrainRigidBody {
        TerrainRigidBody(detachedAt: [100, 0, 100],
                         heightSamples: [0, 0, 50,
                                         0, 0, 50,
                                         0, 0, 50],
                         samplesPerSide: 3,
                         sampleSpacing: 100)
    }

    /// The terrain the `FlightboxWithTerrain` scene starts with, centred on the origin.
    private func makeSceneTerrain() -> TerrainRigidBody {
        TerrainRigidBody(detachedAt: .zero,
                         heightSamples: TerrainHeightFieldTests.makeTerrainHeightSamples(),
                         samplesPerSide: TerrainHeightFieldTests.terrainSamplesPerSide,
                         sampleSpacing: TerrainHeightFieldTests.terrainSampleSpacing)
    }

    /// A terrain whose samples all have the same height, so its surface is a level plane at
    /// the node's height plus `sampleHeight`.
    private func makeFlatTerrain(at position: float3, samplesPerSide: Int, sampleHeight: Float) -> TerrainRigidBody {
        TerrainRigidBody(detachedAt: position,
                         heightSamples: [Float](repeating: sampleHeight, count: samplesPerSide * samplesPerSide),
                         samplesPerSide: samplesPerSide,
                         sampleSpacing: 100)
    }

    /// A dynamic sphere with gravity.
    private func makeSphere(at position: float3, radius: Float, mass: Float, restitution: Float) -> SphereRigidBody {
        let sphere = SphereRigidBody(detachedAt: position, collisionRadius: radius)
        sphere.mass = mass
        sphere.restitution = restitution
        return sphere
    }

    /// A plain body with one collider at its origin.
    private func makeBody(at position: float3, collider: LocalCollider) -> RigidBody {
        let body = RigidBody(detachedAt: position)
        body.colliders = [collider]
        return body
    }

    /// The contacts of `generateContacts(a, b)` and the index it returns.
    private func contacts(_ a: RigidBody, _ b: RigidBody) -> (contacts: [Contact], deepestIndex: Int?) {
        var contacts: [Contact] = []
        let deepestIndex = NarrowPhase.generateContacts(a, b, into: &contacts)
        return (contacts, deepestIndex)
    }

    /// How far a sphere reaches below the plane of the triangle under its centre, in meters:
    /// its radius minus the distance from its centre to that plane. This is the depth
    /// `probeVsTerrain` computes. Negative when the sphere is clear of the ground; nil when
    /// the centre is outside the terrain's window.
    private func depthBelowSurface(of sphere: SphereRigidBody, on terrain: TerrainRigidBody) -> Float? {
        let center = sphere.getPosition()
        guard let ground = terrain.surfaceUnder(worldX: center.x, worldZ: center.z) else { return nil }
        return sphere.collisionRadius - (center.y - ground.height) * ground.normal.y
    }

    // MARK: - One probe

    // The worked example, step by step. The sphere's centre is at local (-30, -180), where the
    // surface is 102.2 m above the node (TerrainHeightFieldTests.workedExampleSurface), so
    // -30 + 102.2 = 72.2 m in the world, with normal (-0.03995, 0.99875, 0.02996).
    // Distance from the centre to that plane: (73.9 - 72.2) * 0.99875 = 1.69788 m.
    // Depth: 2 - 1.69788 = 0.30212 m.
    // Point: centre - normal * 1.69788 = (970.0678, 72.2042, 1819.9491).
    @Test("the worked example: a sphere against the triangle below its centre")
    func workedExampleContact() throws {
        let terrain = makeWorkedExampleTerrain()
        let sphere = SphereRigidBody(detachedAt: [970, 73.9, 1820], collisionRadius: 2)

        let result = contacts(sphere, terrain)

        #expect(result.contacts.count == 1)
        #expect(result.deepestIndex == 0)
        let contact = try #require(result.contacts.first)
        #expect(approxEqual(contact.depth, 0.30212, tolerance: 1e-3))
        #expect(approxEqual(contact.normal, [-0.03995, 0.99875, 0.02996], tolerance: 1e-3))
        #expect(approxEqual(contact.point, [970.0678, 72.2042, 1819.9491], tolerance: 1e-3))
    }

    // The window is 4 cells of 100 m, so 200 m either side of the node at (1000, 2000).
    // The top is the node's height plus the highest sample: -30 + 104 = 74. The bottom is as
    // far down as a plane's box reaches, so a body under the surface is still paired.
    @Test("the broad-phase box is the window's square, from far below up to the highest sample")
    func boxOfTheWindow() {
        let box = makeWorkedExampleTerrain().getAABB()
        #expect(box.min == float3(800, -PlaneRigidBody.unboundedExtent, 1800))
        #expect(box.max == float3(1200, 74, 2200))
        #expect(PlaneRigidBody.unboundedExtent == 1e18)
    }

    // 0.4 m higher than the worked example: the distance to the plane is
    // (74.3 - 72.2) * 0.99875 = 2.09738 m, more than the radius of 2 m.
    @Test("a sphere above the ground makes no contact")
    func aSphereAboveTheGroundMakesNoContact() {
        let terrain = makeWorkedExampleTerrain()
        let sphere = SphereRigidBody(detachedAt: [970, 74.3, 1820], collisionRadius: 2)

        let result = contacts(sphere, terrain)

        #expect(result.contacts.isEmpty)
        #expect(result.deepestIndex == nil)
    }

    // The gate is inclusive, like every gate in NarrowPhase: a sphere that exactly touches the
    // ground is in contact, with depth 0. On level ground at height 0 every number here is
    // exact in Float: the normal is (0, 1, 0) and the distance to the plane is 1 - 0 = 1.
    @Test("a sphere that exactly touches the ground is in contact, with depth 0")
    func touchingIsAContact() throws {
        let terrain = makeFlatTerrain(at: .zero, samplesPerSide: 3, sampleHeight: 0)
        let sphere = SphereRigidBody(detachedAt: [10, 1, 10], collisionRadius: 1)

        let result = contacts(sphere, terrain)

        #expect(result.contacts.count == 1)
        let contact = try #require(result.contacts.first)
        #expect(contact.depth == 0)
        #expect(contact.normal == float3(0, 1, 0))
        #expect(contact.point == float3(10, 0, 10))
    }

    // A contact's normal points from body B toward body A. With the terrain as A, it points
    // down into the ground.
    @Test("with the terrain as the first body the normal is negated and nothing else changes")
    func terrainAsFirstBodyFlipsTheNormal() throws {
        let terrain = makeWorkedExampleTerrain()
        let sphere = SphereRigidBody(detachedAt: [970, 73.9, 1820], collisionRadius: 2)

        let sphereFirst = try #require(contacts(sphere, terrain).contacts.first)
        let terrainFirstResult = contacts(terrain, sphere)

        #expect(terrainFirstResult.contacts.count == 1)
        #expect(terrainFirstResult.deepestIndex == 0)
        let terrainFirst = try #require(terrainFirstResult.contacts.first)
        #expect(terrainFirst.normal == -sphereFirst.normal)
        #expect(terrainFirst.depth == sphereFirst.depth)
        #expect(terrainFirst.point == sphereFirst.point)
        #expect(approxEqual(terrainFirst.normal, [0.03995, -0.99875, -0.02996], tolerance: 1e-3))
    }

    // A plane and a terrain are both "ground": neither has collider shapes. Without the
    // two-grounds check, generateContacts would hand the pair back to itself with the bodies
    // exchanged, for ever. Returning at all is half of this test.
    @Test("a plane and a terrain make no contact, in either order")
    func aPlaneAndATerrainMakeNoContactAndReturn() {
        let terrain = makeWorkedExampleTerrain()
        let plane = PlaneRigidBody(detachedAt: [0, 70, 0])   // inside the terrain's height range
        plane.isStatic = true

        let planeFirst = contacts(plane, terrain)
        #expect(planeFirst.contacts.isEmpty)
        #expect(planeFirst.deepestIndex == nil)

        let terrainFirst = contacts(terrain, plane)
        #expect(terrainFirst.contacts.isEmpty)
        #expect(terrainFirst.deepestIndex == nil)

        let twoTerrains = contacts(terrain, makeValleyTerrain())
        #expect(twoTerrains.contacts.isEmpty)
        #expect(twoTerrains.deepestIndex == nil)
    }

    // The window of the worked example ends at x = 1200. One meter beyond it there is no
    // ground, though the sphere is far below the terrain's highest sample.
    @Test("a sphere outside the window makes no contact")
    func aSphereOutsideTheWindowMakesNoContact() {
        let terrain = makeWorkedExampleTerrain()
        let sphere = SphereRigidBody(detachedAt: [1201, 0, 2000], collisionRadius: 2)

        let result = contacts(sphere, terrain)

        #expect(result.contacts.isEmpty)
        #expect(result.deepestIndex == nil)
    }

    // MARK: - Capsule and box

    // A capsule of radius 1 and half height 8 lying along world X across the valley floor.
    // The rotation by -90 degrees about Z turns the capsule's axis (local +Y) to +X, so its
    // end spheres are centred at x = 100 -/+ 8, which is 8 m either side of the valley floor.
    // Under each centre the ground is 0.2 * 8 = 1.6 m high. For each end:
    // distance to the plane (2 - 1.6) * 0.98058 = 0.39223 m, depth 1 - 0.39223 = 0.60777 m,
    // point = centre - normal * 0.39223 = (92 - 0.07692, 2 - 0.38462, 50) on the low-x side.
    // The low-x end is probed first (centre - axis * halfHeight). There the ground rises
    // toward -x, so the normal leans toward +x.
    @Test("a capsule across a valley rests on both sides")
    func capsuleAcrossAValleyRestsOnBothSides() throws {
        let terrain = makeValleyTerrain()
        let capsuleAxisAlongWorldX = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])
        let capsule = makeBody(at: [100, 2, 50],
                               collider: LocalCollider(name: "capsule",
                                                       shape: .capsule(radius: 1, halfHeight: 8),
                                                       localRotation: capsuleAxisAlongWorldX))

        let result = contacts(capsule, terrain)

        try #require(result.contacts.count == 2)
        let lowXEnd = result.contacts[0]
        let highXEnd = result.contacts[1]
        #expect(approxEqual(lowXEnd.depth, 0.60777, tolerance: 1e-3))
        #expect(approxEqual(lowXEnd.normal, [0.19612, 0.98058, 0], tolerance: 1e-3))
        #expect(approxEqual(lowXEnd.point, [91.9231, 1.6154, 50], tolerance: 1e-3))
        #expect(approxEqual(highXEnd.depth, 0.60777, tolerance: 1e-3))
        #expect(approxEqual(highXEnd.normal, [-0.19612, 0.98058, 0], tolerance: 1e-3))
        #expect(approxEqual(highXEnd.point, [108.0769, 1.6154, 50], tolerance: 1e-3))
        // Equal depths: the earlier contact stays the deepest.
        #expect(result.deepestIndex == 0)
    }

    // A box of half extents (2, 1, 3) centred at (130, 5.5, 50), on the high-x side of the
    // valley. Its four bottom corners are at y = 4.5. Under x = 132 the ground is
    // 0.2 * 32 = 6.4 m high, so those two corners are (6.4 - 4.5) * 0.98058 = 1.86310 m under
    // the plane; under x = 128 it is 5.6 m high and the depth is 1.07864 m. The four top
    // corners, at y = 6.5, are above the ground. Only the deepest corner becomes a contact.
    // Point: (132, 4.5, z) + normal * 1.86310 = (131.6346, 6.3269, z).
    //
    // The corners at z = 47 and z = 53 are equally deep, because the valley does not change
    // along z, and a tie keeps the earlier corner. Corner 1 (binary 001: +x, -y, -z) comes
    // before corner 5 (binary 101: +x, -y, +z), so z is 47. With the - and + sides of
    // `signFromBit` exchanged it would be 53.
    @Test("a box reports its deepest corner and nothing else")
    func boxReportsItsDeepestCorner() throws {
        let terrain = makeValleyTerrain()
        let box = makeBody(at: [130, 5.5, 50],
                           collider: LocalCollider(name: "box", shape: .box(halfExtents: [2, 1, 3])))

        let result = contacts(box, terrain)

        #expect(result.contacts.count == 1)
        #expect(result.deepestIndex == 0)
        let contact = try #require(result.contacts.first)
        #expect(approxEqual(contact.depth, 1.86310, tolerance: 1e-3))
        #expect(approxEqual(contact.normal, [-0.19612, 0.98058, 0], tolerance: 1e-3))
        #expect(approxEqual(contact.point, [131.6346, 6.3269, 47], tolerance: 1e-3))
        #expect(contact.colliderNameA == "box")
    }

    // MARK: - New samples

    // `TerrainObject.follow` will hand the body a new bake at every recentre (Milestone 3).
    // The body keeps the highest sample in a stored property, so that property must follow.
    @Test("replacing the samples replaces the surface and the top of the box")
    func replacingTheSamplesReplacesTheSurfaceAndTheBox() throws {
        let terrain = makeFlatTerrain(at: [0, -50, 0], samplesPerSide: 3, sampleHeight: 50)
        #expect(terrain.highestSurfaceHeight == 0)
        #expect(terrain.getAABB().max.y == 0)

        // A ridge along x = 0, 30 m higher than the sides.
        terrain.replaceHeightSamples(with: [50, 80, 50,
                                            50, 80, 50,
                                            50, 80, 50])

        #expect(terrain.maxSampleHeight == 80)
        #expect(terrain.highestSurfaceHeight == 30)
        #expect(terrain.getAABB().max.y == 30)
        let top = try #require(terrain.surfaceUnder(worldX: 0, worldZ: 10))
        #expect(top.height == 30)
        // Half way down the +x side: 15 m high, on a slope of -0.3.
        let side = try #require(terrain.surfaceUnder(worldX: 50, worldZ: 10))
        #expect(approxEqual(side.height, 15))
        #expect(approxEqual(side.normal, simd_normalize(float3(0.3, 1, 0))))
    }

    // MARK: - A ray

    // The worked example's grid, from the sphere's centre. Under (970, 1820) the surface is at
    // 72.2 m, so straight down the distance is 73.9 - 72.2 = 1.7 m.
    // Tilted 10 degrees toward +x, the direction is (sin 10, -cos 10, 0) =
    // (0.17365, -0.98481, 0). The start is 1.7 * 0.99875 = 1.69788 m from the plane along the
    // normal, and each meter of the ray covers 0.17365 * 0.03995 + 0.98481 * 0.99875 = 0.99051
    // of it: 1.69788 / 0.99051 = 1.71414 m.
    @Test("the worked example: a ray straight down, and one tilted by 10 degrees")
    func workedExampleRay() throws {
        let terrain = makeWorkedExampleTerrain()
        let origin: float3 = [970, 73.9, 1820]
        let tenDegrees: Float = 10 * .pi / 180

        let straightDown = try #require(NarrowPhase.rayVsTerrain(origin: origin,
                                                                 direction: [0, -1, 0],
                                                                 maxDistance: 5,
                                                                 terrain: terrain))
        #expect(approxEqual(straightDown.distance, 1.7))
        #expect(approxEqual(straightDown.normal, [-0.03995, 0.99875, 0.02996]))

        let tilted = try #require(NarrowPhase.rayVsTerrain(origin: origin,
                                                           direction: [sin(tenDegrees), -cos(tenDegrees), 0],
                                                           maxDistance: 5,
                                                           terrain: terrain))
        #expect(approxEqual(tilted.distance, 1.71414))
        #expect(approxEqual(tilted.normal, [-0.03995, 0.99875, 0.02996]))
    }

    // Over the level side of the foot of a hill, 3 m up. Every distance here is exact in Float.
    @Test("a ray misses when the ground is out of reach, behind it, or not there")
    func rayMisses() throws {
        let terrain = makeFootOfAHillTerrain()
        func distance(from origin: float3, direction: float3, maxDistance: Float) -> Float? {
            NarrowPhase.rayVsTerrain(origin: origin,
                                     direction: direction,
                                     maxDistance: maxDistance,
                                     terrain: terrain)?.distance
        }

        #expect(distance(from: [50, 3, 50], direction: [0, -1, 0], maxDistance: 5) == 3)
        #expect(distance(from: [50, 3, 50], direction: [0, -1, 0], maxDistance: 3) == 3,
                "the limit is inclusive")
        #expect(distance(from: [50, 3, 50], direction: [0, -1, 0], maxDistance: 2) == nil, "out of reach")
        #expect(distance(from: [50, 3, 50], direction: [0, 1, 0], maxDistance: 5) == nil, "pointing up")
        #expect(distance(from: [250, 3, 50], direction: [0, -1, 0], maxDistance: 5) == nil, "outside the grid")
        #expect(distance(from: [50, -1, 50], direction: [0, -1, 0], maxDistance: 5) == nil, "below the surface")
    }

    // From (99.5, 1) down at 45 degrees toward +x. The level plane under the start is hit at
    // x = 100.5, which is past the foot of the hill, so the drawn ground there is the slope.
    // On the ray y = 100.5 - x and on the slope y = 0.5 * (x - 100), so x = 100.33333 and the
    // distance is 0.83333 * sqrt(2) = 1.17851 m. The first pass alone gives sqrt(2) = 1.41421.
    @Test("a ray that crosses a crease hits the triangle it comes down on")
    func rayAcrossACrease() throws {
        let hit = try #require(NarrowPhase.rayVsTerrain(origin: [99.5, 1, 50],
                                                        direction: simd_normalize(float3(1, -1, 0)),
                                                        maxDistance: 5,
                                                        terrain: makeFootOfAHillTerrain()))
        #expect(approxEqual(hit.distance, 1.17851))
        #expect(approxEqual(hit.normal, [-0.44721, 0.89443, 0]))
    }

    // From (99, 0.5) at the same angle the ray reaches the level side at x = 99.5, before the
    // foot of the hill, after 0.5 * sqrt(2) = 0.70711 m. The rest of its 5 m reach passes under
    // the slope, which must not matter: the slope's plane, extended back over the level side,
    // is hit later, at x = 99.66667.
    @Test("a ray that lands before a crease ignores the triangle beyond it")
    func rayThatLandsBeforeACrease() throws {
        let hit = try #require(NarrowPhase.rayVsTerrain(origin: [99, 0.5, 50],
                                                        direction: simd_normalize(float3(1, -1, 0)),
                                                        maxDistance: 5,
                                                        terrain: makeFootOfAHillTerrain()))
        #expect(approxEqual(hit.distance, 0.70711))
        #expect(hit.normal == float3(0, 1, 0))
    }

    // From (99.5, 1) again, a ray that descends only 0.005 m per meter. It would meet the level
    // plane after 200 m, at x = 299.5, where the terrain has ended. The second pass must look
    // no farther than the ray reaches: 5 m along it the ground is the slope.
    // On the ray y = 1 - 0.005 * (x - 99.5) and on the slope y = 0.5 * (x - 100), so
    // x = 51.4975 / 0.505 = 101.97525 and the distance is 2.47525 * sqrt(1 + 0.005^2) =
    // 2.47528 m.
    @Test("the second pass looks no farther than the ray reaches")
    func raySecondPassStaysWithinReach() throws {
        let hit = try #require(NarrowPhase.rayVsTerrain(origin: [99.5, 1, 50],
                                                        direction: simd_normalize(float3(1, -0.005, 0)),
                                                        maxDistance: 5,
                                                        terrain: makeFootOfAHillTerrain()))
        #expect(approxEqual(hit.distance, 2.47528))
        #expect(approxEqual(hit.normal, [-0.44721, 0.89443, 0]))
    }

    // MARK: - In a physics world

    /// Drops a sphere of radius 1 from (10, 5, -20) onto `ground` and returns its height after
    /// 20 s (1,200 updates of 1/60 s).
    private func heightOfSphereDropped(onto ground: RigidBody) -> Float {
        let sphere = makeSphere(at: [10, 5, -20], radius: 1, mass: 100, restitution: 1)
        let world = PhysicsWorld(entities: [sphere, ground], updateType: Self.solver)
        for _ in 0..<1_200 {
            world.update(deltaTime: 1.0 / 60.0)
        }
        return sphere.getPosition().y
    }

    // The same level ground twice: a plane at height 0, and a terrain whose samples are all
    // 50 m with its node at -50 m. The plane gets the terrain's restitution, 0.3 (a plane's
    // default is 1, and the sphere would bounce for ever). Both spheres come to rest a little
    // below one radius, because the position correction leaves a small overlap.
    @Test("a flat terrain behaves like a plane")
    func flatTerrainBehavesLikeAPlane() {
        let plane = PlaneRigidBody(detachedAt: .zero)
        plane.isStatic = true
        plane.restitution = 0.3
        let terrain = makeFlatTerrain(at: [0, -50, 0], samplesPerSide: 9, sampleHeight: 50)

        let heightOnPlane = heightOfSphereDropped(onto: plane)
        let heightOnTerrain = heightOfSphereDropped(onto: terrain)

        #expect(approxEqual(heightOnTerrain, heightOnPlane, tolerance: 1e-3))
        #expect(approxEqual(heightOnPlane, 0.9933, tolerance: 1e-3))
        #expect(approxEqual(heightOnTerrain, 0.9933, tolerance: 1e-3))
    }

    // A terrain that is one plane: 17 x 17 samples whose height is (column - 8) * 20 m, so the
    // ground rises 0.2 m per meter along +x (an angle of 11.31 degrees) and is 0 at x = 0.
    // There is no friction on these contacts, so the sphere slides, and the only force along
    // the slope is gravity's component g * sin(angle) = 9.81 * 0.2 / sqrt(1.04) = 1.9239 m/s^2.
    // The acceleration is measured as the gain in speed between 2 s and 6 s, after the first
    // bounces have died away.
    @Test("a sphere slides down a slope with the acceleration g times the sine of the slope")
    func sphereSlidesDownASlopeAtGravityTimesSine() throws {
        let samplesPerSide = 17
        let slope: Float = 0.2
        var heightSamples: [Float] = []
        for _ in 0..<samplesPerSide {
            for column in 0..<samplesPerSide {
                heightSamples.append(Float(column - 8) * 100 * slope)
            }
        }
        let terrain = TerrainRigidBody(detachedAt: .zero,
                                       heightSamples: heightSamples,
                                       samplesPerSide: samplesPerSide,
                                       sampleSpacing: 100)

        // Where the sphere would touch: its centre one radius from the plane along the
        // normal, which is 1 / normal.y above the ground under it. It starts 0.5 m higher.
        let radius: Float = 1
        let normalY = 1 / (1 + slope * slope).squareRoot()
        let startX: Float = 300
        let groundHeightAtStart = startX * slope
        let sphere = makeSphere(at: [startX, groundHeightAtStart + radius / normalY + 0.5, 30],
                                radius: radius, mass: 100, restitution: 1)
        let world = PhysicsWorld(entities: [sphere, terrain], updateType: Self.solver)

        var speedAfterTwoSeconds: Float = 0
        var largestDepth: Float = 0
        for update in 1...720 {
            world.update(deltaTime: 1.0 / 120.0)
            let depth = try #require(depthBelowSurface(of: sphere, on: terrain))
            largestDepth = max(largestDepth, depth)
            if update == 240 { speedAfterTwoSeconds = simd_length(sphere.velocity) }
        }
        let speedAfterSixSeconds = simd_length(sphere.velocity)

        let measuredAcceleration = (speedAfterSixSeconds - speedAfterTwoSeconds) / 4
        let expectedAcceleration = PhysicsWorld.standardGravity * slope * normalY
        #expect(abs(measuredAcceleration - expectedAcceleration) <= 0.01 * expectedAcceleration,
                "measured \(measuredAcceleration) m/s^2, expected \(expectedAcceleration) m/s^2")
        #expect(largestDepth <= 0.05, "the sphere sank \(largestDepth) m into the slope")
    }

    // Twenty spheres of different sizes dropped from 30 m above the terrain the scene draws,
    // for 20 s. A sphere's centre is under the surface when its depth is more than its radius,
    // so "below its own radius" is the statement that no centre is ever under the ground.
    @Test("nothing ends up below the real terrain")
    func nothingEndsBelowTheRealTerrain() throws {
        let terrain = makeSceneTerrain()
        var generator = SplitMix64(seed: 2026)
        var spheres: [SphereRigidBody] = []
        for _ in 0..<20 {
            let x = generator.float(in: -3000...3000)
            let z = generator.float(in: -3000...3000)
            let radius = generator.float(in: 0.5...5)
            let ground = try #require(terrain.surfaceUnder(worldX: x, worldZ: z))
            spheres.append(makeSphere(at: [x, ground.height + radius + 30, z],
                                      radius: radius, mass: 100, restitution: 0.3))
        }
        let world = PhysicsWorld(entities: spheres + [terrain], updateType: Self.solver)

        var largestDepth: Float = 0
        var largestDepthAsFractionOfRadius: Float = 0
        for _ in 0..<2_400 {
            world.update(deltaTime: 1.0 / 120.0)
            for sphere in spheres {
                let depth = try #require(depthBelowSurface(of: sphere, on: terrain),
                                         "a sphere left the terrain's window")
                largestDepth = max(largestDepth, depth)
                largestDepthAsFractionOfRadius = max(largestDepthAsFractionOfRadius, depth / sphere.collisionRadius)
            }
        }

        #expect(largestDepth < 0.5, "a sphere sank \(largestDepth) m")
        #expect(largestDepthAsFractionOfRadius < 1,
                "a sphere sank \(largestDepthAsFractionOfRadius) of its radius: its centre went under the ground")
    }

    // 300 m/s is 2.5 m per substep of 1/120 s, more than the sphere's diameter, so the sphere
    // can be past the surface before any test sees it touch. The terrain's box reaches far
    // down and the probe has no lower limit, so a centre under the surface still makes a
    // contact, and the response pushes the sphere back out. It then bounces away: after 2 s
    // it is in the air again, which is what a negative depth says.
    @Test("a body that arrives too fast to stop in one step is pushed back out")
    func aFastBodyIsPushedBackOut() throws {
        let terrain = makeSceneTerrain()
        let startGround = try #require(terrain.surfaceUnder(worldX: 500, worldZ: 500))
        let sphere = makeSphere(at: [500, startGround.height + 50, 500], radius: 1, mass: 100, restitution: 0.3)
        sphere.velocity = [0, -300, 0]
        let world = PhysicsWorld(entities: [sphere, terrain], updateType: Self.solver)

        var updatesWithTheCentreUnderTheSurface = 0
        for _ in 0..<240 {
            world.update(deltaTime: 1.0 / 120.0)
            let depth = try #require(depthBelowSurface(of: sphere, on: terrain))
            if depth > sphere.collisionRadius { updatesWithTheCentreUnderTheSurface += 1 }
        }

        #expect(updatesWithTheCentreUnderTheSurface <= 2)
        let finalDepth = try #require(depthBelowSurface(of: sphere, on: terrain))
        #expect(finalDepth < 0, "after 2 s the sphere is still \(finalDepth) m into the ground")
    }

    // With the broad phase off, the world tests every pair in the order of its entity list,
    // so the terrain is body A in some pairs and body B in others, and the plane-terrain pair
    // is visited too. The plane lies 5 m under the terrain's surface and must change nothing.
    @Test("the order of the bodies in the world does not matter")
    func entityOrderDoesNotMatter() {
        func restingHeight(order: (RigidBody, RigidBody, RigidBody) -> [RigidBody]) -> Float {
            let terrain = makeFlatTerrain(at: .zero, samplesPerSide: 3, sampleHeight: 0)
            let plane = PlaneRigidBody(detachedAt: [0, -5, 0])
            plane.isStatic = true
            let sphere = makeSphere(at: [10, 3, 10], radius: 1, mass: 10, restitution: 1)
            let world = PhysicsWorld(entities: order(terrain, plane, sphere), updateType: Self.solver)
            world.useBroadPhase = false
            for _ in 0..<600 {
                world.update(deltaTime: 1.0 / 60.0)
            }
            return sphere.getPosition().y
        }

        let terrainPlaneSphere = restingHeight { terrain, plane, sphere in [terrain, plane, sphere] }
        let planeTerrainSphere = restingHeight { terrain, plane, sphere in [plane, terrain, sphere] }
        let spherePlaneTerrain = restingHeight { terrain, plane, sphere in [sphere, plane, terrain] }

        #expect(approxEqual(terrainPlaneSphere, 0.9933, tolerance: 1e-3))
        #expect(approxEqual(planeTerrainSphere, 0.9933, tolerance: 1e-3))
        #expect(approxEqual(spherePlaneTerrain, 0.9933, tolerance: 1e-3))
    }
}

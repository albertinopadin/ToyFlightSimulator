//
//  BasicRigidBodies.swift
//  ToyFlightSimulator
//
//  Created by Albertino Padin on 5/14/26.
//

public final class SphereRigidBody: RigidBody {
    var collisionRadius: Float = 1.0 {
        didSet { invalidateWorldColliders() }
    }
    
    init(gameObject: GameObject, collisionRadius: Float = 1.0) {
        super.init(gameObject: gameObject)
        self.collisionRadius = collisionRadius
    }

    init(detachedAt position: float3, collisionRadius: Float = 1.0) {
        super.init(gameObject: nil, standalonePosition: position)
        self.collisionRadius = collisionRadius
    }
    
    // Same box as the base union over the one-sphere view, without the
    // rebuild.
    override func getAABB() -> AABB {
        return AABB(center: getPosition(), radius: collisionRadius)
    }

    /// One-sphere world view so the narrow phase has a single collider-based
    /// path. collisionRadius is world meters, so node scale is not applied;
    /// name and group are nil. `colliders` is ignored on this class: a
    /// compound body is a plain RigidBody.
    override internal func rebuildWorldColliders() {
        assert(colliders.isEmpty, "SphereRigidBody ignores `colliders` — use a plain RigidBody for compounds")
        
        worldCollidersScratch.removeAll(keepingCapacity: true)
        worldCollidersScratch.append(WorldCollider(shape: .sphere(radius: collisionRadius),
                                                   position: getPosition(),
                                                   rotation: matrix_identity_float3x3,
                                                   sourceIndex: nil,
                                                   name: nil,
                                                   group: nil))
    }
}

public final class PlaneRigidBody: RigidBody {
    /// Reach of the plane's broad-phase box along its two in-plane axes, in
    /// meters: the box runs from −unboundedExtent to +unboundedExtent in world
    /// coordinates there, wherever the plane's node is.
    ///
    /// Not centred on the node: the ground is a direct child of the scene, so
    /// the floating origin moves its node on every shift, and after a long
    /// flight the node can be any distance from the aircraft. A box centred on
    /// the node (it used to reach 10 km either side) then stops pairing the
    /// airframe with the ground. Only the offset along the normal locates the
    /// plane, and that one stays on the node (the 1 m slab in getAABB).
    ///
    /// Not .infinity: AABB.center is (min + max) / 2, and −∞ + ∞ is NaN.
    /// The value is Bullet's BT_LARGE_FLOAT for single precision
    /// (src/LinearMath/btScalar.h), chosen there so its square, 1e36, stays
    /// below Float.greatestFiniteMagnitude (3.4e38). Bullet's
    /// btStaticPlaneShape::getAabb returns ±BT_LARGE_FLOAT on all three axes;
    /// getAABB here keeps a thin slab along the normal instead, so a body far
    /// above the ground is not paired with it.
    static let unboundedExtent: Float = 1e18
    var collisionNormal: float3 = [0, 1, 0]
    
    init(gameObject: GameObject, collisionNormal: float3 = [0, 1, 0]) {
        super.init(gameObject: gameObject)
        // Normalize once at init so collision response can use the normal
        // directly without re-normalizing per contact.
        self.collisionNormal = collisionNormal.normalize()
    }

    init(detachedAt position: float3, collisionNormal: float3 = [0, 1, 0]) {
        super.init(gameObject: nil, standalonePosition: position)
        self.collisionNormal = collisionNormal.normalize()
    }
    
    /// Broad-phase box of the infinite plane: ±unboundedExtent along the two
    /// in-plane axes, and a 2 m slab (the node's coordinate ± 1 m) along the
    /// axis the normal is closest to.
    ///
    /// Known limitation: the slab is exact only for an axis-aligned normal.
    /// A tilted plane leaves its slab away from the node, and a normal with no
    /// component above 0.9 lands in the last (±Z) branch. Every scene's ground
    /// uses (0, 1, 0).
    override func getAABB() -> AABB {
        let position = getPosition()
        
        // Create a thin but wide AABB based on the plane's normal
        if abs(collisionNormal.y) > 0.9 {
            // Horizontal plane (normal points up/down)
            return AABB(
                min: float3(-Self.unboundedExtent, position.y - 1.0, -Self.unboundedExtent),
                max: float3(Self.unboundedExtent, position.y + 1.0, Self.unboundedExtent)
            )
        } else if abs(collisionNormal.x) > 0.9 {
            // Vertical plane (normal points left/right)
            return AABB(
                min: float3(position.x - 1.0, -Self.unboundedExtent, -Self.unboundedExtent),
                max: float3(position.x + 1.0, Self.unboundedExtent, Self.unboundedExtent)
            )
        } else {
            // Vertical plane (normal points forward/back)
            return AABB(
                min: float3(-Self.unboundedExtent, -Self.unboundedExtent, position.z - 1.0),
                max: float3(Self.unboundedExtent, Self.unboundedExtent, position.z + 1.0)
            )
        }
    }
}


/// The ground as a height field: a static body that carries a square grid of height samples
/// and, like `PlaneRigidBody`, no collider shapes. The narrow phase handles it at body level
/// (`NarrowPhase.shapeVsTerrain`): for each point of the other body that can touch the ground
/// it asks this body for the triangle below that point and tests against that triangle's
/// plane.
///
/// The grid is centred on the body's position, which is the terrain node's stored position in
/// the scene: x and z locate the middle of the grid, and y is the base the sample heights are
/// measured from. The terrain node is never rotated or scaled, so world and terrain-local
/// coordinates differ by one subtraction. Because the position comes from the node, a
/// recentre of the terrain and a floating-origin shift reach this body with no extra code.
///
/// Outside the grid there is no ground: a body there falls, as nothing is drawn there either.
///
/// Plan: plans/claude/procedural_terrain_collision_2026-12-13.md, Milestone 2.
final class TerrainRigidBody: RigidBody {
    /// The grid, row by row: a sample is element `row * samplesPerSide + column`, with columns
    /// along +X and rows along +Z. Meters above the body's height. These are the values the
    /// terrain's height texture is made from, so physics and the GPU read the same numbers.
    private(set) var heightSamples: [Float]
    /// Samples along one side of the grid. At least 2 (one cell).
    let samplesPerSide: Int
    /// Distance between neighbouring samples, in meters.
    let sampleSpacing: Float
    /// The largest value in `heightSamples`, in meters above the body's height. Stored, not
    /// computed, because `getAABB` and every probe read it; `replaceHeightSamples` keeps it
    /// current.
    private(set) var maxSampleHeight: Float
    
    /// Half the length of one side of the grid, in meters: the grid reaches this far from the
    /// body's position along X and along Z.
    var halfSideLength: Float { Float((samplesPerSide - 1)) * sampleSpacing / 2.0 }
    /// World height of the highest sample, in meters. Nothing wholly above it can touch the
    /// terrain.
    var highestSurfaceHeight: Float { getPosition().y + maxSampleHeight }
    
    /// The one place that validates the samples and sets up the static body.
    /// Exactly one of `gameObject` / `standalonePosition` is non-nil.
    /// The restitution of 0.3 is the one `StaticStructure` uses: the response takes the
    /// smaller restitution of a pair, so a body with a lower value keeps its own.
    private init(gameObject: GameObject?,
                 standalonePosition: float3?,
                 heightSamples: [Float],
                 samplesPerSide: Int,
                 sampleSpacing: Float) {
        precondition(samplesPerSide >= 2, "Samples per side must be at least 2, got \(samplesPerSide)")
        precondition(heightSamples.count == samplesPerSide * samplesPerSide,
                     "Number of height samples (\(heightSamples.count)) must be equal to samplesPerSide squared (\(samplesPerSide * samplesPerSide))")
        
        self.maxSampleHeight = heightSamples.max()!
        self.heightSamples = heightSamples
        self.samplesPerSide = samplesPerSide
        self.sampleSpacing = sampleSpacing
        super.init(gameObject: gameObject,
                   standalonePosition: standalonePosition,
                   restitution: 0.3,
                   isStatic: true,
                   shouldApplyGravity: false)
        
        categoryMask = CollisionCategory.world
    }
    
    /// The body of a terrain in a scene. Its position is `gameObject`'s stored position.
    convenience init(gameObject: GameObject, heightSamples: [Float], samplesPerSide: Int, sampleSpacing: Float) {
        self.init(gameObject: gameObject,
                  standalonePosition: nil,
                  heightSamples: heightSamples,
                  samplesPerSide: samplesPerSide,
                  sampleSpacing: sampleSpacing)
    }
    
    /// Detached body for Metal-free tests: no GameObject, position stored on the body.
    convenience init(detachedAt position: float3, heightSamples: [Float], samplesPerSide: Int, sampleSpacing: Float) {
        self.init(gameObject: nil,
                  standalonePosition: position,
                  heightSamples: heightSamples,
                  samplesPerSide: samplesPerSide,
                  sampleSpacing: sampleSpacing)
    }
    
    /// Swaps in a new grid of the same size. For the terrain that follows the aircraft: each
    /// recentre bakes new samples, and the body must get them in the same tick as the height
    /// texture and the node's new position, or bodies collide with the new heights at the old
    /// place.
    func replaceHeightSamples(with newHeightSamples: [Float]) {
        precondition(newHeightSamples.count == samplesPerSide * samplesPerSide,
                     "Number of height samples (\(newHeightSamples.count)) must be equal to samplesPerSide squared (\(samplesPerSide * samplesPerSide))")
        self.heightSamples = newHeightSamples
        self.maxSampleHeight = heightSamples.max()!
    }
    
    /// Broad-phase box: the grid's square, from as far down as a plane's box reaches up to the
    /// highest sample. The bottom is not the lowest sample, so a body that got below the
    /// surface is still paired with the terrain and pushed back out. It is not `-.infinity`
    /// for the reason given at `PlaneRigidBody.unboundedExtent`.
    override func getAABB() -> AABB {
        let center = getPosition()
        return AABB(min: [center.x - halfSideLength, -PlaneRigidBody.unboundedExtent, center.z - halfSideLength],
                    max: [center.x + halfSideLength, highestSurfaceHeight,            center.z + halfSideLength])
    }
    
    /// The drawn triangle under a world point: its height there as a world y in meters, and
    /// its unit normal. nil when the point is outside the grid. "World" is the frame stored
    /// positions are in (the current floating-origin frame), the same as `getPosition`.
    func surfaceUnder(worldX: Float, worldZ: Float) -> (height: Float, normal: float3)? {
        let center = getPosition()
        if let localSurface = TerrainHeightField.surface(heightSamples: heightSamples,
                                                         samplesPerSide: samplesPerSide,
                                                         sampleSpacing: sampleSpacing,
                                                         localX: worldX - center.x,
                                                         localZ: worldZ - center.z) {
            return (center.y + localSurface.height, localSurface.normal)
        } else {
            return nil
        }
    }
}

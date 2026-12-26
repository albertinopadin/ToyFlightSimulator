//
//  FlightboxWithTerrain.swift
//  ToyFlightSimulator
//
//  Created by Albertino Padin on 5/28/25.
//

final class FlightboxWithTerrain: GameScene {
    static let proceduralTerrainParams = ProceduralTerrainParameters()
    /// Which terrain this scene builds. `.heightMapImage` gives the older terrain, made from
    /// the image `mountain.png`.
    let terrainHeightSource: TerrainHeightSource = .procedural(params: proceduralTerrainParams)
    /// The terrain, set by `addTerrain`. Kept as a property so that the scene can reach it
    /// after `buildScene`: `doUpdate` asks it to follow the jet on every tick.
    var ground: TerrainObject!
    
    var attachedCamera = AttachedCamera(fieldOfView: 75.0,
                                        near: 0.01,
                                        far: 1000000.0)
    var sun = Sun(modelType: .Sphere)
    var quad = Quad()
    var capsule = CapsuleObject()
    let pointLight = PointLightObject()
    
    let jet = F22_CGTrader()
    
    /// The bodies of this scene and nothing else: every scene that simulates has its own world.
    /// With the procedural terrain it holds the terrain's body, the jet's and the test spheres'.
    /// With the image terrain it stays empty, and the jet moves kinematically.
    let physicsWorld = PhysicsWorld(updateType: .HeckerVerlet)
    /// The bodies `buildScene` collects while it builds. They are handed to `physicsWorld` in
    /// one call at its end.
    var entities: [RigidBody] = []
    
    private func addTerrain(heightSource: TerrainHeightSource) {
        switch heightSource {
            case .heightMapImage:
                let groundColor = float4(0.3, 0.7, 0.1, 1.0)
                ground = TerrainObject(size: [8, 8])
                ground.setColor(groundColor)
                ground.rotateX(Float(-20).toRadians)
                ground.setScale(100)
                addChild(ground)
            case .procedural(params: let params):
                // No scale and no rotation here. The heights are already meters, so a scale
                // would multiply them, and on a tilted terrain the height is no longer a
                // function of world x and z.
                //
                // 12,800 m on a side. With 129 samples per side that is one sample every
                // 100 m, the spacing the terrain's default parameters are chosen for: the
                // narrowest of the 4 octaves has cells 400 m wide, which is 4 samples.
                ground = TerrainObject.makeProceduralTerrain(params: params, sideLength: 12_800)
                addChild(ground)
                // `makeProceduralTerrain` has already made the terrain's body. The scene only
                // adds it to its world.
                if let groundRB = ground.rigidBody {
                    entities.append(groundRB)
                }
        }
    }
    
    /// Five spheres with radii of 1 to 5 m, to show that bodies land on the ground that is
    /// drawn. They stand in a row along x, 15 m apart and centred on `startX`, 60 m ahead of
    /// the jet (+z is forward), each with its lowest point 20 m above the ground below it.
    ///
    /// Sphere contacts have no friction, so after landing the spheres do not stop: the ground
    /// there slopes 2.1 to 2.8 degrees toward the jet, and they slide down it with 0.37 to
    /// 0.47 m/s2. If the jet is still parked after about 17 s, the 4 m sphere meets its nose at
    /// 4 m/s and the 5 m sphere its right wing a little later. The console reports both. The jet
    /// has 300 times the mass of a sphere and stays where it is.
    private func addDropTestSpheres(terrainBody: TerrainRigidBody, aheadOfX startX: Float, aheadOfZ startZ: Float) {
        for sphereIdx in 0..<5 {
            let radius = Float(1 + sphereIdx)
            let x = startX + Float(sphereIdx - 2) * 15
            let z = startZ + 60
            // nil only outside the terrain's grid, which reaches 6.4 km from its centre.
            if let groundUnderSphere = terrainBody.surfaceUnder(worldX: x, worldZ: z) {
                let sphere = Sphere()
                // The sphere mesh has a radius of 1 m, so the scale is the radius in meters:
                // the drawn size and `collisionRadius` below are the same.
                sphere.setScale(radius)
                sphere.setColor(randomPaletteColor())
                sphere.setPosition([x, groundUnderSphere.height + radius + 20, z])
                let sphereRB = SphereRigidBody(gameObject: sphere, collisionRadius: radius)
                sphereRB.mass = 100
                sphereRB.restitution = 0.3
                entities.append(sphereRB)
                addChild(sphere)
            }
        }
    }
    
    /// Gives the jet what `FlightboxWithPhysics.applyAircraftSwap` gives the same aircraft: a
    /// flight model, a body with the F-22's colliders, and landing gear. From then on the jet
    /// flies by forces and torques inside the physics step and stands on its wheels, and
    /// `Aircraft.doUpdate` no longer moves it.
    ///
    /// Call it before `physicsWorld.setEntities(entities)`: the body only joins `entities` here.
    private func makeJetAPhysicsAircraft() {
        // Mass and inertia come from the flight model. `Aircraft` copies them into the body
        // whichever of the two is set first.
        jet.flightModel = F22SimpleFlightModel()
        // `RigidBody.init` makes this body `jet.rigidBody`, and `Aircraft` then installs the
        // force hook that runs the flight model, the attitude controller and the gear.
        let jetBody = RigidBody(gameObject: jet)
        jetBody.colliders = AircraftColliderSpec.spec(for: .f22_cgtrader)
        jetBody.restitution = 0.2
        jet.gearSuspension = LandingGearSuspension(struts: AircraftLandingGearSpec.spec(for: .f22_cgtrader))
        // Console lines: [Touchdown], [Liftoff] and [GearOverload] from the gear, [CRASH] and
        // [Scrape] when a part of the airframe touches something.
        let reporter = TouchdownReporter(bodyLabel: jet.getName())
        jet.gearSuspension?.onLandingGearEvent = { event in
            reporter.report(event)
        }
        // `other` is the body the jet touched, not the jet. The closing velocity needs both, at
        // the contact point: the terrain never moves, so its velocity alone would make every
        // crash a scrape at 0 m/s. Weak, because the jet owns the body that owns this closure.
        jetBody.onContact = { [weak jet] contact, other in
            guard let jet, let body = jet.rigidBody else { return }
            let closingVelocity = body.stepStartVelocity(atWorldPoint: contact.point) -
                                  other.stepStartVelocity(atWorldPoint: contact.point)
            reporter.reportAirframeContact(contact,
                                           preImpactRelativeVelocity: closingVelocity,
                                           isGearDown: jet.isGearDown,
                                           against: other)
        }
        entities.append(jetBody)
    }

    override func buildScene() {
        addTerrain(heightSource: terrainHeightSource)
        
        addCamera(attachedCamera)
        attachedCamera.attach(to: jet, offset: jet.cameraOffset)
        jet.chaseCamera = attachedCamera
        
        // Where the jet starts and the height of its flat floor, in meters in the frame this
        // scene is built in. `sunDirection` points from the ground toward the sun.
        var jetHeight: Float
        var jetX: Float = 0
        var jetZ: Float = 0
        let sunDirection: float3
        let kinematicFloorHeightInOriginalFrame: Float
        switch terrainHeightSource {
            case .procedural(params: let params):
                // Procedural heights lie between -heightAmplitude and +heightAmplitude. The
                // floor is at the lowest ground there can be: a floor at 0 would stop the jet in
                // mid-air above every valley. This jet height, 200 m above the highest ground
                // there can be, and the floor are only the fallback for a terrain without a
                // collision body: the jet then has no body either and moves kinematically. The
                // start on the ground is set below, when the height of the ground is known.
                jetHeight = (params.heightAmplitude + 200).toFloat()
                kinematicFloorHeightInOriginalFrame = -params.heightAmplitude.toFloat()
                // The direction the sun had when the jet started at the fallback height and the
                // light was aimed by the sun's position, 100 m above the jet: (0, 900, 4) with
                // the default amplitude of 600 m.
                sunDirection = [0, params.heightAmplitude.toFloat() + 300, 4]
                
                guard let terrainBody = ground.rigidBody as? TerrainRigidBody else {
                    print("[\(String(describing: Self.self)) \(#function)] terrain height source was procedural but rigid body was not TerrainRigidBody: \(String(describing: ground.rigidBody))")
                    break
                }
                
                // A place in a valley, inside one drawn triangle that slopes 0.64 degrees. All
                // three wheels stand on that triangle, and the slope is below the 1.15 degrees
                // that rolling resistance holds without brakes, so the parked jet does not roll.
                // With the default parameters the ground there is at -172.39 m.
                let startX: Float = 30
                let startZ: Float = 60
                if let groundUnderStart = terrainBody.surfaceUnder(worldX: startX, worldZ: startZ) {
                    jetX = startX
                    jetZ = startZ
                    // The wheels reach 2.05 m below the jet's origin, so the jet drops 0.15 m
                    // onto its gear and settles with its origin 1.93 m above the ground.
                    jetHeight = groundUnderStart.height + 2.2
                    makeJetAPhysicsAircraft()
                }
                
                addDropTestSpheres(terrainBody: terrainBody, aheadOfX: startX, aheadOfZ: startZ)
                
            case .heightMapImage:
                // The floor is at the height of the terrain's centre. This terrain is tilted,
                // so the jet can pass under its high side and stops above its low side.
                jetHeight = 100
                kinematicFloorHeightInOriginalFrame = 0
                // As above, with this source's jet height: (0, 200, 4).
                sunDirection = [0, jetHeight + 100, 4]
        }

        jet.setPosition(jetX, jetHeight, jetZ)
        // Only a jet without a body uses the floor (`Aircraft.doUpdate`, the kinematic path):
        // the image source, or the fallback above. It is not ground contact, and such a jet can
        // fly through a hill. The floor only keeps it from falling forever. A jet with a body
        // ignores it: the terrain's body and the landing gear hold it up.
        jet.kinematicFloorHeightInOriginalFrame = kinematicFloorHeightInOriginalFrame
        addChild(jet)
        let jetPos = jet.getPosition()
        
        capsule.setPosition(-8, jetPos.y, -10)
        capsule.rotateZ(Float(90).toRadians)
        addChild(capsule)
        
        setupDefaultSky()
        
        // The position only places the sun node and its visible marker, sunBall. It does not aim
        // the light. It cannot any more: the jet starts at about -170 m, so this position is at
        // y = -70, below height 0. A direction read from it would point down, the light would
        // come from under the ground, and the terrain would get ambient light only.
        sun.setPosition(0, jetPos.y + 100, 4)
        // Explicit direction: the sun node then shifts with the floating origin like any other
        // node, so its stored position stays equal to sunBall's. The sun node itself is not drawn.
        // TODO: Why does a direction with z = 0 result in much darker lighting ???
        sun.setLightDirection(sunDirection)
        sun.setLightBrightness(1.0)
//        sun.setLightBrightness(0.2)
        sun.setLightColor(1, 1, 1)
        sun.setLightAmbientIntensity(0.4)
        sun.setLightDiffuseIntensity(0.5)
//        sun.setLightDiffuseIntensity(0)
        addLight(sun)
        
        let sunBall = Sphere()
        sunBall.setColor(RED_COLOR)
        sunBall.setPosition(sun.getPosition())
        addChild(sunBall)
        
        let f16 = F16(shouldUpdateOnPlayerInput: false)
        f16.setPosition(0, jetPos.y + 10, jetPos.z - 15)
        f16.rotateY(Float(-90).toRadians)
        addChild(f16)
        
//        quadMaterial.shininess = 10
        quad.setColor([0, 0.4, 1.0, 1.0])
        quad.setPositionZ(1)
        quad.setPositionY(jetPos.y + 14)
        addChild(quad)
        
        let debugLine = Line(startPoint: [0, 0, 0],
                             endPoint: [0, jetPos.y + 50, 0],
                             color: [1, 0, 0, 1])
        addChild(debugLine)
        
        let sphereBluePos = float3(x: jetPos.x + 1, y: jetPos.y, z: jetPos.z - 2)
        let sphereBlue = Sphere()
        sphereBlue.setPosition(sphereBluePos)
        sphereBlue.setScale(1.5)
        sphereBlue.setColor([0.0, 0.0, 1.0, 0.4])
        addChild(sphereBlue)
        
        let sphereRedPos = float3(x: jetPos.x - 1, y: jetPos.y, z: jetPos.z - 2)
        let sphereRed = Sphere()
        sphereRed.setPosition(sphereRedPos)
        sphereRed.setScale(1.5)
        sphereRed.setColor([1.0, 0.0, 0.0, 0.4])
        addChild(sphereRed)
        
        pointLight.setPosition(jetPos.x, jetPos.y + 1, jetPos.z + 1)
        pointLight.setColor(RED_COLOR)
        pointLight.setLightColor(RED_COLOR.xyz)
        addLight(pointLight)
        
        print("Flightbox scene children:")
        for child in children {
            print(child.getName())
        }
        
        TextureLoader.PrintCacheInfo()
        print("Total Submesh count: \(SceneManager.SubmeshCount)")
        
        // Once, at the end, when every body of the scene is in the list.
        physicsWorld.setEntities(entities)
    }
    
    override func doUpdate() {
        super.doUpdate()

        // The terrain follows the jet. The call is here because a scene's doUpdate runs
        // before its children update: when the terrain recentres, its own update() caches the
        // new position later in this same tick, so the new texture and the new position reach
        // the same frame.
        //
        // The focus is the jet's position in the scene's original frame: its stored position
        // plus the offset total, added in Double. The jet is a direct child of the scene, so
        // a floating-origin shift subtracts from its stored position exactly what it adds to
        // the total, and the sum does not change. The camera's world position would not do:
        // the camera is parented to the jet, and on the tick after a shift it is still about
        // 1 km off until the jet has updated.
        //
        // The jet moves later in this tick (with a body in the physics step below, without one
        // in its own doUpdate), so the focus is one tick old. That is a few meters at most,
        // against a threshold of 400 m.
        //
        // The offset is read once, so the focus and the position `follow` stores are computed
        // from the same value.
        let floatingOriginOffset = SceneManager.floatingOriginOffset
        let focusPositionInOriginalFrame = jet.getPosition().toDouble3() + floatingOriginOffset
        ground.follow(focusPositionInOriginalFrame: focusPositionInOriginalFrame,
                      floatingOriginOffset: floatingOriginOffset)
        
        // After `follow`, so that a step never reads a terrain that is about to move: `follow`
        // replaces the samples and moves the terrain node in one call, and the bodies are tested
        // against both here. The world cuts the frame time into fixed steps of 1/120 s and takes
        // at most 8 per call. The bodies move their nodes now, and the scene's children update
        // after this function, so the new positions are drawn in this frame.
        physicsWorld.update(deltaTime: GameTime.DeltaTime.toFloat())
        
//        InputManager.HasDiscreteCommandDebounced(command: .Pause) {
//            paused.toggle()
//        }
        
        let fdTime = Float(GameTime.DeltaTime)
        
        quad.rotateZ(fdTime)
        pointLight.setPosition(jet.getPositionX(),
                               jet.getPositionY() + (sin(Float(GameTime.TotalGameTime)) * 0.5),
                               jet.getPositionZ())
        
//        InputManager.handleMouseClickDebounced(command: .ClickSelect) {
//            print("Mouse position in window: \(Mouse.GetMouseWindowPosition())")
//            print("Mouse position in viewport: \(Mouse.GetMouseViewportPosition())")
//        }
    }
}



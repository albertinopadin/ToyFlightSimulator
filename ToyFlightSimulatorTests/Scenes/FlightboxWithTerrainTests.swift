//
//  FlightboxWithTerrainTests.swift
//  ToyFlightSimulatorTests
//
//  Milestone 5 of plans/claude/procedural_terrain_collision_2026-12-13.md: the jet of
//  FlightboxWithTerrain is a physics aircraft that stands on the procedural terrain. The parts
//  are tested without Metal (TerrainCollisionTests, GearSuspensionWorldTests). What is left is
//  the wiring in the scene, so these tests build the real scene and step it with its own
//  update(): the terrain follows the jet, the physics world steps, the jet updates.
//
//  App-hosted: the scene loads its models and textures. Building it does not touch the game
//  that runs in the host app. The test bundle compiles ToyFlightSimulator Shared itself, so
//  SceneManager, CameraManager, LightManager and GameTime are the bundle's own copies here
//  (measured 2026-12-25: SceneManager.CurrentScene stays nil in a test while the host app
//  draws its scene). `withScene` checks that before it builds anything, and cleans the copies
//  up again for the tests that run later.
//
//  Two things are not covered here. The floating-origin shift is private to
//  SceneManager.Update, which needs the renderer's buffers; TerrainHeightTextureTests covers
//  a shift of the terrain's body. No key is pressed in a test, so nobody flies the jet.
//

import Foundation
import Testing
import simd
@testable import ToyFlightSimulator

@Suite("FlightboxWithTerrain: the jet on the terrain", .tags(.scenes, .physics), .serialized)
struct FlightboxWithTerrainTests {
    private static let ticksPerSecond = 60

    /// Builds the scene as SceneManager.SetScene does, hands it to `body`, and removes it.
    private func withScene(_ body: (FlightboxWithTerrain) throws -> Void) throws {
        try #require(SceneManager.CurrentScene == nil,
                     "a scene is already running on these statics: building another would take over its camera and draw lists")
        SceneManager.SetScene(.FlightboxWithTerrain, rendererType: .TiledMSAATessellated)
        defer {
            SceneManager.TeardownScene()
            SceneManager.CurrentScene = nil
            SceneManager.Paused = false
            // KinematicFloorTests runs a doUpdate that reads DeltaTime.
            GameTime.UpdateTime(0)
        }
        try body(try #require(SceneManager.CurrentScene as? FlightboxWithTerrain))
    }

    private func run(_ scene: FlightboxWithTerrain, seconds: Int) {
        for _ in 0..<seconds * Self.ticksPerSecond {
            GameTime.UpdateTime(1 / Double(Self.ticksPerSecond))
            scene.update()
        }
    }

    private func terrainBody(of scene: FlightboxWithTerrain) throws -> TerrainRigidBody {
        try #require(scene.ground.rigidBody as? TerrainRigidBody)
    }

    /// The distance from the jet's origin to the drawn triangle under it, along the triangle's
    /// normal, in meters.
    private func heightOfTheJetAboveTheGround(in scene: FlightboxWithTerrain) throws -> Float {
        let position = scene.jet.getPosition()
        let ground = try #require(try terrainBody(of: scene).surfaceUnder(worldX: position.x, worldZ: position.z))
        return (position.y - ground.height) * ground.normal.y
    }

    /// Names of the jet's colliders that touched something, collected in front of the scene's
    /// own handler, which still runs.
    private final class AirframeContactRecorder {
        private(set) var colliderNames: Set<String> = []

        init(watching body: RigidBody) {
            let handlerOfTheScene = body.onContact
            body.onContact = { [weak self] contact, other in
                self?.colliderNames.insert(contact.colliderNameA ?? "?")
                handlerOfTheScene?(contact, other)
            }
        }
    }

    // MARK: - The start

    @Test("the jet starts as a physics aircraft: one body with the F-22's colliders, mass and inertia, gear down, 2.2 m above the ground")
    func jetStartsAsAPhysicsAircraft() throws {
        try withScene { scene in
            let jetBody = try #require(scene.jet.rigidBody)
            #expect(scene.entities.filter { $0 === jetBody }.count == 1)
            #expect(scene.entities.filter { $0 is TerrainRigidBody }.count == 1)

            #expect(!jetBody.isStatic)
            #expect(jetBody.shouldApplyGravity)
            #expect(jetBody.restitution == 0.2)
            #expect(jetBody.colliders.map(\.name) == AircraftColliderSpec.spec(for: .f22_cgtrader).map(\.name))
            // Both come from the flight model. Without it the jet has a mass of 1 kg and cannot
            // pitch or roll on its gear.
            #expect(jetBody.mass == F22SimpleFlightModel().mass)
            #expect(jetBody.hasFiniteInertia)

            // Three struts, and gear that is down from the first tick: a jet that starts with
            // its gear up drops onto its fuselage.
            #expect(scene.jet.gearSuspension?.struts.count == 3)
            #expect(scene.jet.isGearDown)

            let start = scene.jet.getPosition()
            let ground = try #require(try terrainBody(of: scene).surfaceUnder(worldX: 30, worldZ: 60))
            #expect(approxEqual(start, [30, ground.height + 2.2, 60], tolerance: 1e-3))
        }
    }

    // MARK: - On its wheels

    @Test("the jet drops onto its wheels and stays: the ride height and compressions of the plan, no airframe contact, no creep")
    func jetSettlesOnItsWheelsAndStays() throws {
        try withScene { scene in
            let jetBody = try #require(scene.jet.rigidBody)
            let suspension = try #require(scene.jet.gearSuspension)
            let contacts = AirframeContactRecorder(watching: jetBody)

            run(scene, seconds: 5)
            let settledPosition = scene.jet.getPosition()
            // Not longer than 10 s in all: at about 17 s the first test sphere slides into the
            // jet's nose (see addDropTestSpheres).
            run(scene, seconds: 5)

            // GearSuspensionWorldTests.parksOnTheRealTerrain has the same numbers for the same
            // place, from a detached body and a stand-in for Aircraft.
            #expect(abs(try heightOfTheJetAboveTheGround(in: scene) - 1.929) <= 0.02)
            #expect(suspension.weightOnWheels)
            #expect(abs(suspension.compressions[0] - 0.163) <= 0.01, "nose")
            #expect(abs(suspension.compressions[1] - 0.116) <= 0.01, "left main")
            #expect(abs(suspension.compressions[2] - 0.112) <= 0.01, "right main")
            #expect(contacts.colliderNames.isEmpty, "only the wheels touch the ground")
            #expect(simd_length(scene.jet.getPosition() - settledPosition) < 0.01)
        }
    }

    @Test("the jet stands on the ground 1 km away too, after the terrain has recentred under it")
    func jetStandsOnTheGroundAfterARecentre() throws {
        try withScene { scene in
            let jetBody = try #require(scene.jet.rigidBody)
            run(scene, seconds: 2)

            // A flight in one step. The window reaches 6.4 km, so the ground is known there
            // before the recentre. (970, 530) is inside one triangle with a slope of 0.57
            // degrees: a level jet put down on a steep slope would touch it with a wing.
            let ground = try #require(try terrainBody(of: scene).surfaceUnder(worldX: 970, worldZ: 530))
            jetBody.setPosition([970, ground.height + 2.2, 530])
            jetBody.velocity = .zero
            jetBody.angularVelocity = .zero
            let contacts = AirframeContactRecorder(watching: jetBody)
            run(scene, seconds: 3)

            // 9.7 and 5.3 samples: the nearest multiples of 4 are 8 and 4.
            #expect(scene.ground.centerSampleIndexX == 8)
            #expect(scene.ground.centerSampleIndexZ == 4)
            #expect(scene.jet.gearSuspension?.weightOnWheels == true)
            #expect(abs(try heightOfTheJetAboveTheGround(in: scene) - 1.929) <= 0.02)
            #expect(contacts.colliderNames.isEmpty)
        }
    }

    // MARK: - The console line of an airframe contact

    /// One airframe contact as the physics step would report it to the scene's handler. The
    /// velocities are the ones the two bodies had when the substep began, before the collision
    /// changed them.
    struct ContactCase: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let colliderName: String
        /// From the jet's origin to the contact point, meters, world axes.
        let offsetOfTheContactPoint: float3
        /// Unit length, from the other body toward the jet.
        let normal: float3
        var velocityOfTheJet: float3 = .zero
        var angularVelocityOfTheJet: float3 = .zero
        /// nil: the jet hits the terrain. A value: it hits a test sphere with this velocity.
        var velocityOfTheSphere: float3? = nil
        let expectedLine: String
    }

    @Test("an airframe contact is classified by the closing speed at the contact point", arguments: [
        // The terrain never moves, so all of the closing speed is the jet's own.
        ContactCase(testDescription: "the jet falls onto the terrain at 5 m/s",
                    colliderName: "fuselage", offsetOfTheContactPoint: [0, -1, 0], normal: [0, 1, 0],
                    velocityOfTheJet: [0, -5, 0],
                    expectedLine: "[CRASH] F-22_CGTrader.fuselage hit Terrain at 5.00 m/s (gear down)"),
        // Below AirframeContactClassifier.impactSpeedThreshold, 2 m/s.
        ContactCase(testDescription: "the jet touches the terrain at 1 m/s",
                    colliderName: "fuselage", offsetOfTheContactPoint: [0, -1, 0], normal: [0, 1, 0],
                    velocityOfTheJet: [0, -1, 0],
                    expectedLine: "[Scrape] F-22_CGTrader.fuselage hit Terrain at 1.00 m/s (gear down)"),
        // The origin is at rest. 6 m out on the right wing, 1 rad/s of roll is 6 m/s down.
        ContactCase(testDescription: "a rolling jet strikes the terrain with its wing",
                    colliderName: "wings", offsetOfTheContactPoint: [6, 0, 0], normal: [0, 1, 0],
                    angularVelocityOfTheJet: [0, 0, -1],
                    expectedLine: "[CRASH] F-22_CGTrader.wings hit Terrain at 6.00 m/s (gear down)"),
        // The jet is parked and the sphere comes to it, as in the scene.
        ContactCase(testDescription: "a sphere rolls into the parked jet at 4 m/s",
                    colliderName: "fuselage", offsetOfTheContactPoint: [0, 0, 10], normal: [0, 0, -1],
                    velocityOfTheSphere: [0, 0, -4],
                    expectedLine: "[CRASH] F-22_CGTrader.fuselage hit Sphere at 4.00 m/s (gear down)"),
    ])
    func airframeContactIsClassifiedByTheClosingSpeed(_ contactCase: ContactCase) throws {
        try withScene { scene in
            let jetBody = try #require(scene.jet.rigidBody)
            jetBody.stepStartVelocity = contactCase.velocityOfTheJet
            jetBody.stepStartAngularVelocity = contactCase.angularVelocityOfTheJet

            let otherBody: RigidBody
            if let velocityOfTheSphere = contactCase.velocityOfTheSphere {
                otherBody = try #require(scene.entities.first { $0 is SphereRigidBody })
                otherBody.stepStartVelocity = velocityOfTheSphere
            } else {
                otherBody = try terrainBody(of: scene)
            }

            let contact = Contact(normal: contactCase.normal,
                                  depth: 0.01,
                                  point: scene.jet.getPosition() + contactCase.offsetOfTheContactPoint,
                                  colliderNameA: contactCase.colliderName, colliderGroupA: nil,
                                  colliderNameB: nil, colliderGroupB: nil)
            let handler = try #require(jetBody.onContact)
            let console = try captureStandardOutput { handler(contact, otherBody) }

            // `contains`, not `==`: the host app may print while the output is redirected.
            #expect(console.contains(contactCase.expectedLine + "\n"), "the console said: \(console)")
        }
    }

    /// What `work` prints. The reporter can only print, so the console line is the one result
    /// there is to check. Standard output goes to a temporary file for as long as `work` runs.
    private func captureStandardOutput(while work: () -> Void) throws -> String {
        let capturedOutput = try #require(tmpfile())
        defer { fclose(capturedOutput) }

        // Before each switch, `print`'s buffer is emptied into the output it belongs to.
        fflush(stdout)
        let realStandardOutput = dup(STDOUT_FILENO)
        try #require(realStandardOutput >= 0)
        dup2(fileno(capturedOutput), STDOUT_FILENO)
        work()
        fflush(stdout)
        dup2(realStandardOutput, STDOUT_FILENO)
        close(realStandardOutput)

        rewind(capturedOutput)
        var bytes: [UInt8] = []
        while case let byte = fgetc(capturedOutput), byte != EOF { bytes.append(UInt8(byte)) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

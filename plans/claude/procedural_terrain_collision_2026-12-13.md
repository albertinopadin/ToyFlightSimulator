# Procedural Terrain Collision — Implementation Plan

**Started:** 2026-12-13 · **Agent:** claude
**Design source:** `research/claude/planet_scale_terrain_research_2026-11-12.md`, section 1.2.9
(rules 1, 2, 4 and 5 and its "Limit" paragraph) and section 2.2 step 8. The terrain it collides
with is the one built by `plans/claude/procedural_terrain_generation_2026-11-22.md`
(Milestones 2 to 4: the bake, the height texture and `TerrainObject.follow`).
**Status:** complete (Milestones 1 to 5 landed); two in-app checks of Milestone 5 are open
**Related plans:** `plans/claude/procedural_terrain_generation_2026-11-22.md` (it lists ground
contact under "Not in scope" and names this as the later plan);
`plans/claude/compound_rigid_bodies_implementation_plan_simplified.md` (the narrow phase, the
plane path and the gear struts that this plan extends).

## How this document works

- The owner writes the code from the pseudocode. The agent implements a milestone only when asked.
- Milestones are edited in place to match the code. History goes in the Changelog, newest first,
  one line per entry.
- A milestone header gets `✅ (landed YYYY-MM-DD, <commit>)` when it lands. Checkboxes (`- [ ]`)
  track the items inside it.
- Review findings that change the plan are folded in; the changelog line names the review and
  says which numbers were re-checked with a scratch script.

## Changelog

- **2026-12-25** — Milestone 5 landed (4af4531), written by the owner and reviewed by the agent. The
  review found one defect: the `onContact` handler gave the reporter `body.stepStartVelocity`,
  where `body` was the handler's second argument, the other body. The terrain never moves, so
  every crash was a `[Scrape]` at 0 m/s. The owner approved the fix (the closing velocity at the
  contact point, as in `applyAircraftSwap`). The agent added comments, five tests (listed in the
  milestone; the plan had none) and the changes to `CLAUDE.md` and `.claude/rules/physics.md`. The
  milestone now matches the code: the kinematic floor keeps its value of −`heightAmplitude`,
  because the fallback without a terrain body still needs it and a jet with a body ignores it.
  One effect the plan missed is added: the test spheres slide into the parked jet. Run, in copies
  of the project: the whole macOS suite, one test at a time (658 Swift Testing tests in 83 suites
  and 20 XCTest tests, no failure); six one-line changes to the wiring, each caught by at least one
  new test; the iOS build; and the app with scripted flights (parked for 45 s, into a hillside with
  the old and the new handler, gear up, 3 km away and down again, a take-off, a scene reset, the
  image source). Metal API validation logs nothing for the parked jet, the reset and the image
  source. Not run: tvOS (the scheme does not build), a landing on a hillside, the frame rate
  against the one before, and flying by hand.
- **2026-12-24** — Milestone 4 landed (1d928ba), written by the owner and reviewed by the agent. The
  review found one defect: the suspension passed `strut.restLength` as the ray's `maxDistance`,
  not `strut.reach * pose.uniformScale`. The ground was then first seen one wheel radius into the
  travel (for the mains, the whole travel), on planes too: the F-22 parked on the flat runway
  bounced between 1.07 and 2.87 m, and nine tests of `GearSuspensionWorldTests` failed. The owner
  approved the one-line fix. The agent added comments, the plan's ten tests, three more (listed in
  the milestone) and the change to `.claude/rules/physics.md`. The edge case of a ray across two
  creases is corrected: it can happen next to a sample, and is off by under 2 mm there. Run, with
  scratch copies of the physics files: every measured value below, reproduced; the plane results
  before and after the change, the same bits over 15 runs of 2,400 substeps; 19 one-line changes
  to the code, 18 caught at first and the last one after `rayThatLandsBeforeACrease` was added.
  Run, in a copy of the project: the whole macOS suite, one test at a time (653 Swift Testing
  tests in 82 suites and 20 XCTest tests, no failure); the iOS build; and the app in
  `FlightboxWithPhysics` for 30 s, where the jet falls from 100 m and bounces twice; the console
  shows no liftoff after its third touchdown. Not run: tvOS (the scheme does not build), and a
  jet on the terrain in the app (Milestone 5).
- **2026-12-22** — Milestone 3 landed (25a389a), written by the owner and reviewed by the agent.
  The review found no defect. The agent added comments, five tests (the plan's three, one for a
  floating-origin shift and one that drops a sphere) and the changes to `CLAUDE.md` and
  `.claude/rules/physics.md`. The milestone now matches the code: the jet's start values are
  variables with the old air start as a fallback, a terrain without a body prints a message and
  keeps that fallback (the plan said to stop), and the spheres get a random palette colour. The
  range of the spheres' acceleration is corrected to 0.37 to 0.47 m/s² (it said 0.4 to 0.5).
  Run: the replay under "Verification commands"; the whole macOS suite, one test at a time, in a
  private DerivedData folder (640 Swift Testing tests in 82 suites and 20 XCTest tests, no
  failure); four one-line changes to the wiring in a scratch copy (no hand-over in `follow`, no
  body, a detached body, a spacing 1 % too large), each of which fails at least three tests; the
  iOS build; and the app from that copy, renderer `TiledMSAATessellated`. In the app the five
  spheres land, settle at a depth of 0.0067 m and slide downhill, and stay on the ground through
  recentres and floating-origin shifts until they leave the window; a scene reset and the image
  source behave as the edge cases below say; Metal API validation logs nothing. Not run: tvOS
  (the scheme does not build), the frame rate in the stats overlay against the one before this
  milestone, and flying by hand (the test flight moved the jet with a line of code).
- **2026-12-16** — Milestones 1 and 2 landed (409bc27), written by the owner and reviewed by
  the agent. The review found one defect: in the box case of `shapeVsTerrain` the corner depths
  were compared with "equal to", not "deeper than", so a box kept its first touching corner
  (in `boxReportsItsDeepestCorner`: depth 1.07864 at z = 53 instead of 1.86310 at z = 47). The
  owner approved the one-line fix. The agent added comments, the two test files and a paragraph
  in `.claude/rules/physics.md`. The milestones now match the code: `surfaceUnder(worldX:worldZ:)`
  is the method's name (it was `surface(underWorldX:worldZ:)`; Milestones 3 and 4 are renamed
  too), the two initializers share one private initializer, the file has no import line, and
  `triangleSurface` takes `height01` before `height10`. The world tests use `.HeckerVerlet`;
  the plan had not named the solver, and its measured values are reproduced with that one only
  (0.9933 m at rest; `.NaiveEuler` gives 0.9991 m and 0.9968 m). Three tests were added to Milestone 2's
  twelve. Run: the package under "Verification commands" (23 tests pass; with the "equal to"
  comparison only the box test fails; of 21 one-line changes to the code, 20 failed at least
  one test, and the 21st, an exclusive contact gate, fails `touchingIsAContact`, which was
  added for it); the whole macOS suite, one test at a time, in a private DerivedData folder
  (635 Swift Testing tests in 82 suites and 20 XCTest tests, no failure; before the fix, the
  box test alone failed); the iOS build. Not run: tvOS (the scheme does not build), and the
  app, which these milestones do not change.
- **2026-12-16** — Two clarifications from the owner's implementation of Milestones 1 and 2; no
  expected value changed. (1) `signFromBit`, which `shapeVsTerrain` called without a definition,
  is now defined above it (a bit of 0 gives −1, a bit of 1 gives +1), with a note on where to
  write it, and `boxReportsItsDeepestCorner` says why the mapping matters. (2) The four sample
  reads in `surface` are unchanged, because they were correct, but now carry a comment that
  says which neighbour each one is: the first implementation read `height10_m` and `height01_m`
  from each other's index. The worked example now gives its grid by array element (104 in
  element 2, 103 in element 6) and `workedExampleCell` names each corner, because a test grid
  built with the same misreading hides the mistake. `workedExampleSurface`,
  `surfaceEqualsTheBakeAtEverySample` and the first row of Pitfalls now say which tests catch
  the exchange; the row named `splitFollowsThePatchQuadrant` and `workedExampleCell`, and
  neither calls `surface`. Re-checked with scratch scripts (inputs under "Verification
  commands"). With the reads exchanged: the worked example gives 101.7 and normal
  (−0.02998, 0.99935, 0.01999), or 102.2 again when elements 2 and 6 of the grid are exchanged
  too; the box test gives depth 5.98; 256 of the bake's 16,641 samples differ, by up to
  59.46 m. With the plan's reads: 102.2 and (−0.03995, 0.99875, 0.02996); no sample of the bake
  differs; the box test gives depth 1.86310 at (131.6346, 6.3269, 47), or at z = 53 with the
  mapping of `signFromBit` reversed. Not run: the test suite. Nothing in the source was
  changed.
- **2026-12-13** — The split measurement was saved in the repo at the owner's request, as
  `debugging/claude/terrain_tessellator_split_2026-12-13.swift` (owner decision 6, now closed).
  The saved file also compares every cell with the rule and exits with status 1 when a cell
  differs. Run from the repo root on an Apple M1 Max: the same three grids as before, "the rule
  holds", status 0; with the rule replaced by "every cell splits along 00–11" it marks the
  cells that differ and exits with status 1. No number in the plan changed.
- **2026-12-13** — Plan created from research section 1.2.9 and the source at commit 1822aef.
  Every number in this plan was produced by a scratch script outside the repo; "Verification
  commands" lists the scripts and their inputs. Four things were run. (1) An off-screen Metal
  render on an Apple M1 Max that shows which diagonal the tessellator splits each cell along.
  (2) Statistics of the real `ProceduralTerrain.swift` bake: the cost of a wrong diagonal, slopes,
  crease angles, the error of the probe approximation, and query timings. (3) A prototype of
  Milestones 1, 2 and 4 compiled together with copies of the real files under
  `ToyFlightSimulator Shared/Physics/`, which produced every expected value in the tests below.
  The same build reproduces the existing plane test first (ride height 1.9287 m, strut
  compressions 0.1649, 0.1137 and 0.1137 m, pitch −0.481°). (4) An independent Python
  calculation of the worked example. Not run: the three app-hosted tests of Milestone 3 and
  every in-app check, because nothing in the repo was built, run or changed.

## Goal and what you will learn

When this plan is finished, a physics body in the `FlightboxWithTerrain` scene collides with the
procedural terrain that is drawn. Spheres dropped above a hillside land on it and slide downhill.
The F-22 stands on its wheels on the ground at the start, can take off, can land on a slope, and
comes to rest on its belly with the gear up. A body that arrives too fast to be stopped in one
step is pushed back out of the ground; nothing stays below the surface.

Learning objectives:
- How a height field (a grid of height samples) becomes a collision surface: find the cell under
  a point, pick the triangle, and use that triangle's plane.
- Why the CPU must interpolate between samples the same way the GPU does, and how to measure
  what the GPU does when it is not documented.
- How one small test, a sphere against the plane of the triangle below it, serves spheres,
  capsules and boxes, and what it gets wrong.
- How a static body with no collider shapes fits into the broad phase and the narrow phase (the
  pattern `PlaneRigidBody` already uses).
- How collision data stays in step with a terrain that recentres and with the floating origin.

Not in scope:
- Collision outside the baked window. The terrain is a 12.8 km square that follows the jet. A
  body outside it has no ground, as nothing is drawn there either. The level-of-detail plan
  (research 2.3, milestones 4 to 7) owns tiles that stay resident around more than one body.
- Exact tests near the edge between two triangles, a capsule's middle crossing a ridge, and
  friction for spheres and airframe contacts. "Simple version, then optimized version" lists
  each with its measured size.
- Long rays (weapons, a radar altimeter). The ray in this plan is for struts and is valid over a
  few meters only.
- Collision with the image terrain (`mountain.png`). Its heights are not meters on the CPU and
  the scene tilts and scales it. That source keeps its kinematic jet and flat floor.
- The mismatch when the tessellation factor rises above 4 (see Design decisions). It needs a
  change to how the terrain is drawn.
- Aircraft swapping, the HUD and the collider overlay in `FlightboxWithTerrain` (one optional
  step in Milestone 5).

## Terms

- **Height field** — terrain stored as a square grid of height samples, one per grid point.
  Here: `TerrainObject.heightSamples`, 129 × 129 Floats in meters.
- **Sample** — one stored height. **Sample spacing** — the distance between neighbouring
  samples, 100 m in the scene.
- **Cell** — the square between four neighbouring samples. 128 × 128 cells in the scene.
- **Patch** — the unit the GPU tessellates. `TerrainObject` draws 32 × 32 patches, and at the
  lowest tessellation factor a patch is 4 × 4 cells.
- **Split** — the GPU draws every cell as two flat triangles. The split is the diagonal they
  share. Corner names: `00` is the cell's low-x, low-z corner, `10` its high-x, low-z corner,
  `01` its low-x, high-z corner and `11` its high-x, high-z corner. A cell is split along either
  the 00–11 diagonal or the 10–01 diagonal.
- **Window** — the part of the endless terrain that is baked right now: the 129 × 129 samples
  around the jet. `TerrainObject.follow` moves it.
- **Terrain-local coordinates** — a position measured from the terrain node's stored position
  (the middle of the window). The terrain node is never rotated or scaled, so this is one
  subtraction.
- **World** — in the physics code, the frame that stored node positions are in: the current
  floating-origin frame. It is not the scene's original frame.
- **Broad phase** — the cheap first pass that lists pairs of bodies whose boxes overlap.
  **AABB** — axis-aligned bounding box, the box it compares.
- **Narrow phase** — the exact test for one pair. It produces contacts.
- **Contact** — one touching point between two bodies: a unit **normal** (from body B toward
  body A), a **depth** (how far the bodies overlap along the normal, in meters) and a **point**.
- **Probe** — this plan's name for one sphere tested against the plane of the triangle directly
  below its centre.
- **Crease** — the edge where two triangles with different slopes meet. A valley crease bends
  upward on both sides; a ridge crease bends downward.
- **Strut ray** — the ray a landing-gear leg casts down its own axis to find the ground
  (`LandingGearSuspension`).
- **Substep** — one fixed physics step of 1/120 s (`PhysicsWorld.fixedDelta`).

## The idea in plain words

**The problem.** The terrain's shape exists in two places. The GPU displaces vertices by a height
texture. The CPU has the same numbers in `TerrainObject.heightSamples`, but nothing reads them:
`FlightboxWithTerrain` has no physics world, and the jet is stopped only by a flat floor 600 m
below the base of the terrain. Physics needs the height of the ground under any point, and that
height must be the one that is drawn. Between samples, the drawn height depends on how the GPU
turns each cell into two triangles. Guessing the split wrong is not a small error: on this
terrain the two possible splits differ by up to 12.7 m at a cell's centre (2.3 m
root-mean-square), and the strut travel is 0.4 m.

**The idea.** Read the same samples the GPU reads, and reproduce its triangles. The samples are
already shared (research 1.2.9, rule 1). The triangles were measured for this plan: at
tessellation factor 4 the diagonal of every cell runs toward the centre of its patch. With that
rule the CPU can name the triangle under any point and compute its height and slope from three
samples. A flat triangle is a piece of a plane, and the engine already collides spheres,
capsules, boxes and strut rays with a plane. So the terrain becomes "the plane under you": for
each point of a body that can touch the ground, find the triangle below it and run the plane
test against that triangle's plane. The idea of matching the drawn triangles is from research
1.2.9 rule 2; treating a height field as a local plane per probe is this plan's design.

**The steps.**
1. Convert a world position to the terrain's sample grid: subtract the terrain node's position,
   shift by half the side, divide by the spacing. This is the vertex shader's own arithmetic.
2. The whole part of the result names the cell, and the fraction says where the point is inside
   it.
3. The cell's position inside its patch gives the split. The split and the fraction give the
   triangle.
4. The triangle's three samples give the height under the point and the slope, and the slope
   gives the normal.
5. A sphere touches the ground when its centre is closer to that plane than its radius. A
   capsule is tested at its two end spheres and a box at its eight corners.
6. A strut ray is intersected with the same plane.
7. A new static body, `TerrainRigidBody`, carries the samples. It is attached to the terrain
   node, so recentres and floating-origin shifts reach it through the node's position.
   `TerrainObject.follow` hands it the new samples in the same call that swaps the texture.

## Worked example

One patch: 5 × 5 samples, 100 m apart, so the terrain is 400 m on a side. The terrain node is
stored at (1000, −30, 2000) m. Every sample is 100 m except the four around the cell in column 1,
row 0: `height00` = 100, `height10` = 104, `height01` = 103, `height11` = 101 (the corner heights
of research worked example 7). In the array, where a sample is element row × 5 + column, these
are elements 1, 2, 6 and 7: element 2 (row 0, column 2) is 104 and element 6 (row 1, column 1)
is 103. A sphere of radius 2 m has its centre at (970, 73.9, 1820) m.

Step 1, terrain-local position: (970 − 1000, 1820 − 2000) = (−30, −180) m.
Step 2, sample coordinates: half the side is 200 m, so x gives (−30 + 200) / 100 = 1.7 and z
gives (−180 + 200) / 100 = 0.2. The cell is column 1, row 0, with u = 0.7 and v = 0.2.
Step 3, the split: column 1 and row 0 are both in the low half of the patch (0 or 1), so the
cell is split along 00–11. u ≥ v, so the point is in triangle 00, 10, 11.
Step 4, height: 100 + (104 − 100) × 0.7 + (101 − 104) × 0.2 = 102.2 m above the node, which is
−30 + 102.2 = 72.2 m in the world.
Step 5, slope: +0.04 along x and −0.03 along z. Normal = normalize(−0.04, 1, 0.03) =
(−0.03995, 0.99875, 0.02996).
Step 6, distance from the centre to the plane: (73.9 − 72.2) × 0.99875 = 1.69788 m.
Step 7, depth: 2 − 1.69788 = 0.30212 m. The sphere is in contact.
Step 8, contact point: centre − normal × 1.69788 = (970.0678, 72.2042, 1819.9491) m.

Result: one contact with normal (−0.03995, 0.99875, 0.02996), depth 0.30212 m and point
(970.0678, 72.2042, 1819.9491).

For comparison, at the same point the other split gives 103.4 m (1.2 m higher) and the bilinear
blend of the four corners gives 102.56 m. At the cell's centre the three values are 100.5, 103.5
and 102.0 m.

A strut ray from the sphere's centre straight down hits at distance 1.7 m. Tilted 10° toward +x
(direction (0.17365, −0.98481, 0)) it hits at 1.71414 m. Both hits carry the normal above.

## Data, units, and conventions

| Quantity | Symbol | Name in pseudocode and code | Unit | Frame | Sign or convention |
|---|---|---|---|---|---|
| Height samples | — | `heightSamples` | m | above the terrain node's height | Row by row: element `row * samplesPerSide + column`. Columns run along +X, rows along +Z |
| Samples per side | N | `samplesPerSide` | — | — | 129 in the scene. For a terrain that is drawn, N − 1 is a multiple of 4, so the grid's corner starts a patch. The code does not require it; tests use 3 × 3, 5 × 5 and 9 × 9 grids |
| Sample spacing | s | `sampleSpacing_m` | m | — | 100 in the scene |
| Position on the grid | — | `sampleCoordinateX`, `sampleCoordinateZ` | samples | terrain-local | 0 at the low-x, low-z edge, N − 1 at the far edge |
| Cell | — | `column`, `row` | — | — | 0 … N − 2, counted from the low-x, low-z corner |
| Position in the cell | u, v | `u`, `v` | — | — | 0 … 1; u along +X, v along +Z |
| Corner heights | h00, h10, h01, h11 | `height00_m` … `height11_m` | m | above the node | first digit is the x side, second the z side |
| Slope | — | `slopeAlongX`, `slopeAlongZ` | m per m | world | positive when the ground rises toward + |
| Surface normal | n | `normal` | — | world | unit length, y > 0 |
| Probe distance | — | `distanceToPlane_m` | m | world | along the normal; negative when the centre is below the surface |
| Contact depth | — | `depth_m` | m | world | radius − distance; contact when ≥ 0 (inclusive, like every gate in `NarrowPhase`) |
| Ray distance | t | `distance_m` | m | world | along the unit ray direction, ≥ 0 |

Update order, inside `FlightboxWithTerrain.doUpdate` on the UpdateThread: (1) `super.doUpdate()`;
(2) `ground.follow(...)`, which may replace the samples and move the terrain node together;
(3) `physicsWorld.update(...)`, which reads both. After the scene's `update()` returns,
`SceneManager.updateFloatingOrigin` may shift every direct child of the scene, the terrain node
and every body's node included, by the same offset. The order matters in one place: the samples
and the node position must change together and before the physics step, or the bodies collide
with the new heights at the old place for one tick.

Engine conventions that apply: left-handed, +Y up, +Z forward, meters. The UpdateThread owns the
scene graph and physics. Stored positions are relative to the current floating origin, so the
query never compares a stored coordinate with a literal: it always subtracts the terrain node's
stored position first. `Contact.normal` points from B toward A; the ground is always presented
as B. No allocation on the per-substep path.

## Engine integration points

- `ToyFlightSimulator Shared/Physics/Collision/TerrainHeightField.swift` — new file. The pure
  height query (Milestone 1). No engine state, no Metal.
- `ToyFlightSimulator Shared/Physics/World/BasicRigidBodies.swift` — new class
  `TerrainRigidBody`, below `PlaneRigidBody` (Milestone 2).
- `ToyFlightSimulator Shared/Physics/Collision/NarrowPhase.swift` — `generateContacts` gains a
  terrain branch; new `probeVsTerrain`, `shapeVsTerrain` (Milestone 2) and `rayVsTerrain`
  (Milestone 4).
- `ToyFlightSimulator Shared/Physics/World/PhysicsWorld.swift` — new `raycastStaticGround`
  (Milestone 4). `raycastStaticPlanes` stays and is called by it.
- `ToyFlightSimulator Shared/Physics/Vehicle/LandingGearSuspension.swift` — one call changes
  (Milestone 4).
- `ToyFlightSimulator Shared/GameObjects/Tesselation/TerrainObject.swift` —
  `makeProceduralTerrain` creates the body; `follow` hands it each new bake (Milestone 3).
- `ToyFlightSimulator Shared/Scenes/FlightboxWithTerrain.swift` — a physics world, test spheres
  (Milestone 3), then the jet as a physics aircraft (Milestone 5).
- Tests: new `ToyFlightSimulatorTests/Physics/TerrainHeightFieldTests.swift` and
  `TerrainCollisionTests.swift`; additions to `LandingGearSuspensionTests.swift`,
  `GearSuspensionWorldTests.swift` and `GameObjects/TerrainHeightTextureTests.swift`; new
  `Scenes/FlightboxWithTerrainTests.swift` (Milestone 5).
- Thread: everything here runs on the UpdateThread. The render thread reads none of it.
- Not touched: the shaders, the pipelines, `DrawManager`, `SceneManager`, `FloatingOrigin`, the
  solvers, `HeckerCollisionResponse`, the broad phase, and every other scene.

## Design decisions and where they came from

**Which surface**

- [source: research 1.2.9 rule 2; measured for this plan] **Physics collides with the two flat
  triangles the GPU draws per cell, not with the bilinear blend and not with the height
  function.** Rejected: (a) the blend, which is what `readHeightBetweenSamples` computes but is
  drawn only when the tessellation factor is above 4; (b) `ProceduralTerrain.heightInMeters` at
  the point itself. Why: on the scene's bake the blend is up to 6.3 m (1.2 m root-mean-square)
  from the triangles at a cell's centre, and the terrain plan measured the height function about
  9 m from two triangles per cell (9.1 and 8.7 m, with one diagonal for every cell).
- [design: measured on an Apple M1 Max, macOS 27.2, 2026-12-13] **The split of a cell is decided
  by its place in its patch: the diagonal runs toward the patch's centre.** In the two quadrants
  of a patch where column and row are both in the low half or both in the high half, the split
  is 00–11. In the other two it is 10–01. How it was measured: a 2 × 2 grid of patches with
  `TerrainObject.createControlPoints`' point order and `tessellation_vertex`'s u/v mix, factor 4
  on every edge and inside, was drawn top-down into an `r32Float` target with a vertex "height"
  of column × row. That height is exact at samples and differs by 0.5 at a cell's centre between
  the two splits. Every one of the pixels tested (those more than 6 % of a cell away from the
  cell's edges and diagonals) matched exactly one split with an error of 0, with the same result
  for the `pow2` and `integer` partition modes and for a single patch. Rejected: one diagonal
  for every cell, as research 1.2.9's `triangleSurfaceHeight` assumes. That formula is for an
  index buffer the engine authors; here the fixed-function tessellator chooses, and it does not
  choose one diagonal. Limits: this is a measurement, not a documented guarantee. Apple's
  documentation was not searched exhaustively for a statement of the triangulation, and the
  Direct3D 11 reference tessellator, which Metal's is commonly said to follow, could not be
  fetched (see References). The pattern is symmetric under every flip and rotation of a patch,
  so it does not depend on the control-point order. Re-run the measurement
  (`debugging/claude/terrain_tessellator_split_2026-12-13.swift`) after a major OS update or on
  a new GPU family before trusting wheel contact there; it exits with status 1 when a cell is
  drawn with another split.
- [codebase: `TerrainObject.follow` snaps the centre to 4 samples] **The split of a cell never
  changes when the terrain recentres.** The window always starts on a patch boundary, because
  the centre is a multiple of 4 samples and 64 samples lie on each side of it. A cell's column
  and row counted from the window's corner therefore give its place in its patch directly.
- [design] **Known mismatch: a tessellation factor above 4.** `compute_tessellation` raises a
  patch edge's factor when the camera is within 16 m of that edge's midpoint on the terrain's
  base plane (64 / distance > 4). The patch is then drawn with extra vertices at blended
  heights, up to 6.3 m from the triangles physics uses. It needs ground within about 16 m of
  height 0 in the scene's original frame and a camera next to one of those midpoints, which are
  400 m apart; the start point in Milestone 5 is at −172 m and never meets it. Left as it is.
  The fix is one argument, `maxTessellation: 4` in `makeProceduralTerrain`, but it changes
  drawing, so it is listed under owner decisions.

**Where the heights come from**

- [source: research 1.2.9 rule 1] **The body reads the baked sample array, the same bits the
  height texture holds.** Rejected: evaluating `ProceduralTerrain.heightInMeters` at the cell's
  corners on every query. It returns the same bits and works outside the window, but it is 21
  times slower in an optimized build and 10 times slower in an unoptimized one (242 against
  11.5 ns, 4,127 against 416 ns per query), it needs `floatingOriginOffset` passed into Physics
  in Double, and it ties collision to procedural noise. An array of samples is also what a
  later real-elevation tile would be.
- [design] **The query works in terrain-local Float with the shader's arithmetic.** The terrain
  node's stored position already contains the recentre and the floating-origin shift, so the
  Physics folder never reads `SceneManager.floatingOriginOffset`. Measured: the height under one
  world point changes by at most 0.0004 m across a recentre and 0.00003 m across a
  floating-origin shift (1,000,000 points), which is float rounding of the local position.
- [codebase: `StaticStructure` creates its own static body] **`TerrainObject.makeProceduralTerrain`
  creates the `TerrainRigidBody`, and `follow` replaces its samples next to the line that
  replaces the texture.** One bake then feeds three consumers in one place: the texture, the
  node position and the collision body. The scene only adds the body to its world.
- [source: research 1.2.9 rule 4; Godot Terrain3D generates collision "only around the camera"]
  **No collision outside the window.** A query outside the grid returns nothing: no contact and
  no ray hit. A body left more than 6 km from the jet falls. Rejected: clamping to the edge
  sample as the shader does, which would give a resting body a ground height that jumps when
  the window moves.

**How shapes are tested**

- [design; the plane tests are the codebase's] **Every shape is reduced to probes: a sphere
  tested against the plane of the triangle directly below its centre.** A sphere is one probe.
  A capsule is two, its end spheres, as `shapeVsPlane` treats it. A box is eight probes of
  radius 0, its corners, and only the deepest becomes a contact, as `shapeVsPlane` reports one
  corner. The F-22 therefore produces at most 4 contacts against the terrain, the same as
  against a plane, inside `HeckerCollisionResponse`'s 16-contact scratch. Rejected for now:
  closest-point tests against every triangle a shape overlaps. Why: cells are 100 m wide and
  bodies are 1 to 19 m, so a probe and its contact point are almost always over one triangle,
  where the plane test is exact. Measured on a 102 km square of the real terrain with 2,000,000
  positions per radius: with a 1.35 m radius (the fuselage) the probe is more than 1 cm wrong in
  0.13 % of positions and at most 0.14 m; with 10 m (the largest debris sphere in
  `FlightboxWithPhysics`) in 3.1 % and at most 0.99 m.
- [design] **Known limit: a capsule's middle is not tested.** A fuselage lying across a ridge
  crease rests on its two end spheres and the ridge enters its middle by about
  8.1 m × tan(crease angle / 2): 0.21 m at the terrain's mean crease angle (3.0°), 0.83 m at the
  99th percentile (11.75°), 1.43 m at the largest in the scene's bake (20.1°). It affects
  gear-up contact only; on its wheels the jet is carried by the struts.
- [codebase: `PlaneRigidBody`] **The terrain is handled at body level in `generateContacts`,
  with no `ColliderShape` case.** A height field is not a convex primitive with a pose, and a
  new `ColliderShape` case would have to be handled in every `switch` over shapes, the overlay
  included.
- [design] **Below the surface is inside.** The terrain's AABB reaches 1e18 m down
  (`PlaneRigidBody.unboundedExtent`; not infinity, which makes `AABB.center` NaN), and a probe
  below the surface reports a large depth. There is no continuous collision detection, so a fast
  body can end a substep under the ground; it must still pair with the terrain and be pushed
  out. Measured: a 1 m sphere arriving at 300 m/s is 1.13 m deep for one substep and is above
  the surface from the next. `PlaneRigidBody`'s box is a 2 m slab, which a body 1 m below the
  plane has already left.
- [codebase: `StaticStructure`] **Restitution 0.3, static, category `CollisionCategory.world`.**
  `min()` with the aircraft's 0.2 keeps 0.2, and debris stops bouncing.

**The strut ray**

- [design] **The ray is intersected with the plane under its start, then once more with the
  plane under that first hit.** The second pass makes the answer exact when the ray crosses one
  crease. Measured on a crease between flat ground and a 26.6° slope: one pass answers
  1.41421 m, two passes 1.17851 m, which is the exact value 5√2 / 6. Rejected: marching the ray
  through the grid cell by cell. A strut ray is under 2 m long and a cell is 100 m.
- [design] **`raycastStaticGround` takes a `maxDistance`.** A plane under a point says nothing
  about the ground 500 m away, so the terrain ray is only valid over a short reach, and the
  signature says so. The suspension passes the strut's reach, which `SuspensionSolver.solve`
  already uses as its own limit, so plane results do not change.
- [project rule: keep superseded code] **`raycastStaticPlanes` stays**, with its test, and the
  new function calls it for the plane part.

**The scene**

- [design] **`FlightboxWithTerrain` gets its own `PhysicsWorld`; `FlightboxWithPhysics` is not
  touched.** Its flat airfield, structures and the parity goldens stay as they are.
- [design; owner decision 1] **The scene's jet becomes an `F22_CGTrader` with
  `F22SimpleFlightModel`.** It is the only aircraft with a collider spec and a gear spec. The
  current `F22()` would get the legacy 2 m sphere and no gear.
- [design; owner decision 2] **The jet starts parked at (30, ground + 2.2, 60) m.** That point
  is inside one triangle with a slope of 0.64°, below the 1.15° that rolling resistance (0.02 of
  the load) holds without brakes. All three wheels are over the same triangle.
- [codebase] **The image source keeps today's kinematic jet and flat floor**, so
  `Aircraft.kinematicFloorHeightInOriginalFrame` stays in use and nothing is deleted.

## Verification commands

```bash
# Build the app and the test bundle (the scheme's Build action builds the app only)
xcodebuild build-for-testing -project ToyFlightSimulator.xcodeproj -scheme "ToyFlightSimulator macOS" \
  -sdk macosx -configuration Debug CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO

# Run one suite, serial per project rule. Suites of this plan: TerrainHeightFieldTests,
# TerrainCollisionTests, LandingGearSuspensionTests, GearSuspensionWorldTests,
# TerrainHeightTextureTests
xcodebuild test-without-building -project ToyFlightSimulator.xcodeproj -scheme "ToyFlightSimulator macOS" \
  -sdk macosx -configuration Debug -parallel-testing-enabled NO \
  -only-testing:"ToyFlightSimulatorTests/TerrainCollisionTests" \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO

# Before each commit: the whole suite (the parity goldens must not move), then the iOS build
xcodebuild test-without-building -project ToyFlightSimulator.xcodeproj -scheme "ToyFlightSimulator macOS" \
  -sdk macosx -configuration Debug -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ToyFlightSimulator.xcodeproj -scheme "ToyFlightSimulator iOS" \
  -sdk iphonesimulator -configuration Debug
```

Scratch script inputs, so the numbers can be regenerated. The split measurement is kept in the
repo. The other scripts are in the session scratchpad, which is not kept; their folders are
named so that they can be found while it lasts.

- **The split** (`debugging/claude/terrain_tessellator_split_2026-12-13.swift`; the build and
  run commands and the expected output are in its header). Inputs: the control points of `TerrainObject.createControlPoints` for 2 × 2 patches and for 1 patch
  with a spacing of 1; the mix of `tessellation_vertex`; six half-float factors of 4.0 per patch;
  `tessellationPartitionMode` `.pow2` and `.integer`, `maxTessellationFactor` 64, per-patch
  factors; an `r32Float` target with 128 pixels per cell; vertex output column × row; per pixel,
  the two candidate triangle heights compared with a tolerance of 0.002.
- **Terrain statistics** (`/private/tmp/claude-501/s/507065294772/scratchpad/terrain_numbers/`):
  the real `ProceduralTerrain.swift` with default parameters; the scene's bake (129 samples per
  side, first index −64) and a survey bake (1,025 per side, first index −512), both 100 m
  spacing; the split rule above. Twist is |h00 + h11 − h10 − h01|; a quarter of it is the blend
  against the triangles at the centre, half of it is one split against the other. Crease angle
  is the angle between the normals of two triangles that share an edge. Probe error: the sphere's
  centre is placed where the plane under it reads exactly one radius, and the exact distance to
  the triangles of the 3 × 3 cells around it is compared (Ericson's closest point on a
  triangle). Timings: best of 5 runs of 1,000,000 queries, `swiftc -O` and `swiftc -Onone`.
- **Collision prototype** (`/private/tmp/claude-501/s/507065294772/scratchpad/physproto/`):
  copies of the 19 files under `Physics/World`, `Collision`, `CollisionResponse`, `Solver`,
  `BroadPhase` and `Vehicle`, and of `AttitudeRateController.swift`, `ControlInput.swift`,
  `Float3+Extensions.swift` and `SeededRandom.swift`, with stubs for `GameObject`, `GameScene`,
  `AircraftType` and `AttitudeDynamics`; the code of Milestones 1, 2 and 4 written from this
  plan's pseudocode; the gear rig of `GearSuspensionWorldTests` (mass 30,000 kg, inertia
  (390,000, 440,000, 80,000) kg·m²). Each test below states its own inputs.
- **Worked example**: an independent Python calculation from the formulas in "The steps".
- **Sign mapping and read order** (2026-12-16,
  `/private/tmp/claude-501/s/184923967221/scratchpad/signbit/`): the repo's
  `TerrainHeightField.swift` as first written (uncommitted) and a copy whose two reads in
  `surface` are the ones in this plan, each compiled with `swiftc -O`; the worked example's grid
  at local (−30, −180); the valley and the box of `boxReportsItsDeepestCorner`, with a point
  probe written from `probeVsTerrain`'s pseudocode, once with each mapping of `signFromBit`.
  A second folder, `…/scratchpad/signbit2/`, adds the real `ProceduralTerrain.swift`: the
  worked example's grid with 104 and 103 in elements 2 and 6 and then in elements 6 and 2, and
  the scene's bake (129 per side, first index −64, default parameters) queried at the local
  position of every sample, for both versions of `surface`.
- **Landing of Milestones 1 and 2** (2026-12-16, `…/scratchpad/physpkg/` and `…/scratchpad/gate/`
  in the same session folder): a SwiftPM package named `ToyFlightSimulator` holding copies of
  the 21 files under `Physics/World`, `Collision`, `CollisionResponse`, `Solver`, `BroadPhase`
  and `Vehicle`, of `AttitudeRateController.swift`, `ControlInput.swift`,
  `Float3+Extensions.swift` and `ProceduralTerrain.swift`, with a stub file, and the two real
  test files with `TestTags.swift`, `ApproxEqual.swift` and `SeededRandom.swift`; `mutate.py`
  there applies 21 one-line changes to the copies and runs `swift test` after each. The gate
  is the three commands above with `-derivedDataPath` set to a private folder.
- **Landing of Milestone 3** (2026-12-22, `/private/tmp/claude-501/s/497543235208/scratchpad/`):
  `replay/` compiles copies of the same physics files and `ProceduralTerrain.swift` with stub
  nodes and runs the scene's five spheres for 15 to 60 s at 60 updates per second, with and
  without a floating-origin shift of (1003, −150, 417) m at 4 s and a recentre on sample
  (12, −4) at 6 s. `clone/` is a copy of the project whose scene starts in
  `FlightboxWithTerrain`; an environment variable selects one of the four changes, the old sun
  direction, a flight at 5 m per tick, a reset or the image source, and the scene prints each
  sphere's depth once every 60 ticks.
- **Landing of Milestone 4** (2026-12-24, `/private/tmp/claude-501/s/344494124300/scratchpad/`):
  `pkg/` is a SwiftPM package like the one of Milestones 1 and 2, with the flight model's files
  and the two gear test files added; `sync.py` copies the repo's files into it and `mutate.py`
  applies the 19 one-line changes. The ray's error is measured against steps of 2 mm along the
  ray with bisection (`probe/`), seed 7, starts 0.05 to 1.5 m above the ground and within 1.06 m of a sample
  on each axis. The plane comparison hashes position, velocity and angular velocity after every
  substep, for five starts at three attitudes. `clone/` is the copy of the project.

- **Landing of Milestone 5** (2026-12-25, `/private/tmp/claude-501/s/173145098158/scratchpad/`):
  `clone/` is a copy of the project that starts in `FlightboxWithTerrain`. `TFS_MODE` selects a
  scripted flight and `TFS_CONTACT` the old or the new handler (`instrument.py` has most of it), and
  the scene prints the jet's height, compressions and speed once every 60 ticks. The hillside flight
  starts 200 m from the steepest ground within 2 km (31.8°) at 100 m/s. `tclone/` with
  `mutate_scene.py` holds the six changes to the wiring: the handler as first written, the origin's
  velocity in place of the contact point's, the body not in the world, no flight model, no gear, a
  start at + 15 m. `final_fixed/` is the tree of the commit, for the suite and the iOS build.

## Milestones

### Milestone 1 — The height of the drawn ground under a point ✅ (landed 2026-12-16, 409bc27)

- **Learning objective:** turn a grid of samples into a surface you can query: cell, split,
  triangle, height, normal. See why the split matters by computing both.
- **Prerequisites:** the Terms above; `ProceduralTerrain.bakeHeightSamples` (how the array is
  laid out); `tessellation_vertex` and `readHeightBetweenSamples` in `Tessellation.metal` (the
  first maps a position to a sample coordinate, the second finds the cell and the fraction;
  this milestone repeats both on the CPU).
- **Engine integration points:** one new file,
  `ToyFlightSimulator Shared/Physics/Collision/TerrainHeightField.swift`, holding
  `enum TerrainHeightField` with one constant and three static functions. It has no import
  line: `simd` reaches every Swift file through the bridging header `TFSCommon.h`, as in
  `BasicRigidBodies.swift`. In the code `triangleSurface` takes its labelled arguments in the
  order `height00`, `height01`, `height10`, `height11`; the labels carry the meaning, not the
  order. Nothing calls it yet. The constant `cellsPerPatchEdge` is 4 and must equal
  `TerrainObject.cellsPerPatchEdgeAtLowestTessellation`; say so in its comment, with the reason
  it is repeated (Physics does not import a `GameObject` type).
- **Algorithm:**

```pseudocode
// Which diagonal the GPU splits a cell along. column and row count cells from the terrain's
// low-x, low-z corner, where a patch starts; both are 0 or more.
// Measured, not derived: see "Design decisions", "The split of a cell".
function cellIsSplitAlongDiagonal00To11(column, row) -> Bool
    cellsPerHalfPatch = cellsPerPatchEdge / 2                      // 2
    columnIsInLowHalfOfPatch = (column mod cellsPerPatchEdge) < cellsPerHalfPatch
    rowIsInLowHalfOfPatch = (row mod cellsPerPatchEdge) < cellsPerHalfPatch
    // Both low or both high: the diagonal toward the patch's centre is 00-11.
    // One low and one high: it is 10-01.
    return columnIsInLowHalfOfPatch == rowIsInLowHalfOfPatch
```

```pseudocode
// Height and slope of the drawn triangle at (u, v) inside one cell.
// u and v are 0 … 1 along +X and +Z. Heights are the cell's four samples, in meters.
function triangleSurface(height00_m, height10_m, height01_m, height11_m,
                         u, v, splitAlong00To11, sampleSpacing_m)
        -> (height_m, slopeAlongX, slopeAlongZ)
    // rise = how much the triangle climbs across the whole cell along one axis, in meters
    if splitAlong00To11
        if u >= v
            // triangle 00, 10, 11: walk along the low-z edge, then up the high-x edge
            riseAlongX_m = height10_m - height00_m
            riseAlongZ_m = height11_m - height10_m
        else
            // triangle 00, 11, 01: walk up the low-x edge, then along the high-z edge
            riseAlongX_m = height11_m - height01_m
            riseAlongZ_m = height01_m - height00_m
        height_m = height00_m + riseAlongX_m * u + riseAlongZ_m * v
    else
        if u + v <= 1
            // triangle 00, 10, 01: the one that holds corner 00
            riseAlongX_m = height10_m - height00_m
            riseAlongZ_m = height01_m - height00_m
            height_m = height00_m + riseAlongX_m * u + riseAlongZ_m * v
        else
            // triangle 10, 11, 01: measured back from corner 11
            riseAlongX_m = height11_m - height01_m
            riseAlongZ_m = height11_m - height10_m
            height_m = height11_m - riseAlongX_m * (1 - u) - riseAlongZ_m * (1 - v)
    return (height_m, riseAlongX_m / sampleSpacing_m, riseAlongZ_m / sampleSpacing_m)
```

```pseudocode
// The drawn surface under a point. localX_m and localZ_m are meters from the terrain's centre.
// Returns the height above the terrain's base and the unit normal, or nothing outside the grid.
function surface(heightSamples, samplesPerSide, sampleSpacing_m, localX_m, localZ_m)
        -> (height_m, normal) or nothing
    // The vertex shader's mapping: local x and z run from -half side to +half side.
    halfSideLength_m = (samplesPerSide - 1) * sampleSpacing_m / 2
    sampleCoordinateX = (localX_m + halfSideLength_m) / sampleSpacing_m
    sampleCoordinateZ = (localZ_m + halfSideLength_m) / sampleSpacing_m
    lastSampleCoordinate = samplesPerSide - 1

    // Outside the grid there is no terrain. Written as "inside, or leave" so that NaN, which
    // compares false with everything, also leaves here. It must come before the conversion
    // to a whole number below, which stops the program for NaN.
    if not (sampleCoordinateX >= 0 and sampleCoordinateX <= lastSampleCoordinate
            and sampleCoordinateZ >= 0 and sampleCoordinateZ <= lastSampleCoordinate)
        return nothing

    // The cell. A point exactly on the far edge belongs to the last cell, with a fraction of 1.
    column = min(wholePart(sampleCoordinateX), samplesPerSide - 2)
    row = min(wholePart(sampleCoordinateZ), samplesPerSide - 2)
    u = sampleCoordinateX - column
    v = sampleCoordinateZ - row

    // The cell's four samples. One row is samplesPerSide elements long, so index + 1 is the
    // next column (one step along +X) and index + samplesPerSide is the next row (one step
    // along +Z). The two digits of a corner name are (step along X, step along Z), as in Terms.
    // They are not (row, column): height10_m is the next column and height01_m the next row.
    indexOfHeight00 = row * samplesPerSide + column
    height00_m = heightSamples[indexOfHeight00]
    height10_m = heightSamples[indexOfHeight00 + 1]                     // next column: high x, low z
    height01_m = heightSamples[indexOfHeight00 + samplesPerSide]        // next row: low x, high z
    height11_m = heightSamples[indexOfHeight00 + samplesPerSide + 1]    // next column and next row

    (height_m, slopeAlongX, slopeAlongZ) = triangleSurface(height00_m, height10_m, height01_m, height11_m,
                                                           u, v,
                                                           cellIsSplitAlongDiagonal00To11(column, row),
                                                           sampleSpacing_m)
    // A surface y = h(x, z) has the normal (-dh/dx, 1, -dh/dz), made unit length.
    normal = normalize((-slopeAlongX, 1, -slopeAlongZ))
    return (height_m, normal)
```

- **Tests** (Metal-free; new file `ToyFlightSimulatorTests/Physics/TerrainHeightFieldTests.swift`,
  suite `TerrainHeightFieldTests`, tag `.physics`):
  - [x] `splitFollowsThePatchQuadrant` — for rows 0 and 1 the four columns give true, true,
    false, false; for rows 2 and 3 they give false, false, true, true. Column 4 equals column 0
    and row 6 equals row 2.
  - [x] `patchSizeMatchesTheTerrainObject` — `TerrainHeightField.cellsPerPatchEdge ==
    TerrainObject.cellsPerPatchEdgeAtLowestTessellation`.
  - [x] `workedExampleCell` — `height00` 100, `height10` 104, `height01` 103, `height11` 101,
    spacing 100. Split 00–11: 100.5 at
    (0.5, 0.5); 102.2 at (0.7, 0.2) with slopes (0.04, −0.03); 101.7 at (0.2, 0.7) with slopes
    (−0.02, 0.03). Split 10–01: 103.5 at (0.5, 0.5), 103.4 at (0.7, 0.2) and 102.9 at
    (0.2, 0.7), all three in triangle 00, 10, 01 with slopes (0.04, 0.03); 102.8 at (0.7, 0.6),
    in triangle 10, 11, 01, with slopes (−0.02, −0.03). Tolerance 1e-4.
  - [x] `cornersReturnTheSamples` — both splits return h00, h10, h01, h11 at (0, 0), (1, 0),
    (0, 1), (1, 1).
  - [x] `continuousAcrossTheDiagonal` — on u = v for the 00–11 split and on u + v = 1 for the
    other, the two triangles give the same height (compare at u = 0.5 − 1e-4 and 0.5 + 1e-4,
    tolerance 1e-3).
  - [x] `workedExampleSurface` — the 5 × 5 grid of the worked example, local (−30, −180):
    height 102.2, normal (−0.03995, 0.99875, 0.02996), tolerance 1e-4. Build the grid by array
    element, as the worked example gives it: 104 in element 2 and 103 in element 6. The test
    then fails when `surface` reads `height10_m` and `height01_m` from each other's index: the
    result is 101.7 and (−0.02998, 0.99935, 0.01999). A grid with those two elements exchanged
    as well hides the mistake: the two exchanges cancel and the result is 102.2 again.
    `workedExampleCell` passes in either case, because it calls `triangleSurface` and never
    `surface`.
  - [x] `surfaceEqualsTheBakeAtEverySample` — the scene's bake
    (`ProceduralTerrain.bakeHeightSamples`, first index −64, 129 per side, spacing 100): at the
    local position of every sample, `surface` returns that sample within 1e-3 m. The middle
    sample, local (0, 0), is −172.99075. No grid is written by hand here, so this test catches
    exchanged reads of `height10_m` and `height01_m` however the corners are named: 256 of the
    16,641 samples then differ, all of them in the last column or the last row (where the
    fraction is 1 and the answer comes from a neighbour sample), by up to 59.46 m.
  - [x] `outsideTheGridIsNothing` — on the same bake: local x of 6400 gives a value and
    6400.001 gives nothing; −6400 gives a value and −6400.001 nothing; NaN gives nothing. The
    code's test checks the same four values along z, and that infinity gives nothing.
- **Observable completion criteria:** the eight tests pass. No change in the app.
- **Edge cases and expected results:**
  - A point exactly on a sample → that sample's height. The normal is the one of the cell with
    that sample as corner 00, which is as good as any of the triangles that meet there.
  - A point exactly on a cell edge → the height is the same from both sides (the surface is
    continuous); the normal is the higher-index cell's.
  - A point on the far edge (sample coordinate 128) → cell 127 with a fraction of 1.
  - NaN or infinity → nothing, with no trap.
  - A grid with fewer than 2 samples per side → not handled; the body in Milestone 2 checks it.

### Milestone 2 — A terrain body, and contacts against it ✅ (landed 2026-12-16, 409bc27)

- **Learning objective:** how a static body without collider shapes enters the broad phase and
  the narrow phase, and how one probe test covers three shapes.
- **Prerequisites:** Milestone 1. `PlaneRigidBody` and the two plane blocks of
  `NarrowPhase.generateContacts` (lines 24 to 52), which this milestone copies in structure.
- **Engine integration points:**
  - `Physics/World/BasicRigidBodies.swift`: add `final class TerrainRigidBody: RigidBody` at the
    end of the file, below `PlaneRigidBody`.
    Stored properties: `private(set) var heightSamples: [Float]`, `let samplesPerSide: Int`,
    `let sampleSpacing: Float`, `private(set) var maxSampleHeight: Float`.
    Two initializers, mirroring `PlaneRigidBody`'s: `init(gameObject:heightSamples:samplesPerSide:sampleSpacing:)`
    and `init(detachedAt:heightSamples:samplesPerSide:sampleSpacing:)`. In the code both are
    convenience initializers that call one private initializer, so the checks are written
    once: it checks `samplesPerSide >= 2` and
    `heightSamples.count == samplesPerSide * samplesPerSide` with `precondition` (the check
    `makeHeightTexture` makes), then sets `isStatic = true`, `shouldApplyGravity = false`,
    `restitution = 0.3` and `categoryMask = CollisionCategory.world`. `colliders` stays empty.
  - `Physics/Collision/NarrowPhase.swift`: add `probeVsTerrain` and `shapeVsTerrain` under a new
    `// MARK: - Shape vs terrain`, after `shapeVsPlane` (which ends at line 154). Edit
    `generateContacts` in two places, described after the pseudocode.
- **Algorithm:**

```pseudocode
// TerrainRigidBody

// Called by TerrainObject.follow at every recentre (Milestone 3). Same size as before.
function replaceHeightSamples(newHeightSamples)
    require newHeightSamples.count == samplesPerSide * samplesPerSide
    heightSamples = newHeightSamples
    // One pass over 16,641 Floats: 0.02 ms optimized, 0.8 ms unoptimized, once per recentre.
    maxSampleHeight = largest value in newHeightSamples

halfSideLength_m = (samplesPerSide - 1) * sampleSpacing / 2          // computed property
// World height of the highest sample. Nothing wholly above it can touch the terrain.
highestSurfaceHeight_m = getPosition().y + maxSampleHeight           // computed property

// Broad-phase box: the window's square, from far below up to the highest sample.
function getAABB() -> AABB
    center = getPosition()                                           // the terrain node's stored position
    return AABB(min: (center.x - halfSideLength_m, -PlaneRigidBody.unboundedExtent, center.z - halfSideLength_m),
                max: (center.x + halfSideLength_m, highestSurfaceHeight_m,          center.z + halfSideLength_m))

// The drawn triangle under a world point: its height there as a world y, and its unit normal.
function surfaceUnder(worldX worldX_m, worldZ worldZ_m) -> (height_m, normal) or nothing
    center = getPosition()
    local = TerrainHeightField.surface(heightSamples, samplesPerSide, sampleSpacing,
                                       localX_m: worldX_m - center.x, localZ_m: worldZ_m - center.z)
    if local is nothing return nothing
    return (center.y + local.height_m, local.normal)
```

```pseudocode
// NarrowPhase

// One sphere against the plane of the triangle directly below its centre.
// radius_m may be 0: a point. The Contact has the probing body as A and the terrain as B.
function probeVsTerrain(center, radius_m, terrain, collider) -> Contact or nothing
    // Cheap reject before any sample is read: wholly above the highest ground.
    if center.y - radius_m > terrain.highestSurfaceHeight_m return nothing
    ground = terrain.surfaceUnder(worldX: center.x, worldZ: center.z)
    if ground is nothing return nothing                              // outside the window
    // The vertical gap times normal.y is the distance to the plane along its normal.
    // Negative when the centre is below the surface.
    distanceToPlane_m = (center.y - ground.height_m) * ground.normal.y
    depth_m = radius_m - distanceToPlane_m
    if depth_m < 0 return nothing                                    // inclusive gate, like shapeVsPlane
    // The foot of the perpendicular from the centre to the plane, as shapeVsPlane's sphere case.
    return Contact(normal: ground.normal, depth: depth_m,
                   point: center - ground.normal * distanceToPlane_m, collider: collider)

// Which side of a box a corner is on along one axis: -1 is the low side, +1 the high side.
// cornerIndex numbers the eight corners 0 … 7. Written in binary it has three digits (bits),
// one per axis: bit 0, the lowest digit, is for x, bit 1 for y and bit 2 for z.
// A bit of 0 means the - side and a bit of 1 the + side. Corner 5 is binary 101: +x, -y, +z.
function signFromBit(cornerIndex, bitIndex) -> -1 or +1
    // Moving the digits bitIndex places to the right puts the wanted bit in the lowest place.
    // It is the same as wholePart(cornerIndex / 2^bitIndex).
    shiftedCornerIndex = cornerIndex shifted right by bitIndex places
    // A whole number is even exactly when its lowest bit is 0.
    if shiftedCornerIndex is even
        return -1
    return +1

// Appends the contacts of one collider against the terrain: none, one, or two.
function shapeVsTerrain(collider, terrain, into contacts)
    switch collider.shape
        case sphere(radius):
            append probeVsTerrain(collider.position, radius, terrain, collider) if it exists
        case capsule(radius, halfHeight):
            // Its two end spheres, each over its own triangle. columns.1 is the capsule's axis.
            axis = collider.rotation.columns.1
            append probeVsTerrain(collider.position - axis * halfHeight, radius, terrain, collider) if it exists
            append probeVsTerrain(collider.position + axis * halfHeight, radius, terrain, collider) if it exists
        case box(halfExtents):
            // Its eight corners as points; only the deepest becomes a contact.
            deepestContact = nothing
            for cornerIndex in 0 ..< 8
                // bits 0, 1 and 2 of cornerIndex choose the - or + side on the box's x, y and z axes
                corner = collider.position
                       + collider.rotation.columns.0 * (halfExtents.x * signFromBit(cornerIndex, 0))
                       + collider.rotation.columns.1 * (halfExtents.y * signFromBit(cornerIndex, 1))
                       + collider.rotation.columns.2 * (halfExtents.z * signFromBit(cornerIndex, 2))
                cornerContact = probeVsTerrain(corner, 0, terrain, collider)
                if cornerContact exists and (deepestContact is nothing or cornerContact.depth > deepestContact.depth)
                    deepestContact = cornerContact                   // a tie keeps the earlier corner
            append deepestContact if it exists
```

  Write the capsule's two probes as two calls. A loop over an array literal of the two centres
  allocates on every substep.

  `signFromBit` is not a library function; write it. Make it a function nested in the `box`
  case, above the loop, as `axisSign` is nested in the `box` case of `shapeVsPlane` (the helper
  is this plan's design; the nesting follows the codebase). It returns a Float. In Swift the
  shift is the `>>` operator, and "is even" is `& 1` (keep only the lowest bit) compared with 0.
  The mapping must be 0 → −1 and 1 → +1, because `boxReportsItsDeepestCorner` depends on it.

  The two edits to `generateContacts`:

```pseudocode
// Edit 1: replace the head of the first block (lines 24-25).
// A "ground" body has no collider shapes and is tested at body level: a plane or a terrain.
aIsGround = a is PlaneRigidBody or a is TerrainRigidBody
bIsGround = b is PlaneRigidBody or b is TerrainRigidBody
if aIsGround
    if bIsGround return nothing        // two grounds: nothing to do. Without this, a plane and a
                                       // terrain would swap places forever in the call below.
    … the existing body of the block, unchanged: call generateContacts(b, a), flip the new contacts …

// Edit 2: add after the "if let plane = b as? PlaneRigidBody { … }" block (it ends at line 52),
// before the "Volume vs volume" comment. It is the plane block with one call changed.
if b is a TerrainRigidBody, call it terrain
    deepest = nothing
    for each collider in a.worldColliders()
        countBefore = contacts.count
        shapeVsTerrain(collider, terrain, into: contacts)
        for each index from countBefore to contacts.count - 1
            noteDeepest(index, in: contacts, deepest: deepest)
    return deepest
```

- **Tests** (Metal-free; new file `ToyFlightSimulatorTests/Physics/TerrainCollisionTests.swift`,
  suite `TerrainCollisionTests`, tag `.physics`; every body is built with `detachedAt:`). The
  tests that step a world build it with `updateType: .HeckerVerlet`, the solver the scenes
  use. The measured values below are for that solver. With `.NaiveEuler`,
  `flatTerrainBehavesLikeAPlane` ends at 0.9991 m and `entityOrderDoesNotMatter` at 0.9968 m,
  not 0.9933 m, and the deepest sphere on the real terrain reaches 0.194 m:
  - [x] `workedExampleContact` — the worked example's grid in a `TerrainRigidBody` at
    (1000, −30, 2000) and a `SphereRigidBody` of radius 2 at (970, 73.9, 1820):
    `generateContacts(sphere, terrain)` appends one contact with depth 0.30212, normal
    (−0.03995, 0.99875, 0.02996), point (970.0678, 72.2042, 1819.9491). Tolerance 1e-3.
  - [x] `boxOfTheWindow` — the same body: `getAABB()` is min (800, −1e18, 1800), max
    (1200, 74, 2200). 74 is −30 + 104.
  - [x] `aSphereAboveTheGroundMakesNoContact` — the same sphere 0.4 m higher (74.3) → nothing.
  - [x] `terrainAsFirstBodyFlipsTheNormal` — `generateContacts(terrain, sphere)` → the same
    depth and point, normal negated.
  - [x] `aPlaneAndATerrainMakeNoContactAndReturn` — `generateContacts(plane, terrain)` and
    `(terrain, plane)` return nothing (and return at all). The code's test also checks two
    terrains.
  - [x] `capsuleAcrossAValleyRestsOnBothSides` — 3 × 3 samples, spacing 100, heights 20, 0, 20
    by column, body at (100, 0, 100): a valley along x = 100 with sides of slope 0.2. A plain
    `RigidBody` at (100, 2, 50) with one capsule collider of radius 1 and half height 8, turned
    so its axis is along world X (`simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])`). Two contacts,
    both of depth 0.60777, normals (0.19612, 0.98058, 0) and (−0.19612, 0.98058, 0), points
    (91.9231, 1.6154, 50) and (108.0769, 1.6154, 50).
  - [x] `boxReportsItsDeepestCorner` — the same valley; a `RigidBody` at (130, 5.5, 50) with one
    box collider of half extents (2, 1, 3): one contact, depth 1.86310, normal
    (−0.19612, 0.98058, 0), point (131.6346, 6.3269, 47). The corners at z = 47 and z = 53 are
    equally deep, because the valley does not change along z, and the tie keeps the earlier
    one: corner 1, binary 001, which is +x, −y, −z. So the point's z also checks `signFromBit`:
    with −1 and +1 exchanged it is 53.
  - [x] `flatTerrainBehavesLikeAPlane` — a sphere of radius 1, mass 100, restitution 1, dropped
    from (10, 5, −20). World A: a static `PlaneRigidBody` at the origin with restitution 0.3
    (a plane's default is 1, and the sphere would then bounce for ever). World B: a 9 × 9
    terrain of samples all 50, spacing 100, body at (0, −50, 0), so its surface is at y = 0.
    After 1,200 updates of 1/60 s the two spheres' heights agree within 1e-3 (both 0.9933).
  - [x] `sphereSlidesDownASlopeAtGravityTimesSine` — 17 × 17 samples, height
    (column − 8) × 100 × 0.2, body at the origin: a plane rising 0.2 per meter along +x (11.31°).
    A sphere of radius 1, mass 100, restitution 1, starts at x 300, z 30, 0.5 m above where it
    would touch. 720 updates of 1/120 s. Speed at 2 s is 3.849 and at 6 s is 11.544 m/s, so
    (speed at 6 s − speed at 2 s) / 4 is 1.9238; expect within 1 % of g × 0.2 / √1.04 =
    1.9239 m/s². The depth below the plane never exceeds 0.05 m (measured 0.0177).
  - [x] `nothingEndsBelowTheRealTerrain` — the scene's bake in a body at the origin. With
    `SplitMix64(seed: 2026)`, twenty times in this order: x = `float(in: -3000...3000)`,
    z = the same, radius = `float(in: 0.5...5)`. Each sphere (mass 100, restitution 0.3) starts
    at the surface height under it + radius + 30. 2,400 updates of 1/120 s. After every update
    every sphere's depth (radius − probe distance) is below 0.5 m and below its own radius, so
    no centre is under the surface (measured: at most 0.170 m, and at most 12.4 % of a radius;
    top speed 56 m/s). About 0.3 s in an unoptimized build.
  - [x] `aFastBodyIsPushedBackOut` — the same terrain; a sphere of radius 1, mass 100,
    restitution 0.3, at (500, surface + 50, 500) with velocity (0, −300, 0); 240 updates of
    1/120 s. Its centre is below the surface after no more than 2 of the updates (measured: 1,
    at a depth of 1.13 m), and after the last update the sphere is clear of the surface: its
    depth is negative (measured −134.6 m; it has bounced away at 105 m/s).
  - [x] `touchingIsAContact` (added at landing) — a flat 3 × 3 terrain at y = 0 and a sphere of
    radius 1 centred at (10, 1, 10): one contact with depth exactly 0, normal (0, 1, 0), point
    (10, 0, 10). It pins the inclusive gate; no other test failed with the gate made exclusive.
  - [x] `aSphereOutsideTheWindowMakesNoContact` (added at landing) — the worked example's
    terrain and a sphere of radius 2 at (1201, 0, 2000), 1 m beyond the window's edge: nothing.
  - [x] `replacingTheSamplesReplacesTheSurfaceAndTheBox` (added at landing) — a flat 3 × 3
    terrain of samples 50 at (0, −50, 0), then `replaceHeightSamples` with 50, 80, 50 by
    column: `maxSampleHeight` 80, `highestSurfaceHeight` and the top of `getAABB()` 30, the
    surface 30 at x = 0 and 15 at x = 50 with normal normalize(0.3, 1, 0).
  - [x] `entityOrderDoesNotMatter` — `useBroadPhase = false`; a flat 3 × 3 terrain at y = 0, a
    static plane at y = −5 and a sphere of radius 1 and mass 10 starting at (10, 3, 10), in the
    orders (terrain, plane, sphere), (plane, terrain, sphere) and (sphere, plane, terrain):
    after 600 updates of 1/60 s the sphere is at 0.9933 ± 1e-3 in all three.
- **Observable completion criteria:** the fifteen tests pass, and the whole suite still passes
  with no golden changed (no existing world contains a terrain body). No change in the app.
- **Edge cases and expected results:**
  - A probe outside the window → no contact; the body falls.
  - A probe far below the surface → a contact with a large depth; `correctPosition` moves the
    body out by 20 % of it per substep.
  - A body wholly above the highest sample → not paired by the broad phase; with the broad phase
    off, rejected by the first line of `probeVsTerrain`.
  - A capsule lying across a ridge → its end spheres only (the known limit above).
  - A terrain and a plane in one world → no contact between them, no endless recursion.
  - Two contacts of equal depth → `deepest` keeps the earlier one, as everywhere else.

### Milestone 3 — The terrain owns its collision body, and the scene gets a physics world ✅ (landed 2026-12-22, 25a389a)

- **Learning objective:** keep three consumers of one bake in step: the texture, the node
  position and the collision samples. See bodies land on the drawn ground.
- **Prerequisites:** Milestone 2. `TerrainObject.follow`'s four steps (its comment);
  `StaticStructure.init` (a game object that creates its own static body);
  `FlightboxWithPhysics.buildScene` (entities collected, then `setEntities` once at the end).
- **Engine integration points:**
  - `TerrainObject.makeProceduralTerrain` (ends at line 177): build the `TerrainObject` into a
    local constant instead of returning it directly, create the body, return the constant.
  - `TerrainObject.follow`: one line after `heightMap = Self.makeHeightTexture(...)` (line 348).
    Add to the function's comment that step 3 now has two parts.
  - `FlightboxWithTerrain`: two stored properties next to `let jet`; one line in `addTerrain`'s
    `.procedural` case after `addChild(ground)`; a new private function `addDropTestSpheres`;
    changes inside `buildScene`'s `switch terrainHeightSource` (lines 60 to 72); the sun's
    direction (line 93); one line at the end of `buildScene`; one line in `doUpdate` after the
    `ground.follow(...)` call (line 174).
  - The sun must be fixed in this milestone. `buildScene` places the sun 100 m above the jet
    and then takes the light's direction from that position (`sun.setLightDirection(sun.getPosition())`).
    Today the jet starts at 800 m, so the direction is (0, 900, 4): almost straight up. With
    the jet near the ground at about −157 m the sun's position is (0, −57, 4), the light would
    come from below, and the terrain would get ambient light only. The pseudocode gives the
    light the direction it has today, as a value that does not depend on the jet.
  - The other objects placed from the jet's position (the F-16, the capsule, the quad, the two
    transparent spheres, the red `sunBall` and the `debugLine` that starts at height 0) move
    down with the jet. They have no bodies and are not touched.
- **Algorithm:**

```pseudocode
// TerrainObject.makeProceduralTerrain, replacing the final "return TerrainObject(...)"
terrainObject = engine: TerrainObject(terrain: …, heightTexture: …, heightSource: …,
                                      sampleSpacing: …, heightSamples: …)      // the existing call
// RigidBody.init registers the body as terrainObject.rigidBody. The scene adds it to its world.
engine: TerrainRigidBody(gameObject: terrainObject,
                         heightSamples: heightSamples,
                         samplesPerSide: samplesPerSide,
                         sampleSpacing: sampleSpacing narrowed to Float)        // 100
return terrainObject

// TerrainObject.follow, directly after the line that replaces heightMap
// The same array the texture was just made from. The node moves a few lines below, in this
// same call, so physics never sees new samples at the old position.
if rigidBody is a TerrainRigidBody
    that body.replaceHeightSamples(heightSamples)
```

```pseudocode
// FlightboxWithTerrain: new stored properties, next to "let jet"
physicsWorld = engine: PhysicsWorld(updateType: .HeckerVerlet)
entities = empty list of RigidBody

// addTerrain, .procedural case, after addChild(ground)
if ground.rigidBody exists
    entities.append(ground.rigidBody)

// buildScene, inside "switch terrainHeightSource", .procedural case. The .heightMapImage case
// does not change. jetX and jetZ are new variables next to jetHeight and start at 0. jetHeight
// becomes a variable that first gets the old air start (heightAmplitude + 200): the fallback
// when the terrain has no body or the start point is outside its grid.
startX_m = 30
startZ_m = 60
terrainBody = ground.rigidBody as TerrainRigidBody                   // if it is not one: print a message, keep the fallback, no spheres
groundUnderStart = terrainBody.surfaceUnder(worldX: startX_m, worldZ: startZ_m)   // -172.39 m with the default parameters
jetX = startX_m
jetZ = startZ_m
jetHeight = groundUnderStart.height_m + 15                           // the kinematic jet hovers 15 m up, in view of the ground
kinematicFloorHeightInOriginalFrame = -heightAmplitude               // unchanged
addDropTestSpheres(terrainBody, aheadOfX: startX_m, aheadOfZ: startZ_m)

// after the switch: "jet.setPosition(0, jetHeight, 0)" becomes
jet.setPosition(jetX, jetHeight, jetZ)

// the sun (line 93): "sun.setLightDirection(sun.getPosition())" becomes
sun.setLightDirection(sunDirection)
// sunDirection is a new local constant, set in the switch next to jetHeight. It points from the
// ground toward the sun, and it is the value the old start heights gave:
//   .procedural:     (0, heightAmplitude + 300, 4)      // 600 + 200 + 100 = 900, as before
//   .heightMapImage: (0, jetHeight + 100, 4)            // (0, 200, 4), as before
// sun.setPosition(0, jetPos.y + 100, 4) stays: it only places the node and the red sunBall.
// Reword the comment above it: the direction no longer reads the position.

// the last line of buildScene
physicsWorld.setEntities(entities)

// doUpdate, directly after the ground.follow(...) call
physicsWorld.update(deltaTime: GameTime.DeltaTime narrowed to Float)
```

```pseudocode
// Five spheres of radius 1 … 5 m in a row across x, 60 m ahead of the jet, 20 m above the ground.
function addDropTestSpheres(terrainBody, aheadOfX startX_m, aheadOfZ startZ_m)
    for sphereIndex in 0 ..< 5
        radius_m = 1 + sphereIndex
        x_m = startX_m + (sphereIndex - 2) * 15                      // 0, 15, 30, 45, 60
        z_m = startZ_m + 60
        ground = terrainBody.surfaceUnder(worldX: x_m, worldZ: z_m)
        if ground is nothing continue                                // cannot happen 60 m from the centre
        sphere = engine: Sphere()                                    // the unit sphere has radius 1
        sphere.setScale(radius_m)
        sphere.setColor(engine: randomPaletteColor())
        sphere.setPosition(x_m, ground.height_m + radius_m + 20, z_m)
        body = engine: SphereRigidBody(gameObject: sphere, collisionRadius: radius_m)
        body.mass = 100
        body.restitution = 0.3
        entities.append(body)
        addChild(sphere)
```

- **Tests** (app-hosted: `TerrainObject` needs Metal; in
  `ToyFlightSimulatorTests/GameObjects/TerrainHeightTextureTests.swift`):
  - [x] `proceduralTerrainCarriesACollisionBody` — `makeProceduralTerrain(params: default,
    sideLength: 12_800)`: `rigidBody` is a `TerrainRigidBody`, static, with `samplesPerSide` 129,
    `sampleSpacing` 100 and `heightSamples` equal to the object's. Its surface under (0, 0) is
    −172.99075 ± 1e-3 and under (30, 60), where the jet starts, −172.39192 ± 1e-3.
  - [x] `followHandsTheNewBakeToTheCollisionBody` — record the surface under (30, 60). Call
    `follow` with a focus of (1000.5, 0, 0) and a zero offset (the centre moves to sample 12, as
    in the existing follow tests). The body's `heightSamples` equal the object's new array and
    differ from the old one, and the surface under (30, 60) is within 1e-3 of the recorded value
    (measured: at most 0.0004 m over 1,000,000 points).
  - [x] `imageTerrainHasNoCollisionBody` — `TerrainObject(size: [8, 8])`: `rigidBody` is nil.
  - [x] `collisionBodyMovesWithTheFloatingOrigin` (added at landing) —
    `FloatingOrigin.applyOffset` with (1003, −150, 417) on the terrain node, then `follow` with a
    focus of (1000.5, 0, −450) and that offset (the centre moves to sample (12, −4)). After each
    step the surface under the shifted point (30 − 1003, 60 − 417) is the recorded height + 150,
    within 1e-3, with the same normal.
  - [x] `droppedSphereStaysOnTheTerrain` (added at landing) — the scene's 3 m sphere, attached to
    a `Sphere` node, and the terrain's own body in a `.HeckerVerlet` world for 15 s, with the same
    shift at 4 s and the same recentre at 6 s. Its depth never exceeds 0.1 m (measured 0.045 at
    the landing) and stays between 0 and 0.03 m from 10 s on (measured 0.0055 to 0.0068).
- **Observable completion criteria:** in the app, scene "FlightboxWithTerrain", renderer
  `TiledMSAATessellated`: the jet hovers 15 m above a valley floor and five spheres fall onto
  the ground ahead of it, bounce a little and stay on the surface. No sphere passes through the
  ground, floats above it or sinks into it by more than a few centimeters. They then slide
  downhill, slowly at first: sphere contacts have no friction, and the ground under them slopes
  2.1° to 2.8° toward the jet, which accelerates a sphere at 0.37 to 0.47 m/s². Within about
  30 s they pass under the jet and leave the chase camera's view. The terrain is lit as before (if
  it is dark, the sun's direction still comes from its position). The spheres throw no shadow on
  the ground: the terrain's fragment shader does not read the shadow map yet (a TODO in
  `tessellation_gbuffer_fragment`). The stats overlay (Y) still shows the frame rate it showed
  before (not compared at landing).
- **Edge cases and expected results:**
  - A recentre (fly 400 m): the log line "Terrain recentred…" appears and the spheres do not
    jump.
  - A floating-origin shift (fly 1 km): the spheres do not jump. The terrain node and the
    spheres' nodes are direct children of the scene and shift together.
  - Fly more than 6 km from the spheres: they are outside the window and fall. Expected.
  - The image source (`terrainHeightSource` set to `.heightMapImage`): no terrain body and no
    spheres; the scene behaves as today, with an empty physics world.
  - A scene reset (Cmd+R): a new scene object is built with a new world; nothing is carried over.

### Milestone 4 — The strut ray ✅ (landed 2026-12-24, 1d928ba)

- **Learning objective:** why a ray against a height field can be a ray against one plane when
  the ray is short, and what a second pass repairs.
- **Prerequisites:** Milestone 2. `NarrowPhase.rayVsPlane` (front face only, distance ≥ 0) and
  `LandingGearSuspension.accumulateForces` pass 1.
- **Engine integration points:**
  - `NarrowPhase.swift`: add `rayVsTerrain` after `probeVsTerrain` and `shapeVsTerrain`.
  - `PhysicsWorld.swift`: add `raycastStaticGround(from:direction:maxDistance:)` directly below
    `raycastStaticPlanes`. Put a comment on `raycastStaticPlanes`: the plane part of
    `raycastStaticGround`; the struts no longer call it directly.
  - `LandingGearSuspension.swift`, pass 1 of `accumulateForces`: the call changes from
    `raycastStaticPlanes(from: attachWorld, direction: -up)` to
    `raycastStaticGround(from: attachWorld, direction: -up,
    maxDistance: strut.reach * pose.uniformScale)`. The reach is the rest length plus the wheel
    radius. With the rest length alone the jet bounces for ever, on planes too.
- **Algorithm:**

```pseudocode
// Distance along a unit ray to the terrain, and the normal there, or nothing.
// Valid for short rays only: it looks at the triangle under the ray's start and the triangle
// under the first hit, not at every triangle along the ray.
function rayVsTerrain(origin, direction, maxDistance_m, terrain) -> RayHit or nothing
    groundUnderStart = terrain.surfaceUnder(worldX: origin.x, worldZ: origin.z)
    if groundUnderStart is nothing return nothing
    // Pass 1: the plane of the triangle under the start. A point of that plane is straight
    // below the origin at the surface height. rayVsPlane answers nothing for a ray that points
    // away from the plane or starts below it, as it does for a plane.
    firstDistance_m = rayVsPlane(origin, direction,
                                 planePoint: (origin.x, groundUnderStart.height_m, origin.z),
                                 planeNormal: groundUnderStart.normal)
    if firstDistance_m is nothing return nothing
    // Pass 2: the ray may come down over a neighbouring triangle. Look up the triangle under
    // the first hit (no farther than the ray reaches) and intersect with that plane.
    firstHit = origin + direction * min(firstDistance_m, maxDistance_m)
    groundUnderHit = terrain.surfaceUnder(worldX: firstHit.x, worldZ: firstHit.z)
    if groundUnderHit is nothing return nothing
    distance_m = rayVsPlane(origin, direction,
                            planePoint: (firstHit.x, groundUnderHit.height_m, firstHit.z),
                            planeNormal: groundUnderHit.normal)
    if distance_m is nothing or distance_m > maxDistance_m return nothing
    return RayHit(distance: distance_m, normal: groundUnderHit.normal)

// PhysicsWorld: the nearest static ground along a short ray: planes and terrains.
function raycastStaticGround(from origin, direction, maxDistance_m) -> RayHit or nothing
    nearestHit = nothing
    planeHit = raycastStaticPlanes(from: origin, direction: direction)      // unchanged
    if planeHit exists and planeHit.distance <= maxDistance_m
        nearestHit = planeHit
    for each entity that is a TerrainRigidBody and is static
        terrainHit = NarrowPhase.rayVsTerrain(origin, direction, maxDistance_m, entity)
        if terrainHit exists and (nearestHit is nothing or terrainHit.distance < nearestHit.distance)
            nearestHit = terrainHit
    return nearestHit
```

- **Tests** (Metal-free):
  - [x] `TerrainCollisionTests.workedExampleRay` — the worked example's body: from
    (970, 73.9, 1820) straight down, `maxDistance` 5 → distance 1.7; tilted 10° toward +x →
    1.71414; both with normal (−0.03995, 0.99875, 0.02996). Tolerance 1e-4.
  - [x] `TerrainCollisionTests.rayMisses` — 3 × 3 samples, spacing 100, heights 0, 0, 50 by
    column, body at (100, 0, 100) (flat up to x = 100, then rising 0.5 per meter). From
    (50, 3, 50) straight down: 3.0 with `maxDistance` 5; nothing with `maxDistance` 2; nothing
    pointing up; nothing from (250, 3, 50), outside the grid; nothing from (50, −1, 50), below
    the surface.
  - [x] `TerrainCollisionTests.rayAcrossACrease` — the same grid; from (99.5, 1, 50) along
    normalize(1, −1, 0), `maxDistance` 5 → 1.17851 (5√2 / 6) with normal
    (−0.44721, 0.89443, 0). One pass alone would answer 1.41421.
  - [x] `TerrainCollisionTests.rayThatLandsBeforeACrease` (added at landing) — the same grid;
    from (99, 0.5, 50) along normalize(1, −1, 0), `maxDistance` 5 → 0.70711 with normal
    (0, 1, 0). A second pass that looks at the end of the reach instead of the first hit fails.
  - [x] `TerrainCollisionTests.raySecondPassStaysWithinReach` (added at landing) — the same grid;
    from (99.5, 1, 50) along normalize(1, −0.005, 0), `maxDistance` 5 → 2.47528 with normal
    (−0.44721, 0.89443, 0). Without the `min` the second pass looks 200 m away, outside the grid.
  - [x] `LandingGearSuspensionTests.rayReachesTheContactPatch` (added at landing) — a strut with
    rest length 1 m and wheel radius 0.5 m on a body of scale 2, so a reach of 3 m, over a plane:
    attach heights 2.9921875, 2.75, 2.25 and 3.5 m → compressions 0.0078125, 0.25, 0.75 and 0.
    The suite's other strut has no wheel and scale 1, where the rest length is the reach.
  - [x] `LandingGearSuspensionTests.raycastStaticGround` (next to `raycastStaticPlanes`) — a flat
    3 × 3 terrain at y = 2 and a static plane at y = 0: from (0, 5, 0) down with `maxDistance`
    10 → 3 (the terrain is nearer); with `maxDistance` 2 → nothing; with the terrain removed
    → 5; with `maxDistance` 4 and no terrain → nothing.
  - [x] `GearSuspensionWorldTests.settlesOnFlatTerrainAsOnThePlane` — add a helper
    `makeF22OnTerrain(terrain:at:rotation:)` next to `makeF22OnGear`; it differs only in the
    ground body and the start position. A 9 × 9 terrain of samples all 50, body at (0, −50, 0);
    the jet from (3, 2.5, 7); 600 updates of 1/60 s. The assertions of `settlesOnStruts`,
    unchanged: height 1.93 ± 0.02, compressions 0.162, 0.114, 0.114 ± 0.01, pitch −0.45 ± 0.15°,
    no airframe contact (measured: 1.9287, 0.1649, 0.1137, 0.1137, −0.481°, the plane's values
    to four decimals).
  - [x] `GearSuspensionWorldTests.holdsOnATenDegreeSlopeWithBrakes` — 33 × 33 samples, height
    (row − 16) × 100 × tan 10°, body at the origin (the ground rises toward +z). The jet starts
    2.2 m along the slope's normal above the point (30, 30 × tan 10°, 30), pitched 10° nose up
    (`simd_quatf(angle: -10°, axis: X)`), brake 1. After 300 updates it moves less than 1 cm in
    the next 300, pitch 10.2 ± 0.3°, no airframe contact.
  - [x] `GearSuspensionWorldTests.rollsDownATenDegreeSlopeWithoutBrakes` — the same with brake
    0: (speed at 10 s − speed at 5 s) / 5 = 1.510 ± 0.03 m/s², which is
    g × (sin 10° − 0.02 × cos 10°): gravity along the slope minus the rolling resistance.
  - [x] `GearSuspensionWorldTests.standsAcrossATenDegreeSlope` — the height rises with the
    column instead, the jet starts rolled 10° (`simd_quatf(angle: 10°, axis: Z)`), brake 0:
    moves less than 1 cm between 5 s and 10 s (side grip is 0.8 of the load), roll 11.1 ± 0.3°,
    compressions 0.162, 0.143, 0.081 ± 0.01 (the downhill main carries more).
  - [x] `GearSuspensionWorldTests.parksOnTheRealTerrain` — the scene's bake at the origin; the
    jet from (30, surface + 2.2, 60); 600 updates. The origin is 1.929 ± 0.02 m above the
    surface along the normal, compressions 0.163, 0.116, 0.112 ± 0.01, no airframe contact, and
    it moves less than 1 cm in 600 more updates.
  - [x] `GearSuspensionWorldTests.bellyRestOnFlatTerrain` — the flat terrain, gear retracted:
    height 1.05 ± 0.05 (measured 1.0445), contacts from "fuselage" only.
- **Observable completion criteria:** the tests pass and every existing test in
  `LandingGearSuspensionTests` and `GearSuspensionWorldTests` passes unchanged (the plane path's
  results do not move: hits beyond the strut's reach were already ignored). No change in the app
  yet: the scene's jet has no gear.
- **Edge cases and expected results:**
  - An inverted aircraft → the ray points up, `rayVsPlane` answers nothing, no strut force.
  - An attach point already below the surface → nothing; the airframe contact handles it.
  - A ray that crosses two creases within its reach → the second pass is not exact. With 100 m
    cells a 1.5 m ray can do that only next to a sample, where the creases meet. Measured there on
    the scene's bake with 20,000 rays tilted by up to 30°: at most 1.2 mm off, and never a hit
    where there is none or the reverse.
  - A strut over the window's edge → nothing; cannot happen for the jet the window follows.

### Milestone 5 — The jet lands on the terrain ✅ (landed 2026-12-25, 4af4531)

- **Learning objective:** assemble a physics aircraft outside `applyAircraftSwap`, and check
  the whole chain in the app: samples, triangles, probes, rays, struts.
- **Prerequisites:** Milestones 3 and 4. `FlightboxWithPhysics.applyAircraftSwap` lines 281 to
  318 (the body, the gear and the reporter this milestone repeats for one aircraft).
- **Engine integration points:** `FlightboxWithTerrain` only.
  - `let jet = F22()` becomes `let jet = F22_CGTrader()` (owner decision 1).
  - A new private function `makeJetAPhysicsAircraft()`, called from `buildScene`'s `.procedural`
    case. It must run before the final `physicsWorld.setEntities(entities)`.
  - The gear is down at launch: `F22AnimationConfig` creates the landing-gear layer with
    `initialState: .active`, which is what `Aircraft.isGearDown` reads. Nothing to add.
  - In the `.procedural` case: `jetHeight` changes from "+ 15" to "+ 2.2". The
    `kinematicFloorHeightInOriginalFrame` value stays −`heightAmplitude`: a jet with a body
    ignores the floor, and the fallback for a terrain without a body still needs it. The image
    case uses the floor as before.
  - The comment above `jet.kinematicFloorHeightInOriginalFrame = …` ("The floor is not ground
    contact…") now describes the image source only; reword it.
- **Algorithm:**

```pseudocode
// The calls applyAircraftSwap makes for the CGTrader F-22, for this scene's one jet.
function makeJetAPhysicsAircraft()
    // Mass and inertia come from the flight model. Aircraft syncs them into the body whichever
    // of the two is assigned first.
    jet.flightModel = engine: F22SimpleFlightModel()
    // RigidBody.init registers the body as jet.rigidBody, and Aircraft.rigidBody's didSet
    // installs the force hook that runs the flight model, the attitude controller and the gear.
    jetBody = engine: RigidBody(gameObject: jet)
    jetBody.colliders = engine: AircraftColliderSpec.spec(for: .f22_cgtrader)      // fuselage, wings, empennage
    jetBody.restitution = 0.2
    jet.gearSuspension = engine: LandingGearSuspension(struts: AircraftLandingGearSpec.spec(for: .f22_cgtrader))
    // Console lines for touchdowns and airframe contacts: the two closures of
    // applyAircraftSwap (lines 303-318), with jet in place of playerAircraft. onContact's second
    // argument is the OTHER body: the reporter needs the jet's velocity at the contact point
    // minus the other body's there. The other body's velocity alone is always 0 for the terrain.
    reporter = engine: TouchdownReporter(bodyLabel: jet.getName())
    jet.gearSuspension.onLandingGearEvent = report the event with reporter
    jetBody.onContact = report the contact with reporter, capturing jet weakly
    entities.append(jetBody)

// buildScene, .procedural case (replaces Milestone 3's line for the height)
jetHeight = groundUnderStart.height_m + 2.2      // the wheels first touch at 2.05 m: a 0.15 m drop onto the gear
makeJetAPhysicsAircraft()
```

  Optional, not needed for collision (owner decision 5): set `playerAircraft = jet` and
  `playerAircraftType = .f22_cgtrader` after `addChild(jet)`. That turns on the HUD tapes and
  the X-key collider overlay, whose cyan strut lines show the wheels' contact points.

- **Tests** (the plan had none, because this milestone is wiring that needs Metal; all five were
  added at landing). The first four are app-hosted, in the new
  `ToyFlightSimulatorTests/Scenes/FlightboxWithTerrainTests.swift`, and build the real scene. That
  is safe because the test bundle has its own copy of `SceneManager` and the other managers. Run
  the whole suite and the iOS build too.
  - [x] `jetStartsAsAPhysicsAircraft` — one body in the world with the F-22's colliders, the flight
    model's mass and a finite inertia; three struts, gear down; at (30, ground + 2.2, 60).
  - [x] `jetSettlesOnItsWheelsAndStays` — 10 s of the scene's own `update()`: 1.929 ± 0.02 m above
    the surface along the normal, compressions 0.163, 0.116, 0.112 ± 0.01, no airframe contact,
    less than 1 cm of movement in the last 5 s.
  - [x] `jetStandsOnTheGroundAfterARecentre` — the jet is put down at (970, ground + 2.2, 530),
    where the slope is 0.57°. The centre moves to sample (8, 4) and the jet stands as above.
  - [x] `airframeContactIsClassifiedByTheClosingSpeed` — the console line for four contacts: 5 m/s
    and 1 m/s onto the terrain, a wing that strikes it by rotation alone (6 m/s), and a sphere
    that rolls into the parked jet at 4 m/s.
  - [x] `GearSuspensionWorldTests.hillsideArrivalIsACrash` (Metal-free) — gear up at 60 m/s into
    the 10° slope: the fuselage closes at 12.4 ± 0.5 m/s, an impact, and the origin stays more
    than 0.5 m above the ground.
- **Observable completion criteria** (scene "FlightboxWithTerrain", renderer
  `TiledMSAATessellated`):
  - [x] At launch the jet drops 0.15 m onto its wheels and stays. The console prints one
    `[Touchdown] F-22_CGTrader sink 1.6… m/s` line (1.63 measured) and no `[CRASH]` or `[Scrape]`
    until the test spheres arrive (see the edge cases). The wheels are on the drawn ground, with
    no gap and no sinking.
  - [x] It does not creep: the slope there is 0.64° and rolling resistance holds up to 1.15°.
    Measured: at most 1 mm in 45 s.
  - [ ] Throttle up, take off, and land on a hillside: a `[Touchdown]` line, and the jet stands
    tilted with the slope. Without the brake (B) it rolls when the slope along its rolling
    direction is steeper than about 1.15° (rolling resistance is 0.02 of the load). With the
    brake held it stays on slopes up to about 20° (prototype: it holds at 20° nose uphill and
    nose downhill, and slides at 22° nose downhill). At landing only a scripted take-off was run:
    straight ahead the jet hits a test sphere and touches the rising ground with its fuselage
    before it is airborne.
  - [x] Fly into a hillside: `[CRASH] F-22_CGTrader.fuselage hit Terrain at … m/s`, and the jet
    does not pass through. Measured at 100 m/s into a 32° slope: 60.23 m/s.
  - [x] Gear up (G) on the ground: the jet drops onto its fuselage (`hit Terrain` lines) and
    slides downhill, because airframe contacts have no friction.
  - [x] Fly 3 km (several recentres and floating-origin shifts) and land again: the wheels are
    on the ground there too. Checked by moving the jet with code and putting it down 2.2 m above
    the ground: 1.9287 m along the normal, as at the start.
  - [ ] The stats overlay (Y) shows the same frame rate as before this plan. Not compared.
  - [x] After landing: update `CLAUDE.md` (the scene and floating-origin paragraphs that describe
    the kinematic floor and say only `FlightboxWithPhysics` has physics) and
    `.claude/rules/physics.md` (the terrain body, `raycastStaticGround`).
- **Edge cases and expected results:**
  - The image source → the jet stays kinematic at 100 m with its floor at 0; no body is made.
  - The jet stays parked → after about 17 s the 4 m test sphere slides into its nose at 4.06 m/s and
    the 5 m one into its right wing at 2.50 m/s, two `[CRASH]` lines. The jet moves by less than
    1 mm. (In Milestone 3 the spheres passed under the hovering jet, which had no body.)
  - The jet flies below the terrain's edge (more than 6.4 km from the centre cannot happen: the
    window follows it).
  - A wheel in a different triangle from the other two (at a sample point, where up to eight
    triangles meet) → each strut uses the triangle under it, and the jet takes the stance the
    three heights give. At (0, 0), a sample point, it settles rolled 0.87°.
  - An arrival faster than the gear can take → `[GearOverload]`, then the fuselage capsule
    touches (`[CRASH]`), as on the flat runway.

## Simple version, then optimized version

- **Simple version:** Milestones 1 to 5. It is the only version this plan builds.
- **Optimized version:** none planned, because the measured cost leaves nothing worth
  optimizing. One query (height and normal) is 11.5 ns in an optimized build and 416 ns in an
  unoptimized one. Like for like on a flat terrain against a plane, per substep: the jet on its
  gear costs 2.61 against 2.47 µs optimized and 67.3 against 51.3 µs unoptimized, so the
  terrain adds 16 µs, 0.19 % of the 8,333 µs a 120 Hz frame has. A hundred resting spheres cost
  75.1 against 74.4 µs optimized, and no measurable difference unoptimized (614 against 615 µs).
  The one cost outside the step is the scan for the highest sample at each recentre: 0.02 ms
  optimized and 0.8 ms unoptimized, next to a bake that already takes 0.5 and 17 ms there.
- **Runtime switch:** none, as there is one version.
- **Comparison:** not applicable. To confirm the cost in the app, compare the frame rate in the
  stats overlay (Y) before and after Milestone 5, and the update thread's time in Instruments if
  it ever matters.
- **Fidelity note:** the later steps worth planning change fidelity, not speed. In the order
  the measurements suggest:
  1. A capsule's core where it crosses a crease (up to 1.43 m on this terrain, gear up only):
     walk the core through the cells it crosses and probe at each crossing.
  2. Friction for airframe and sphere contacts (the compound-bodies plan's D.4), so that a
     belly landing stops and spheres stay on a slope.
  3. Exact sphere tests near a crease (at most 0.14 m for a 1.35 m radius, 0.99 m for 10 m):
     the closest point on each triangle the sphere overlaps.
  4. A ray that marches through the grid, for weapons and a radar altimeter.
  5. Collision beyond the window, with the tiles of the level-of-detail plan.

## Pitfalls and how to detect them

| Symptom | Likely cause | How to check |
|---|---|---|
| Wheels float or sink by meters in some cells and are exact in others | The split rule is wrong, or `height10_m` and `height01_m` are swapped: inside `triangleSurface`, or where `surface` reads them (index + 1 is the next column, + `samplesPerSide` the next row) | `splitFollowsThePatchQuadrant` for the rule; `workedExampleCell` for `triangleSurface`; `workedExampleSurface` (grid built by array element) and `surfaceEqualsTheBakeAtEverySample` for the reads in `surface`, which the other two never call; park at cell centres in two neighbouring quadrants of one patch |
| Everything is exact on this Mac but off on another GPU or after an OS update | The tessellator's split changed | Run `debugging/claude/terrain_tessellator_split_2026-12-13.swift`; its last line says whether the rule holds |
| The ground is off only near height 0, next to a patch edge's midpoint | Tessellation factor above 4 there (known mismatch) | Owner decision 3 |
| The jet falls through the ground after flying 400 m | `follow` did not hand the new samples to the body, or did it after `setPosition` in a later tick | `followHandsTheNewBakeToTheCollisionBody`; the line belongs next to the `heightMap` assignment |
| The ground is hundreds of meters off after flying 1 km | The body is detached, so its position does not shift with the floating origin | In the scene the body must be built with `gameObject: terrainObject` |
| The gear never touches; the jet rests on its belly with the gear down | `LandingGearSuspension` still calls `raycastStaticPlanes` | `settlesOnFlatTerrainAsOnThePlane` |
| The jet on its gear bounces for ever, on the flat runway too, and prints `[GearOverload]` at every touchdown | The strut ray's `maxDistance` is shorter than the strut's reach, so the ground is first seen deep in the travel | `rayReachesTheContactPatch`, `settlesOnStruts` |
| Every crash into the terrain prints as `[Scrape]` at 0.00 m/s | The `onContact` handler reads the velocity of its second argument, the other body, and not the closing velocity | `airframeContactIsClassifiedByTheClosingSpeed` |
| Stack overflow in `generateContacts` | The two-grounds guard is missing | `aPlaneAndATerrainMakeNoContactAndReturn` |
| "Float value cannot be converted to Int because it is NaN" | The inside-the-grid check comes after the conversion, or is written as "outside, then leave" | `outsideTheGridIsNothing` with NaN |
| A body never collides with the terrain though it is inside the window | The AABB's top is `maxSampleHeight` without the node's y, or its bottom is `-infinity` | `boxOfTheWindow` |
| The assertion "more contacts in one pair than the specs can produce" | More probes per collider than planned (all eight box corners appended) | A box appends only its deepest corner |
| Spheres never stop on a slope; a gear-up jet slides for ever | No friction on these contacts | Expected (fidelity step 2) |
| A sphere far from the jet disappears | It is outside the window | Expected (not in scope) |
| The parked jet rolls away | The slope is above 1.15° and the brake is off | Expected; hold B |
| The terrain turns dark once the jet starts near the ground | The sun's direction is still taken from its position, which is now below height 0 | Milestone 3's `sunDirection` |
| A hitch at each recentre in a Debug build | The bake (17 ms unoptimized), not collision | The "Terrain recentred" log line prints the bake time |

## References

1. **Origin:**
   - `research/claude/planet_scale_terrain_research_2026-11-12.md`, section 1.2.9 — the
     project's own source for "one set of samples, the same interpolation on both sides", with
     worked example 7 (the corner heights this plan's worked example reuses). Read rules 1, 2, 4
     and 5 and the "Limit" paragraph on tessellation.
   - An original publication for height-field collision by local triangles could not be
     established. It is standard practice in physics engines (the two entries below), and the
     probe-per-shape reduction is this plan's design.
   - Christer Ericson, *Real-Time Collision Detection* (Morgan Kaufmann, 2005), chapter 5, "Basic
     Primitive Tests": testing a sphere against a plane, intersecting a segment with a plane,
     and the closest point on a triangle to a point (the test fidelity step 3 needs; the
     scratch script uses it as the exact reference). The codebase already cites sections 5.1.9
     and 5.3.3 of this chapter. Section numbers for the three tests are not given here because
     the book was not at hand to check them.
2. **Detailed explanation:**
   - NVIDIA PhysX 5.4.1, "Geometry", section "Height Fields" —
     https://nvidia-omniverse.github.io/PhysX/physx/5.4.1/docs/Geometry.html (read 2026-12-13).
     Each sample holds "a 16 bit integer height value, two materials … and a tessellation flag";
     "the flag and materials refer to the cell below and to the right of the sample point" and
     "indicate along which diagonal to split it into triangles". Why: a production engine stores
     the split per cell, which is the idea behind `cellIsSplitAlongDiagonal00To11`. The page
     shows the two flag values only as images, and it has no sentence that requires the
     rendered mesh to use the same split.
3. **Reference implementation:**
   - Bullet, `btHeightfieldTerrainShape` (zlib licence) —
     https://github.com/bulletphysics/bullet3/blob/master/src/BulletCollision/CollisionShapes/btHeightfieldTerrainShape.cpp
     (read 2026-12-13). Study `processAllTriangles`: it converts the query box to a range of
     grid indices ("convert input aabb to a range of heightfield grid points (quantize)") and
     picks each cell's diagonal with `if (m_flipQuadEdges || (m_useDiamondSubdivision &&
     !((j + x) & 1)) || (m_useZigzagSubdivision && !(j & 1)))`. That is the general form of
     this plan's query: all cells under a box instead of the one cell under a point, and a
     switchable split rule. Its "diamond" rule alternates per cell, where this engine's GPU
     alternates per half patch. The file's raycast path selects the opposite cells for the
     diamond rule (`((z + x) & 1) > 0`); read from the code only, not run.
   - Jolt Physics, `HeightFieldShapeSettings` —
     https://jrouwe.github.io/JoltPhysics/class_height_field_shape_settings.html — listed and
     fetched by the research document for its block compression; not re-read for this plan.
   - In this codebase: `NarrowPhase.shapeVsPlane` and `rayVsPlane` (the tests the probe and the
     ray reuse), `PlaneRigidBody` (the body-level pattern) and `LandingGearSuspension` (the
     ray's caller).

Not verified: the Direct3D 11 reference tessellator (`tessellator.cpp`, vendored in Mesa under
`src/gallium/auxiliary/tessellator/`), which would explain the measured split. The GitLab page
returned a bot-protection page and the GitHub mirror path returned 404. The split in this plan
rests on the measurement alone.

Adaptations made for this engine: one cell and one triangle per probe instead of every triangle
under the shape's box; the split comes from a rule measured on the GPU instead of a stored flag
per cell; the query works in the terrain node's local Float frame so that the floating origin
and the recentre need no code in Physics; the ray is two plane tests instead of a grid march;
and the surface is the half-space below the triangles, so that a body which tunnelled is pushed
out.

## Owner decisions

1. **The scene's aircraft.** `F22_CGTrader` (recommended: colliders and gear) or keep `F22()`,
   which would collide as a 2 m sphere with no gear. Decided 2026-12-25: `F22_CGTrader`.
2. **The start.** Parked at (30, ground + 2.2, 60) (recommended: the gear contact is visible at
   launch) or the current air start 200 m above the highest ground. Decided 2026-12-25: parked.
3. **`maxTessellation: 4` for the procedural terrain.** It removes the known mismatch near
   height 0 by keeping the drawn surface at factor 4 unless the camera is within 1 m of a patch
   edge's midpoint. It is one argument in `makeProceduralTerrain`, and it changes drawing.
4. **A capsule's middle.** Leave it as a known limit (this plan), or plan fidelity step 1 now.
5. **`playerAircraft` in this scene.** Two lines in Milestone 5 turn on the HUD and the X-key
   overlay. Open: not set when Milestone 5 landed.
6. **The split measurement.** Decided 2026-12-13: kept as
   `debugging/claude/terrain_tessellator_split_2026-12-13.swift`.

## Pseudocode style

- Structure with `function name(inputs) -> output`, `for each`, `while`, `if / else`, and
  `return`. No language-specific syntax and no real API calls. An engine touchpoint is written
  as `engine: SceneManager.RemoveObject(object)`.
- Names are descriptive. A quantity name carries its unit as a suffix: `_m`, `_s`, `_mps`, `_N`,
  `_rad`. Frames are named where they matter: `worldVelocity_mps`, `bodyLocalAttachPoint_m`.
- One idea per line. A comment says what a step does, not what the syntax is.
- When the math uses symbols, define each symbol once, above the block, and map it to the
  name used in the pseudocode.

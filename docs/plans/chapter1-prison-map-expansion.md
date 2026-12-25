# Chapter 1 Expansion Plan — 2-Story Prison Map & 3-Zone Sewer Escape

This plan maps the authored 3D Prison Map design (`Prison Map.obj` from `map.zip`) onto the **Escape From North Korea** Roblox architecture, expanding Chapter 1 from a linear single-corridor graybox into a **2-story 24-cell prison breakout + central control room heist + cooperative 60-stud vertical dirt dig shaft + 3-zone underground sewer escape** (target clear time: **7–10 minutes** for solo and 1–5 player parties).

---

## 1. Spatial Audit of `Prison Map.obj`

Analysis of `Prison Map.obj` (764,773 vertices, 4,566 named groups, footprint `285 × 303 × 531` studs) reveals a multi-level layout spanning three elevation bands:

### Floorplans & Side Elevation

| View | Visual Reference |
| --- | --- |
| **Prison Ground Floor (`Y: 234–255`)** | ![Prison Ground Floor](assets/prison_floor1.png) |
| **Prison Upper Floor & Control Room (`Y: 256–277`)** | ![Prison Upper Floor](assets/prison_floor2.png) |
| **East Wing Close-up (Lasers, Checkpoint, Garage, Dig Shaft)** | ![Prison East Wing](assets/prison_east_wing.png) |
| **Underground Sewer Interior (`Y: 173–197`)** | ![Underground Sewer Interior](assets/sewer_interior.png) |
| **Side Elevation Profile (`Z vs Y`)** | ![Side Elevation Profile](assets/profile_ZY.png) |

### Key Zones Extracted from the Map

| Zone | Map Coordinates (approx.) | Named Assets Found | Gameplay Role in Expansion |
| --- | --- | --- | --- |
| **Spawn Cell** | `X[-65,-40] Y[235] Z[-45,-19]` | `Cellspawn1/2`, bunk/toilet/sink unions, `Triponodec51abeda1` | Post-arrest cell spawn; hide **Metal Shard** in toilet, lockpick `CellDoor` |
| **2-Story Cellblock** | `X[-66,106] Y[235–277] Z[-191,-18]` | `Cell1c`–`Cell24c`, 2 grand staircases, `Guard1`–`Guard4`, prisoner NPCs (`Rolfroy`, `LeftDude`, `Rig`, `Startercharacter`) | Open multi-guard stealth & vertical exploration; ambient NPC hints |
| **Floor 2 Control Room** | `X[17,48] Y[257–275] Z[-133,-102]` | 24× `Opendoor`/`Closedoor`, `Opengarage1`/`Closegarage1`, `Laserbeam1`, `Laser1` | Mid-prison objective: disable the stacked laser barrier + optional cellblock riot override |
| **Laser Threshold & Security Office** | `X[70,104] Y[235] Z[-190,-107]` | `Laser2`–`Laser10`, `Button1`, `Checkpoint1`, `Qwerty763`, `Lamplight1`, `SecurityGuard` | Security choke point into the restricted NE wing; major mid-chapter checkpoint |
| **Roll-Up Garage & Military Yard** | `X[104,170] Y[235] Z[-190,-145]` | `Door1`, `Roll1`–`Roll5`, `Button11/21`, `GlassWall1/2`, 5× `NorthKoreanSoldier` squads (`Knife`, `Grenade`), `Flag1/2`, `Ring1/2` | **Fail-forward satirical trap:** opening the front garage reveals Big Kim's garrison blocking the exit, funneling players to the Dig Room |
| **Maintenance & Dirt Dig Shaft** | `X[22,70] Y[175–235] Z[-190,-135]` | `Shelves1`–`3`, `Post2`/`Board7`, `Qwerty761/762`, `East/West/North/Southwall`, **369× `Dirtl`** blocks | Grab **Shovel** from storage shelves → cooperative 5-layer dig down 60 studs into the sewers |
| **Sewer Zone 1 (Toxic Sludge)** | `X[44,84] Y[175–182] Z[-179,-66]` | `ObbyPart1`, `Basepuddle1`, `Glowpuddle1`, 14× `BlackInkPuddle`, 5× `Blob`, ~12 floating barrel clusters | Drop landing checkpoint + floating barrel obby over glowing toxic sludge |
| **Sewer Zone 2 (Flooded Channel)** | `X[42,78] Y[176–182] Z[-88,+9]` | `Platform11`, `Light1/2`, `Water1/2`, `TheBiggestOne1`→`Smaller1`→`TheSmallestOne1`, `Bottom1` drain alcove | Mid-sewer checkpoint + fair stepping-stone obby + hidden drain alcove |
| **Sewer Zone 3 (Rat Tunnel & Exit)** | `X[35,85] Y[174–205] Z[+9,+155]` | `Rat1` (`Z=+60.4, Y=194.7`), arched tunnel continuing to `Z=+155` | Expand into **Giant Rat Boss Arena** (`LooseGrate` + `BigKimPlushie` + `RatExitGate`) + **Escape Shaft Climb** to surface exit |
| **NE Upper Vent & Unused Basement** | Vent: `X[105,218] Y[255–278]`<br>Basement: `X[-62,10] Y[220]` | `Brick1` + elevated east duct;<br>`StoneFloor1` + `Exitzone1/2` (`Y=181`) | Vent → optional secret Golden Plushie;<br>Basement (`StoneFloor1`) → repurposed as the **Opening Computer Room** (remove orphan `Exitzone1/2`) |

---

## 2. Expanded Chapter 1 Flow (5 Acts, 7 Checkpoints)

```mermaid
flowchart LR
    A["Act 1: Opening Room<br/>(Message Big Bao <20s)"] -->|"Arrest Blackout"| B["Act 1B: Cellspawn<br/>(Shard -> Pick Lock)"]
    B --> C["Act 2: 2-Story Cellblock<br/>(4 Guards + F2 Control Room)"]
    C -->|"Control Room Laser Override"| D["Act 3: NE Security Wing<br/>(Checkpoint1 + Garage Trap)"]
    D --> E["Act 3B: Maintenance & Dig Room<br/>(Shovel -> Dig 60-stud Dirt Shaft)"]
    E -->|"Drop to ObbyPart1"| F["Act 4: Toxic Sludge & Water Sewer<br/>(Barrels -> Platform11 -> Stepping Stones)"]
    F --> G["Act 5: Giant Rat Arena & Exit<br/>(3-Hit Plushie Boss -> Escape Lift)"]
```

### Checkpoint Progression

| # | Checkpoint ID | Location | Objective | Mechanics & Beats |
| --- | --- | --- | --- | --- |
| 1 | `Opening` | Opening Computer Room (`StoneFloor1` chamber, `Y=220`) | *Send Big Bao a message* | Existing `<20s` laptop + Bao reply + arrest blackout (`OpeningController`). |
| 2 | `Cell` | `Cellspawn` (`X=-54, Y=235, Z=-27`) | *Find a tool* → *Open the cell door* | Grab **Metal Shard** in cell toilet → pick `CellDoor`. |
| 3 | `ControlRoom` | Floor 2 Control Room (`X=34, Y=257, Z=-119`) | *Disable the laser gate* | Sneak past `Guard1`–`Guard4` across Floor 1, climb either grand staircase (dodging upper `Laserbeam1`), and hit the Control Room laser override (plus optional 24-cell riot button). |
| 4 | `SecurityOffice` | `Checkpoint1` (`X=69, Y=235, Z=-139`) | *Find a shovel* | Pass the disabled `Laser2`–`Laser10` doorway into the NE office. Optional comic gag: opening `Door1`/`Roll` exposes Big Kim's `NorthKoreanSoldier` barricade! |
| 5 | `SewerEntry` | `ObbyPart1` (`X=60, Y=177, Z=-174`) | *Cross the toxic sludge* | Grab **Shovel** from `Shelves1`–`3` → cooperatively dig through **5 horizontal dirt strata** in the `Dirtl` shaft → land safely on `ObbyPart1`. |
| 6 | `SewerMid` | `Platform11` (`X=60, Y=180.5, Z=-77`) | *Cross the flooded tunnel* | Clear Zone 1 floating barrels over `Glowpuddle1`, hit `Platform11` checkpoint, then cross Zone 2 `Water1/2` stepping stones + sweeping sewer hazard. |
| 7 | `PreRat` | Sewer Tunnel Entry (`X=60, Y=177, Z=+25`) | *Lure the rat onto the grate* → *Climb the escape shaft to exit* | Widened **Giant Rat Arena** (`Z=+35..+95`) with existing 3-hit **Big Kim Plushie + Loose Grate** loop, `RatExitGate`, Bao's maintenance radio, and the final **Escape Shaft Lift** (`Z=+105..+155`) to `SewerExit`. |

### Optional Collectibles Built Into the Map
- **3 Hidden Golden Big Kim Plushies** (party-friendly discovery toasts):
  1. Floor 2 `Cell14c` (unlockable via the Control Room `Opendoor` console).
  2. NE upper breakable-brick vent duct (`Brick1` → `X=105..218`).
  3. Sewer Zone 2 West drain alcove (`Bottom1` at `X=50, Z=-43`).

---

## 3. Map Geometry & Playability Fixes

1. **Zone 2 Tiny Stepping Stones (`Smaller1` / `TheSmallestOne1`):** Scale up from `0.5`/`0.2` studs to fair walkable pads (`≥ 3.5–4.5` studs) and verify every gap passes `SewerDebrisTuning.VerifyPlatformGaps()`.
2. **Narrow Rat Tunnel & Elevated `Rat1` (`Y = 194.7`):** Widen `Z = +35..+95` into a floor-level ~`42 × 42` arena at `Y = 177` so `RatBossService` + `PlushieGrateMechanic` remain readable and fair for 1–5 players.
3. **60-Stud Vertical Dirt Shaft Safety:** Clear dirt in 5 discrete horizontal party-synced strata (`DigShaftService`) with a cushioned landing pad + `SewerEntry` checkpoint on `ObbyPart1` and guard rails preventing accidental overshoot into `Glowpuddle1`.
4. **Orphan Geometry (`StoneFloor1` & `Exitzone1/2`):** Repurpose `StoneFloor1` (`Y=220`) as the enclosed Opening Computer Room and omit floating `Exitzone1/2`.
5. **Dual Map Integration Support:** Rebuild `src/graybox/Chapter1Builder.luau` procedurally matching this layout so `rojo build` works standalone, AND add `src/graybox/Chapter1MapBinder.luau` so `LevelLoader.server.luau` automatically tags/binds a Studio-authored `Chapter1PrisonMap` model if present in `Workspace` or `ServerStorage/Maps/`.

---

## 4. Architecture & Code Changes

### Shared Contracts (`src/shared/`)
- `ChapterConfig.luau`: Update `Chapter1CheckpointOrder` & `CheckpointRank.Chapter1` to the 7 checkpoints; add `LaserOverridePressed` flag and `GarageDoor` / `DigShaft` gate constants (keeping `SewerGrate` compatibility).
- `Types.luau`: Extend `CheckpointId`, `GateId`, `PartyFlagId`, and `FailureReason` (add `CaughtBySoldiers` if needed or reuse `CaughtByGuard`).
- `Tags.luau`: Add `DigShaftLayer`, `SecuritySwitch`, `GarageTrapZone`, `GoldenPlushie` tags and `GuardGroupId` / `GroupId` attributes.
- `Strings.luau`: Add objectives, prompts, prisoner hints, Control Room / Garage Trap / Dig progress cues, and Golden Plushie discovery messages.

### Server Services (`src/server/`)
- `Chapters/Chapter1/GuardHazardService.luau`: Refactor from a single singleton guard to multi-guard instances keyed by `GuardGroupId` (`Guard1`–`Guard4` + `SecurityGuard`), keeping backward compatibility when no group ID is set.
- `Chapters/Chapter1/LaserHazardService.luau`: Add optional `GroupId` attribute support and `SetPairGroupDisabled(groupId, durationOrInfinite)` API for the Control Room override.
- `Chapters/Chapter1/ControlRoomAndSwitchesService.luau` *(new)*: Handle `ControlRoomLaserOverride`, `ControlRoomCellRiot` (24-cell door toggle), `LaserGateButton`, and `GarageDoorSwitch` + `GarageTrapZone` North Korean Soldier gag.
- `Chapters/Chapter1/DigShaftService.luau` *(new)*: Manage 5-layer cooperative dirt digging (requires `HasShovel`, idempotent, party-synced, clean reset on `OnRunReset`).
- `Chapters/Chapter1/CheckpointAndExitService.luau`, `NarrativeBeatsService.luau`, `Services/RunStateModel.luau`, `Debug/QaCommands.server.luau`: Update for the 7 checkpoints, new narrative zones, and `/qa warp` aliases.
- `Bootstrap/LevelLoader.server.luau`: Detect Studio `Chapter1PrisonMap` via `Chapter1MapBinder.luau` with automatic fallback to `Chapter1Builder.Build()`.

### Client & UI (`src/client/`)
- `Controllers/GuardVisualsController.luau`: Track and animate multiple guards independently by `guardId`.
- `Controllers/Chapter1AudioCues.luau`: Register new cue IDs (`ControlRoom`, `GarageTrap`, `DigProgress`, `GoldenPlushie`).

### Tests & Verification (`tests/`)
- Update `SharedContracts.spec.luau`, `RunStateModel.spec.luau`, `Chapter1Flow.spec.luau`, and `CoopEdgeCases.spec.luau`.
- Verify:
  - `stylua --check src tests`
  - `selene src tests`
  - `rojo build -o build.rbxl`
  - `lune run tests/run.luau`

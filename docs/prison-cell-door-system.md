# Realistic Sliding Prison Cell Door System (Issue #50)

A reusable, server-authoritative sliding steel prison cell door system designed for the North Korean detention facility in **Escape From North Korea Roblox**. Built from strict Luau (`--!strict`), pure relative `CFrame` math (zero hardcoded world coordinates), configurable `Attribute`s, and optimized 4-collider geometry.

## Multi-Angle Visual Verification

| View | Screenshot |
| --- | --- |
| First-person closed (`CELL-01`) | ![First-person closed](assets/issue-50/01_fp_closed.jpg) |
| First-person open (`CELL-01`) | ![First-person open](assets/issue-50/02_fp_open.jpg) |
| Close-up: lock housing, food slot, welds & hinges | ![Close-up lock and food slot](assets/issue-50/03_closeup_lock_foodslot.jpg) |
| Overhead sliding rail, brackets & roller carriages | ![Overhead rail and rollers](assets/issue-50/04_overhead_rail_rollers.jpg) |
| Interior cell view | ![Interior cell angle](assets/issue-50/05_interior_cell_angle.jpg) |
| Multi-door corridor independence (`01` open, `02` open, `03` locked) | ![Multi-door corridor](assets/issue-50/06_multi_door_corridor.jpg) |

## Architecture

| File | Purpose |
| --- | --- |
| `src/shared/Tags.luau` | Adds `PrisonCellDoor` to `Tags.Names`. |
| `src/shared/PrisonCellDoorState.luau` | Pure-Luau state machine (`Locked`, `Unlocked`, `Opening`, `Open`, `Closing`), attribute constants/defaults, debounce, obstruction reversal math, and relative `CFrame` helpers (`ComputeSlideOffset`, `ComputeLeafCFrame`). Free of `game:GetService` calls so it runs under Lune. |
| `src/graybox/PrisonCellDoorBuilder.luau` | Procedural builder producing the full 5×9 stud doorway opening, aged concrete surround, weathered slate-green steel frame, 7 cylindrical vertical bars, hinged food delivery slot with barrel hinges & slide latch, lock housing with animated `Deadbolt`, interior/exterior pull handles, strike jamb receiver, overhead sliding rail with 5 gusseted wall brackets & end-stops, flush-seated cast-iron roller carriages, and riveted cell number plaques on both faces. |
| `src/server/Services/PrisonCellDoorService.luau` | Auto-discovered server controller (`Priority = 30`) managing all `PrisonCellDoor`-tagged models independently: `ProximityPrompt` interaction, smooth `TweenService` motion, deadbolt retraction, 3D spatial SFX, `RunService.Heartbeat` player obstruction reversal during closing, optional auto-close, `OnRunReset` restoration, and public hooks for future key/escape/control-room systems. |
| `src/server/Chapters/Chapter1/PrisonProgressionService.luau` | Skips legacy lift-and-fade `PartyGate` binding on `PrisonCellDoor`-tagged doors and delegates `CellDoor` gate unlocks to `PrisonCellDoorService`. |
| `src/graybox/Chapter1Builder.luau` | Integrates 3 independent doors: `PrisonCellDoor_01` (Locked, requires `HasShard`), `PrisonCellDoor_02` (Unlocked, rotated `-90°`), and `PrisonCellDoor_03` (Locked, rotated `+90°`). |
| `tests/PrisonCellDoor.spec.luau` | Lune unit test suite covering state lifecycle, authorization, debounce, busy guards, obstruction reversal, relative CFrame rotation math, multi-door independence, and reset behavior. |

### Stationary vs. Moving Geometry & Collision Optimization

Each built door model contains ~265 detailed visual parts separated cleanly into:

- **`Stationary/`** (`ConcreteFrame`, `StrikeJambReceiver`, `OverheadRailAssembly`, `CellIdPlate_Exterior`, `CellIdPlate_Interior`, `ObstructionZone`, `InteractionAnchor`).
- **`MovingLeaf/`** (`PrimaryPart = LeafPivot`, `CollisionProxy`, `SteelFrame`, `VerticalBars`, `FoodDeliverySlot`, `LockAssembly`, `Deadbolt`, `RollerCarriage_1`, `RollerCarriage_2`).

Only **4 `BasePart`s per door** have `CanCollide = true`:
1. `Stationary.ConcreteFrame.LeftJamb`
2. `Stationary.ConcreteFrame.RightJamb`
3. `Stationary.ConcreteFrame.TopHeader`
4. `MovingLeaf.CollisionProxy`

Every decorative weld collar, bolt, hinge, rust/grime patch, and bar sets `CanCollide = false`, `CanTouch = false`, and `CanQuery = false` to eliminate avatar snagging and keep physics queries cheap.

## Configurable Attributes

All attribute names and defaults are exported from `PrisonCellDoorState.Attributes` and `PrisonCellDoorState.Defaults`:

| Attribute | Type | Default | Description |
| --- | --- | --- | --- |
| `DoorId` | `string` | `model.Name` | Unique identifier used by `PrisonCellDoorService` API calls. |
| `CellNumber` | `string` | `"01"` | Display number stamped onto exterior/interior plaques and prompt `ObjectText`. |
| `State` | `string` | `"Locked"` / `"Unlocked"` | Live authoritative state (`Locked`, `Unlocked`, `Opening`, `Open`, `Closing`). |
| `Locked` | `boolean` | `true` | Initial lock state on bind/reset; updated live as state changes. |
| `OpenDuration` | `number` | `1.35` | Full slide-open duration (seconds). |
| `CloseDuration` | `number` | `1.25` | Full slide-close duration (seconds). |
| `SlideDistance` | `number` | `5.10` | Total horizontal travel distance in studs along local `X`. |
| `SlideDirection` | `number` | `1` | `1` slides along local `+X`; `-1` slides along local `-X`. |
| `DebounceSeconds` | `number` | `0.45` | Minimum delay between accepted player interactions (anti-spam). |
| `RequiredFlag` | `string` | `""` | Optional `RunStateService` party flag required to unlock via prompt. |
| `RequiredKeyAttribute` | `string` | `""` | Optional `Player` boolean attribute or `Tool` name in `Backpack`/`Character` required to unlock. |
| `AutoCloseDelay` | `number` | `0` | Optional seconds after opening before automatically closing (`0` disables). |
| `ObstructionCheckEnabled` | `boolean` | `true` | When `true`, reverses a closing door back to `Open` if a live player stands in `ObstructionZone`. |
| `PromptDistance` | `number` | `8.5` | `ProximityPrompt.MaxActivationDistance` (server enforces `+6.0` tolerance). |
| `PromptHoldDuration` | `number` | `0` | `ProximityPrompt.HoldDuration`. |
| `GateId` | `string` | `""` | Optional `ChapterConfig.Gates` ID unlocked in `RunStateService` when opened. |
| `NextObjectiveId` | `string` | `""` | Optional objective ID set in `RunStateService` when unlocked via prompt. |
| `LockedHint` | `string` | `"Cell door is locked."` | Narrative cue hint shown to players who try a locked door without access. |
| `SoundLockId` | `string` | `rbxassetid://9120104391` | Lock engagement SFX (ProSoundEffects). |
| `SoundUnlockId` | `string` | `rbxassetid://9120098454` | Unlock snap SFX (ProSoundEffects). |
| `SoundSlideId` | `string` | `rbxassetid://9119207765` | Metallic sliding rail roller SFX (ProSoundEffects). |
| `SoundCloseSlamId` | `string` | `rbxassetid://9116701972` | Heavy door closing impact SFX (ProSoundEffects). |
| `SoundLockedRattleId` | `string` | `rbxassetid://9125690985` | Locked rattle / obstruction clank SFX (ProSoundEffects). |
| `SoundVolume` | `number` | `0.7` | Base 3D spatial volume (`InverseTapered`, `6`–`42` studs). |

> Set any `Sound*Id` attribute to `""` to mute that event cleanly without triggering empty-asset warnings.

## Adding or Duplicating Doors

### Option A: Procedural Placement (Recommended for Rojo Builds)

Place a `5.0 × 9.0` stud wall opening (wall thickness `1.0` stud) and call `PrisonCellDoorBuilder.Build(...)`:

```luau
local PrisonCellDoorBuilder = require(ServerStorage.GrayboxBuilders.PrisonCellDoorBuilder)

-- Local -Z faces exterior corridor; +Z faces cell interior.
-- Example: wall facing corridor -X, sliding toward world -Z:
PrisonCellDoorBuilder.Build({
	parent = cellModel,
	name = "PrisonCellDoor_04",
	cframe = CFrame.new(8.5, 0, -40) * CFrame.Angles(0, math.rad(90), 0),
	doorId = "CellDoor_04",
	cellNumber = "04",
	locked = true,
	slideDirection = 1,
	requiredKeyAttribute = "CellKey_04",
	lockedHint = "Need the Cell 04 key.",
})
```

### Option B: Studio Duplication

Duplicate any existing `PrisonCellDoor_*` model in Studio, move/rotate it to align with a `5.0 × 9.0` opening, and update `DoorId`, `CellNumber`, `Locked`, `SlideDirection`, and any key/flag attributes. `PrisonCellDoorService` automatically binds new `PrisonCellDoor`-tagged models via `CollectionService:GetInstanceAddedSignal`.

## Server Hooks for Future Key & Escape Mechanics

```luau
local PrisonCellDoorService =
	require(ServerScriptService.Server.Services.PrisonCellDoorService)

-- Direct control (by DoorId string or Model)
PrisonCellDoorService.UnlockDoor("CellDoor_03", player.UserId)
PrisonCellDoorService.OpenDoor("CellDoor_03", player.UserId)
PrisonCellDoorService.CloseDoor("CellDoor_03", player.UserId)
PrisonCellDoorService.LockDoor("CellDoor_03", player.UserId) -- succeeds only when closed
PrisonCellDoorService.ResetDoor("CellDoor_03")
local currentState = PrisonCellDoorService.GetDoorState("CellDoor_03")

-- Custom access validator hook (returns true to grant unlock access)
local disconnect = PrisonCellDoorService.RegisterAccessValidator(function(plr, _model, doorId)
	return doorId == "CellDoor_03" and plr:GetAttribute("HasMasterKey") == true
end)

-- State transition signal
PrisonCellDoorService.OnDoorStateChanged:Connect(function(model, newState, prevState, actorUserId)
	print(model.Name, prevState, "->", newState, "by", actorUserId)
end)
```

## Verification & Testing

### Automated Checks (CLI)

```sh
stylua --check src tests
selene src tests
rojo build -o build.rbxl
lune run tests/run.luau
```

### Studio Playtest Checklist

1. Build and open `build.rbxl` in Roblox Studio, then start **Play**.
2. Confirm **zero** errors or warnings in Studio Output.
3. Verify closed `CELL-01` blocks player movement into `GuardCorridor`.
4. Attempt to open locked `CELL-01` (without `HasShard`) and `CELL-03`; confirm state remains `Locked` and rattle SFX plays.
5. Collect `ToiletShard` (or set `HasShard`), unlock `CELL-01`, and verify smooth sliding motion, retracted deadbolt, and unobstructed walk-through.
6. Spam interact on `CELL-02` rapidly and verify debounce/busy guards prevent overlapping tweens.
7. Stand in `CELL-02`'s doorway and close the door; verify automatic reversal to `Open`, then step clear and confirm clean close to `Unlocked`.
8. Confirm `CELL-01`, `CELL-02`, and `CELL-03` operate independently and report identical `State`, `Locked`, leaf position, and prompt text on both `Server` and `Client`.

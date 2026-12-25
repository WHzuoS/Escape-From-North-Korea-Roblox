# Escape From North Korea Roblox
## Game design and prototype plan

**Pitch.** A message to Big Bao gets you thrown in prison. Break out through the sewers, bluff your way into Big Kim’s mansion, and turn a stolen pair of royal underwear into the most ridiculous getaway in the country.

Build a story-driven chase obby for solo play and parties of up to five. The tone is cartoon satire aimed at Big Kim, his vanity, and the absurd rules players are forced to follow. Give Big Bao a recurring role as the escape partner, from the opening computer message to the final pickup. Treat the working title and character names as existing project choices.

## Core loop

**Read the cue → time a jump or interaction → grab what you need → outrun the consequence → reach a checkpoint.**

Teach with visible and audible cues, then combine them under pressure. Keep each room’s objective to one action, such as “Find a tool” or “Get to the garage.” Put checkpoints before major hazards and bosses. Use a visible cause when a player gets caught and aim for a quick retry. Use timed pressure during chases, a short countdown during the mansion finale, and an extraction clock during the military stage.

## Chapter plan

| Chapter | What the player does | Refinement |
| --- | --- | --- |
| Opening | Use the makeshift computer to send Big Bao a distress message. An arrest sequence puts the player in a cell. | Give the player control immediately. Let Bao’s reply introduce the escape objective before the arrest. Aim to reach the cell within 20 seconds of gaining control. |
| Prison | Find a metal shard in the toilet, open the cell, dodge the guard and cross laser rooms. Find a shovel and dig through an exit grate. | Use the interrogation as a brief fail-forward gag. A wrong answer drops the player into the cell with an alarm line. Give the player one clear shovel objective. Add optional tool rooms after the route itself works. |
| Underground | Cross debris over toxic sewage, then face a giant rat with a Big Kim plushie. | Give the rat two or three readable charge cycles. As it recovers, players squeak the plushie to lure it onto a loose grate. Each success opens more of the exit. Bao’s message from a maintenance radio leads into the town. |
| Town | Blend into a public ceremony by copying the audience’s clap and responding at statues. Earn a mansion invitation. | Combine your timing games into one ceremonial parade. A cue tells players to walk, freeze, or clap. A few clean responses fill a visible approval meter. A missed cue resets the current section. The invitation rewards apparent loyalty and gives Bao a route into the mansion. |
| Mansion | Take Big Kim’s underwear and sprint through the mansion toward the garage. The mansion starts coming apart and the crew escapes in his car. | Make the theft serve the story. The garment has the garage keycard clipped to it, so the joke also gives players a reason to grab it. Switch the objective immediately to “Get to the garage.” Use a short collapsing hallway as the timed finish and a scripted car exit for the first version of the chapter. |
| Military yard | Keep an extraction beacon active while cartoon drones close in. Earn access to a getaway tank. | Start with 60–90 seconds as a tuning hypothesis. Give the mech an arcade knockback pulse. Other players can reset tripped power switches during the defense. In solo play, switches sit within a short run of the mech station. |
| Border | Drive the tank along a short arcade course, dodge Big Kim’s helicopter hazards, and reach Big Bao’s pickup. | Give each incoming hazard a clear ground marker. After three attack patterns, Bao lowers a rope ladder and the goal changes to “Reach Bao.” First version uses a fixed course, one driver, and a shared crew finish. |

The through-line is Bao’s plan to get you out. Town earns access to the garage, the mansion getaway strands you in the yard, and the beacon lets Bao guide the final pickup. Give each transition one short line or visual so players understand where they’re headed.

## First playable chapter

**Build the opening, prison, and sewer in one Roblox place.** Aim for a 4–6 minute first clear. Here is the proposed route:

1. Computer desk → send the message and cut to the cell.
2. Cell → collect the shard and open the door.
3. Guard corridor → teach one obvious attack or patrol cue and lead into a short chase.
4. Laser room → use one laser pattern and place a checkpoint before it.
5. Maintenance room → pick up the shovel and use it at the marked grate.
6. Sewer → cross two debris sections with a checkpoint before the rat.
7. Rat encounter → complete the plushie mechanic and reach the exit marker.

Prototype with plain blocks and temporary sounds. Start with a fixed route, a single guard, one plushie interaction, and a clear finish screen with a replay button. For this chapter, guard capture and falling in sewage can share the checkpoint reset. Keep the rat behavior in a small arena and use a short, repeatable lunge so players can learn its timing.

### Build order and acceptance checks

| Milestone | Build | Acceptance check |
| --- | --- | --- |
| 1. Complete route | Graybox rooms, item prompts, objectives, and checkpoint respawns. | A fresh player can go from computer desk to sewer exit and can restart the chapter from the finish screen. |
| 2. Make failure readable | Guard movement, laser cues, sewer hazards, and retry feedback. | A player can describe what caught them and respawns at the intended checkpoint with the correct objective. |
| 3. Add the payoff | Rat arena, plushie interaction, brief intro and ending, rough sound cues. | The player can solve the boss using cues in the room. The sequence can be retried without leaving a stuck gate or boss. |
| 4. Playtest and add party support | Touch controls, full solo run, and a party run with up to five. | A friend can drop out during the run and the remaining players can finish. Failed or slower players can rejoin at a reached checkpoint. |
| 5. Build the flagship set piece | Block out the mansion theft, chase, and garage finish as a standalone prototype. | The theft immediately communicates the exit goal. Players can recall the mansion sequence after the playtest. |

Build only these milestones initially. Expand into the town, military yard, and border once the first chapter and mansion chase are fun with temporary art. The outline groups some stages into different worlds. Use chapter transitions inside one place during prototyping, then revisit place boundaries when distinct environments or party flow justify the change.

## Roblox implementation notes

- Use a server-owned chapter state for each active run. Track each player’s checkpoint, the party’s opened gates, and the current encounter independently. Keep objective and checkpoint changes on the server. Use the client for HUD, sound, and visual effects.
- Start each server with one active party run. Let a party gate open once for the group, so collecting a unique item never gives one player exclusive control of progression. Make interaction handling idempotent so simultaneous requests leave the gate and objectives consistent.
- Keep boss encounters scoped to their arena. If everyone wipes, reset the encounter. If one player gets caught, return that player to the last safe checkpoint and let the rest continue. For party tests, start each run with the players who are present and let late arrivals spectate until the next run.
- Keep mobile input to move, jump, and a single contextual interact action. Pair audio and color cues with visible animation, shapes, or icons so muted audio and color perception do not determine success.

## Playtest decisions

Recruit five new testers across touch and desktop, then run a separate party test. Use the following as first-pass targets and tune them after observing players.

| Question | First-pass target | What to change |
| --- | --- | --- |
| Do players know how to start? | At least 4 of 5 reach the guard corridor without coaching. | Move the prompt or simplify the objective that caused the stall. |
| Do failures feel fair? | Most testers can explain what caught them. Aim to restore control within 3 seconds. | Make the warning earlier or more visible before adjusting difficulty. |
| Is the rat mechanic readable? | At least 4 of 5 try the plushie without a spoken hint. | Put the plushie where the player sees the rat react the first time. |
| Does co-op survive mistakes? | Test simultaneous interaction, an individual respawn, a full wipe, and a departure. Every run can continue or reset as intended. | Repair gate and encounter state before adding stages. |
| Which moments are worth expanding? | Ask each tester what they remember and whether they would replay with friends. | Build the next chapter around actions players actually enjoyed. |

## Replay and monetization

After the first chapter plays well, test chapter clear times and optional hidden plushies. Keep the first shop simple if players return: plushie skins, getaway vehicle cosmetics, or victory emotes. Keep checkpoints, the full story, and the standard endings available to everyone.

## First Studio session

Place the cell, corridor, laser room, maintenance room, and sewer in a continuous walkable route. Wire the shard, shovel, and three checks: a caught player respawns correctly, two players picking up the same tool cannot stall the run, and touching the sewer exit ends the chapter. The first build is useful as soon as someone else can play it from start to finish.

## Expanded Obby & Full-Campaign Roadmap

To stretch playtime from a 3–5 minute prototype into a full **15–25 minute story chase obby**, expand in two tracks:

### Track 1: Expanded Prison & Mansion (Implemented)
- **Reusable Obby & Moving-Hazard System (`ObbyMechanicsService`):** Supports rideable oscillating platforms (`MovingPlatform`), spinning/sliding low beam sweepers (`SweepingHazard`), and chasm pits (`HazardVolume` with `Kind = "Pit"`).
- **Chapter 1 Expanded (~680 studs, 6 checkpoints):**
  - Laser Room upgraded to **6 staggered lasers** with a mid-room breather alcove.
  - **Security Catwalk & Sweeper Vault** (`PreCatwalk`): chasm jump sequence with opposing sliding platforms, a spinning sweeper island, and zig-zag pads crossed by a sliding beam.
  - **3-Section Sewer Gauntlet** (`SewerMid`): 5 static zig-zag rafts → midpoint checkpoint → 3 staggered sinking rafts → spinning sewer turbine island → 2 sliding barges & final sprint rafts.
  - **Escape Shaft Climb:** Ascending stepped platforms + vertical moving lift up to the elevated surface exit.
- **Mansion Heist Expanded (~600 studs, 4 checkpoints, 60s escape countdown):**
  - **Grand Foyer & Chandelier Chasm** (`MansionStart`): spawn in the palace foyer and cross chandelier balconies, sliding golden platforms, and a spinning sweeper island over a laser pit.
  - **Royal Portrait Laser Gallery** (`MansionGallery`): 6 Mansion security lasers + sliding mid-gallery sweeper leading to the Royal Bedroom.
  - **Royal Bedroom** (`MansionBedroom`) → **Collapsing Hallway** (with fallen-column sprint hurdles + 8 debris drops) → **Crumbling Chasm Courtyard Wing** (`MansionCourtyard`: sliding marble bridge slabs, 2 sliding courtyard sweepers, and 5 additional collapse zones) → **Garage & Getaway Car**.

### Track 1B: Chapter 1 Full Prison Map Expansion (Planned)
- See [docs/plans/chapter1-prison-map-expansion.md](docs/plans/chapter1-prison-map-expansion.md) for the complete spatial audit, floorplans, and implementation plan expanding Chapter 1 into the **2-story 24-cell prison**, **multi-guard stealth**, **Floor 2 Control Room laser override**, **Roll-Up Garage North Korean Soldier trap**, **cooperative 60-stud Dirt Dig Shaft**, **3-zone underground sewer**, **widened Rat Boss Arena**, and **3 hidden Golden Big Kim Plushies**.

### Track 2: Upcoming Chapters & Replay Content (Next Milestones)
1. **Chapter 2 — Town Square Parade (4–5 min):** Emerge from the sewer manhole into Big Kim Plaza. Complete a loudspeaker "Walk / Freeze / Clap / Bow" ceremony to fill a Loyalty Meter, sneak through the *Ministry of Approved Haircuts* alley obby, and hop across moving parade floats to claim the Golden Mansion Invitation.
2. **Seamless Campaign Flow & Chapter Select:** Auto-transition Chapter 1 → Town → Mansion → Military Yard → Border, with a Chapter Select drawer for replaying individual stages.
3. **Chapter 4 — Military Yard (4–5 min):** Getaway car crashes into the base; infiltrate the hangar obby, defend the extraction beacon for 60–90s using a knockback pulse turret while resetting tripped power switches, and unlock the getaway tank.
4. **Chapter 5 — Border Finale (4–5 min):** Arcade tank dash dodging telegraphed helicopter attacks across 3 escalating waves, followed by a final collapsing-bridge sprint to grab Big Bao's rope ladder.
5. **Replayability & Side Content:** 3 hidden Golden Big Kim Plushies per chapter, S/A/B/C run ranks, speedrun splits, and unlockable getaway car skins / plushie cosmetics.

Source outline: [Roblox escape North K.pdf](https://chatgpt.com/library?file_id=libfile_6787e519f4288191810ee89c6ec7ce7a&account_id=personal)

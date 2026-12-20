# Wilderness

A grounded, single-player wilderness survival game built for Godot 4.x. The project is self-contained and uses generated geometry/materials rather than unlicensed asset packs.

## Run

1. Install Godot 4.3 or newer (4.x, Forward+ or Compatibility renderer).
2. Open this folder's `project.godot` in Godot and press **F6** (or run the project with **F5**).
3. Windows desktop: export using Godot's Windows Desktop preset after installing the matching export templates.

## Controls

- **WASD** move · **Mouse** look · **Shift** run · **C** crouch · **Space** jump
- **E** gather/interact · **I** field pack/crafting · **Esc** pause

## Implemented

- Procedurally shaped 320 m terrain, forest of varied tree forms, creek, and an abandoned cabin landmark
- First-person controller, collision, crouching, sprint stamina, jumping, and mouse look
- Survival simulation: health, hunger, thirst, stamina, body temperature, fatigue, and injury hooks
- Gatherable berries, branches, stones and herbs; cabin supply search; capacity-limited inventory
- Working consumables and material-checked crafting (stone axe, campfire, bandage, fishing spear)
- Daily directional sun cycle, ambient light changes, fog and volumetric-looking depth, periodic rain/cold exposure
- Minimal survival HUD, pack and crafting screen, usable items, pause/resume/quit controls

## Architecture

`scenes/` startup scene · `scripts/player/` controller · `scripts/systems/` survival and inventory · `scripts/world/` world and interactables · `scripts/ui/` HUD. The world currently uses procedural primitive meshes as an intentional stylized blockout foundation, not claimed finished photogrammetry/PBR art. There are no third-party asset or audio dependencies.

## Current scope and honest limitations

This is a playable foundational prototype, not the entire ambitious feature list in the brief. Realistic authored foliage/terrain, animated water and weather particles, wildlife/hunting/fishing/cooking/shelter gameplay, audio, options, texture/LOD optimization and Windows export presets are not yet implemented. The creek and vegetation are static procedural geometry; the rain state currently affects temperature but does not render rain particles. The cabin is a landmark with a working supply-search interaction, not enterable interior gameplay. Add those as future milestones rather than mistaking a visual stub for a complete system.

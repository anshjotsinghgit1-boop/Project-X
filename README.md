# Project X: Open World (Godot 4 Android prototype)

A code-first third-person city prototype. The city is generated from GDScript primitives; no external art assets are required to run the first greybox.

## Requirements
- Godot 4.3 or newer (4.x)
- Android export templates and Android SDK/JDK for APK export

## Run
1. Open `project.godot` in Godot.
2. Press F5 (Run Project).
3. Desktop: WASD to move, mouse to look, Space to jump, Shift to sprint.
4. Touchscreen: left side moves, right side looks.

## Current prototype
- Third-person CharacterBody3D controller
- Follow camera and basic collision
- Deterministic procedural city grid with roads, lane markings and buildings
- Minimal touchscreen movement/look controls
- Mobile renderer setting

## Scope
This is a playable greybox foundation, not a finished GTA-scale game. The current city is a bounded 7x7-block prototype. A huge world requires streamed chunks, LOD, occlusion, baked lighting, texture atlases and strict memory budgets. Highly realistic visuals require optimized, authored or legally licensed models, materials, textures, animation and audio; code-generated boxes are placeholders.

## Next milestones
1. Add chunk streaming around the player (load/unload districts).
2. Add a drivable vehicle with suspension and camera switching.
3. Add NPC navigation and traffic simulation with per-frame budgets.
4. Add mission/state systems, save data and minimap.
5. Replace greybox geometry with optimized modular art assets.
6. Profile on target Android hardware before increasing world density.

## GitHub
This project is tracked in the Project-X repository.

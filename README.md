# Project-X — Unreal Engine 5

A clean Unreal Engine 5 C++ starting point for an Android third-person game.

## First milestone: lobby screen

- Third-person lobby camera
- Placeholder standing character assembled from engine primitive meshes
- Lobby UI with Play, Character, Inventory and Settings buttons
- Mobile-friendly touch UI foundation

## Engine

The project descriptor currently targets Unreal Engine 5.4. If your installed engine is a different UE5 minor version, open the project with that version and allow Unreal to update the descriptor.

## Open in Unreal Editor

1. Clone this repository.
2. Open `ProjectX.uproject` in Unreal Engine 5.
3. Let Unreal generate project files and compile the `ProjectX` C++ module.
4. Create/open a level containing a floor, a PlayerStart and basic lighting.
5. Set the level's GameMode Override to `ProjectXGameMode`, or use the configured global default.
6. Press Play. The lobby character and menu are supplied by C++.

The standing figure is a temporary primitive-mesh placeholder. Replace it with a properly licensed rigged character asset and idle animation in the next asset milestone.

## Android

Configure Android SDK/NDK using the matching Unreal Engine documentation and install the required Android platform components before packaging. GitHub Actions is used for source validation and orchestration; a full Unreal Android build requires a licensed/configured Unreal Engine installation and Android toolchain on a suitable runner.

## GitHub workflow

The included workflow performs lightweight repository/source checks. It does not claim to compile Unreal Engine because standard hosted runners do not include the Unreal Engine installation.

# Project X — Blender + Godot

Android-targeted 3D environment prototype.

## Asset pipeline
1. Run **Generate Blender Assets** manually.
2. Blender exports `assets/environment.glb` and `assets/character.glb`.
3. The workflow commits the GLBs to the repository.
4. **Build Android APK** uses the saved GLBs. It does not run Blender.

Open this repository in Godot 4.x. The first pass is a procedural visual foundation; test on-device and optimize vegetation density, shadow distance and draw distance before expanding the world.

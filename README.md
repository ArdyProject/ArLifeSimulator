# ArLife Simulator v0.1 (Phase 1)

Offline 3D First-Person Life Simulator prototype built with **Godot Engine 4.3** (Compatibility Renderer, GDScript) targeting Android (Redmi 10C / Snapdragon 680 / 4 GB RAM, 30 FPS target) alongside an interactive Three.js browser preview.

## Phase 1 Scope

- First-person `CharacterBody3D` controller with walk, sprint, floor-only jump, gravity, and building/object collisions
- Landscape mobile HUD with multitouch-isolated bottom-left virtual joystick, right-half touch look area, dedicated Sprint & Jump buttons, center crosshair, optional FPS counter, and sensitivity/invert-Y settings
- Desktop mouse + keyboard fallback (`WASD`, `Shift` sprint, `Space` jump, `Esc` settings)
- **Ardenton City** starter environment: 7 low-poly modern `.glb` buildings (modern houses, corner shops, mid-rise towers), asphalt roads with markings, sidewalks, central park with benches, trees, street lamps, and daytime sky/lighting

## Project Structure

```text
├── .github/workflows/android-build.yml   # Automated Android Debug APK CI/CD
├── assets/
│   ├── models/                           # Valid binary glTF 2.0 (.glb) low-poly assets
│   ├── materials/                        # Shared StandardMaterial3D resources
│   ├── textures/
│   └── audio/
├── scenes/
│   ├── main/main.tscn
│   ├── player/player.tscn
│   ├── world/ardenton_city.tscn
│   └── ui/mobile_hud.tscn
├── scripts/
│   ├── input/                            # virtual_joystick.gd, touch_look_area.gd, touch_action_button.gd
│   ├── player/                           # player_controller.gd
│   ├── ui/                               # mobile_hud.gd
│   ├── world/                            # ardenton_city.gd
│   └── main/                             # main.gd
├── project.godot
├── export_presets.cfg
└── src/                                  # Interactive Three.js web preview (.gdignore'd by Godot)
```

## Building the Android APK

### Option 1: GitHub Actions (Recommended)

1. Push this repository to GitHub on branch `main` (or trigger **Build Android APK (ArLife Simulator)** manually via **Actions -> workflow_dispatch**).
2. The workflow installs **Godot 4.3-stable**, official **4.3.stable** export templates, **JDK 17**, and **Android SDK 34**, imports all `.glb` assets headlessly, validates `project.godot`, and exports `build/ArLife-debug.apk`.
3. Download the `ArLife-debug-apk` artifact from the completed workflow run and install `ArLife-debug.apk` on your Android device (enable *Install unknown apps* if prompted).

### Option 2: Local Godot 4.3 Editor

1. Open `project.godot` in **Godot 4.3**.
2. Ensure **Android Export Templates (4.3.stable)**, **JDK 17**, and **Android SDK** are configured in **Editor -> Editor Settings -> Export -> Android**.
3. Run **Project -> Export... -> Android -> Export Project** to generate `build/ArLife-debug.apk`.

## Testing Controls

- **Android (Landscape Touch)**:
  - Left bottom thumb: Virtual joystick to move
  - Right screen drag: Rotate camera smoothly
  - `SPRINT` button: Hold while moving to sprint
  - `JUMP` button: Tap to jump when grounded
  - `SETTINGS` (top-right): Adjust camera sensitivity, toggle FPS counter, or invert Y
- **Desktop PC (Godot Editor or Web Preview)**:
  - Click viewport to lock cursor and look with mouse (`Esc` opens Settings)
  - `W A S D` / Arrow keys to move, `Shift` to sprint, `Space` to jump

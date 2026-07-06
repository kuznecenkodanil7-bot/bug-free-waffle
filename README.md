# Protocol: Sobesednik 3D

Desktop 3D prototype of the psychological horror concept **«Протокол: Собеседник»**.

This is a real Godot 4 first-person project, not a browser build and not a Pygame mockup.

## What is inside

- First-person 3D camera.
- WASD movement and mouse look.
- Console prologue with false choices.
- Transition after `Я ГОТОВ`.
- Dark room awakening scene.
- Corridor, cabinet, phone, pills, mirror, terminal and final door.
- PIN cabinet: `14`.
- Survival timer for pills.
- Phone calls with Operator questions.
- Dark Silhouette with escalation levels.
- Operator memory saved locally in `user://operator_memory.json`.
- GitHub Actions workflow for Windows `.exe` export.

## Controls

- `WASD` — move.
- `Mouse` — look.
- `E` — interact.
- `Q` — take pill.
- `1 / 2 / 3` — choose dialogue or phone answer.
- `Shift` — run.
- `Esc` — capture/release mouse.
- `R` — restart after death/ending.

## Local launch

1. Install Godot 4.3 or compatible Godot 4.x.
2. Open this folder as a Godot project.
3. Press **Run**.

On Windows, if `godot` is available in PATH, you can run:

```bat
run_dev.bat
```

## GitHub build

1. Create a GitHub repository.
2. Upload all project files, including `.github/workflows/main.yml`.
3. Commit to the `main` branch.
4. Open **Actions**.
5. Run **Build Godot 3D Game**.
6. Download artifact **ProtocolSobesednik3D-Windows**.
7. Inside will be `ProtocolSobesednik3D.exe`.

## Local Windows export

Install Godot export templates first, then run:

```bat
build_local.bat
```

The exported file will appear in:

```text
build/ProtocolSobesednik3D.exe
```

## Prototype note

The project uses simple generated geometry and materials, so there are no external 3D assets. It is designed as a playable base: mechanics first, then models, sounds, UI polish, animations and level design can be added on top.

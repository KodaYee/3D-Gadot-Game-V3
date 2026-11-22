# Pathogen (P) – movement / camera / combat foundation

Drop this folder's contents into your Godot project root (merge/overwrite). It replaces your
`scripts/*.gd` and `Characters/P/Player.tscn` (same UID, so main.tscn keeps working) and adds `Enemies/Enemy.tscn`.

## 1. Install
1. Close Godot, copy `scripts/`, `Characters/`, `Enemies/` into your project (overwrite when asked), reopen.
2. Input actions are created automatically at runtime (InputBootstrap). Existing actions keep their keys and just gain controller bindings.
   Optional: Project Settings > Physics > Common > **Physics Interpolation = on** (smoother camera).
3. Name physics layers (Project Settings > Layer Names > 3D Physics):
   1 World, 2 Player, 3 Enemy, 4 PlayerHurtbox, 5 EnemyHurtbox. Your CSG ground is already layer 1.

## 2. Player scene (Characters/P/Player.tscn)
Already wired. Tree:
- Player (player.gd)
  - ModelPivot  > **Mannequin** (your Mixamo model) + Hitbox
  - Hurtbox, HealthComponent, InputComponent, MovementComponent, LockOnComponent, WeaponComponent, AnimationComponent, IKComponent, GlowComponent
  - CameraComponent > CameraPitch > SpringArm > Camera3D
Components are linked by signals in player.gd - nothing to connect by hand.
Model faces the wrong way? Rotate the **Mannequin** node 180 degrees on Y (ModelPivot's +Z is "forward").

## 3. Dropping in a Mixamo model
1. Replace the `Mannequin` instance: delete it, right-click ModelPivot > Instantiate Child Scene > your model scene (.fbx/.tscn). Make sure it is a child of ModelPivot (not of Hitbox). Rotate it to face +Z (Mixamo usually already does).
2. IKComponent finds the Skeleton3D itself. Bone names match by suffix (RightArm, RightForeArm, RightHand, LeftArm..., Spine1, Spine2, Neck, Head), so `mixamorig:` / `mixamorig_` prefixes both work. Change them in the IKComponent inspector for non-Mixamo rigs.
3. GlowComponent: by default makes every StandardMaterial3D emissive. Set `Material Name Filter` to your accent material's name to glow only that one; set `Tertiary Color`.

## 4. Dropping in animations
1. On mixamo.com download each animation as **FBX Binary, Without Skin, 30fps**. Tick **In Place** for walk/run/strafe/etc.
2. Put the FBX files in `res://assets/animations/`. Double-click one > Advanced Import Settings > select the clip (`mixamo.com`) > tick **Save To File** and choose e.g. `res://assets/animations/idle.res` > Reimport. Repeat per animation.
3. Select **Player > AnimationComponent** and drag each `.res` onto its slot in the inspector (Anim Idle, Anim Walk, Anim Run, Anim Strafe Walk Back, ...). Loop modes are set for you; empty slots are skipped.
Slots: idle, walk, run, flow, strafe_walk_{forward,back,left,right}, strafe_run_{...} (optional), jump, fall, double_jump, land, charge_jump, dash, air_dash, slash_1, slash_2, air_slash, run_stab, flow_attack, charge_windup, charge_attack, plunge, death.
- Walk & run: ONE animation each; the model turns smoothly toward the move direction.
- Strafe (lock-on / launcher aim): BlendSpace2D fed by velocity relative to facing, so stick down->left blends back-pedal into side-step, up->left blends forward into side-step.
- Idle/walk/run blend by speed (stick pushed halfway = between idle and walk).
- Track paths must match your model (`Skeleton3D:mixamorig_Hips`). Import the character and animations from the same Mixamo rig. If tracks show as invalid, check the root node name/structure matches.
- Launcher/piercer arm aim is procedural (BoneAimModifier) so it layers over any locomotion/strafe animation. Needs Godot 4.3+.

## 5. Test scene
- Ground on layer 1. Instance `Player.tscn` (already in main.tscn).
- Instance `Enemies/Enemy.tscn` several times; set **Enemy Size** (Small/Medium/Large/Outlier) per instance. HP: 50/100/200/400. They are in group `lockable`, show a health bar, disappear on death and respawn after `Respawn Time` (0 = never).
- Checkpoints: Area3D + CollisionShape3D with `checkpoint.gd`.
- Debug: **H** = hurt 10, **J** = heal 10 (disable via Player > Debug Keys).

## 6. Controls
| Action | Keyboard / Mouse | Controller |
|---|---|---|
| Move | WASD | Left stick |
| Camera | Mouse | Right stick |
| Run toggle | tap Shift | tap L3 |
| Flow | hold Shift (InputComponent > Flow Hold Time, default 5s); tap Shift to exit to run | hold L3 |
| Jump / charge jump | Space tap / hold+release | A |
| Double jump | Space in air | A |
| Dash / air dash | RMB (direction + RMB) | R1 (or B) |
| Lock-on | Q (wheel to switch) | R3 |
| Blades out / in (attack mode) | MMB | Y |
| Attack | LMB | X |
| Launcher mode | F (hold F ~5s while in launcher = dual) | L1 |
| Fire launcher | LMB while in launcher mode | X |
Attacks: tap on ground = slash combo; Shift-run + dir = run stab; air tap = spin air slash; air hold = plunge; in Flow tap = flow attack, hold = charge attack, release = boost + spin.

## 7. Tuning (all in the inspector)
MovementComponent: speeds, jump/charge jump limit, air jumps, dash cooldown, air-dash count, flow values. WeaponComponent: attack data resources, blade length (damage vs speed), launcher cooldown (default 60s - lower it to test), dual hold time. HealthComponent: Max Health, Hit Sound (glass clink).

## 8. Enemy structure for later
Enemy = CharacterBody3D + HealthComponent + HurtboxComponent + StateMachine (child State nodes Idle/Roam/Chase/Attack stubs). States write `Enemy.desired_velocity`. Enemy attacks: add a HitboxComponent (same one the player uses) and enable it in an Attack state. Path finding: add a NavigationAgent3D to Chase. Dodge/dash: another State that sets `knockback_velocity`.

## Notes / assumptions
- "Outlier: .25 size and 4x" interpreted as 0.25 size, 4x health.
- Written without running Godot: if the editor reports a parse error, send it to me and I'll fix it.


## Update 2: animation layers, speeds, blade attacks, controls
- **CONTROLS.txt** (project root) lists every control. In game, **F1** shows/hides it with live state (speed, run, flow charge, cooldowns).
- To see/rebind controls in Project Settings > Input Map: open `tools/setup_input_map.gd` in the Script editor and press File > Run (Ctrl+Shift+X) once, then reopen Project Settings.
- Speeds: MovementComponent Walk Speed / Jog Speed / Run Multiplier (run = jog x this) / Half Stick Point. Stick halfway = walk, full = jog; with run toggled halfway = jog, full = run. Keyboard: hold Ctrl to walk. Flow speed = Jog Speed x Flow Multiplier.
- Animation slots now include `jog`, `strafe_{walk,jog,run}_{forward,back,left,right}`. Dash plays your forward-dash animation (the model turns to face the dash direction). Missing slots fall back (no `fall` slot = jump pose holds; no `air_dash` = uses `dash`).
- Landing: leave `land` empty and the fall blends straight into locomotion. If you use it, it lasts as long as the clip and is cut as soon as you push the stick (AnimationComponent > Landing).
- Upper-body layer: the optional slots `Anim Upper Blades Out / Launcher Aim / Launcher Dual` play only on the spine and up while the legs keep strafing. The arms also aim procedurally with no animation.
- Attacks without animations: the arm blade is a visible box that is also the collision shape. Cyan = idle, red = can hit now. It sweeps the path defined in each AttackData (swing type, arc angles, thrust distance). Blade length: WeaponComponent > Blade Length.

# Prototype 1: The First Morning

A tiny greybox slice of the intro: wake outside the kids' house, do the morning
chores with earthbending, and talk to your friend and the woman at the well.
Its only job is to prove the **boulder loop** (rip a stone from the ground →
throw it → rip up the next) feels good on a controller.

## Get it and open it

The prototype lives in this Git repo now. No more zips: every change arrives
as a commit you pull.

**First time (Mac, about 10 minutes):**

1. Install **GitHub Desktop** from desktop.github.com and sign in with your
   GitHub account. (No command line needed. If you prefer the terminal:
   `git clone https://github.com/TylerMoline66/forgotten-hero.git`.)
2. In GitHub Desktop: **File → Clone Repository**, pick
   `TylerMoline66/forgotten-hero`, choose a folder (for example
   `Documents/Games`), and click **Clone**.
3. Install **Godot 4.7** (standard version, not .NET) from godotengine.org.
   On a Mac, drag Godot into Applications.
4. Optional but recommended: add the Voxel Tools add-on (see **Voxel earth**
   below). The game runs without it.
5. Open Godot → **Import** → pick `project.godot` in the cloned folder →
   **Import & Edit**. If Godot asks to upgrade the project, say yes.
6. Press **F5** (or the ▶ Play button, top right) to play.

**Getting updates later:** open GitHub Desktop, click **Fetch origin**, then
**Pull origin**. Godot picks up the changed files; press F5 again.

If you changed files yourself and only want the latest version, GitHub
Desktop's **Changes** tab lets you discard your edits first.

The `.godot/` cache folder is not stored in Git; Godot rebuilds it on its own.
Inside `addons/`, only Terrain3D (`addons/terrain_3d`) is in Git. Voxel Tools
is a separate download (see **Voxel earth**).

## Controls

| Action | Controller | Keyboard / mouse |
| --- | --- | --- |
| Move | Left stick | WASD |
| Look | Right stick | Mouse (or arrow keys) |
| Ranged: stomp up a stone, press again to palm-strike it out | RT (R2) | Left click |
| Aim (camera pulls in over the shoulder) | LT (L2) | Hold right click |
| Stone armor on / off | RB (R1) | Q |
| Light attack: reverse punch, lunge punch, front kick | X (Square) | F |
| Heavy attack: hammer fist | Y (Triangle) | R |
| Jump | A (Cross) | Space |
| Talk / continue (next to someone) | A (Cross) | E |
| Free the mouse | Start | Esc |
| Test: fade the mist in / out | Back (Select) | M |
| Test: color pooling pass on / off | | P |

## The morning

1. Talk to your **Friend** by the kids' house.
2. Patch the **east wall**: throw a stone into the glowing gap at the end of the path.
3. Smash the **four field stones** behind the kids' house. A stone that hits
   one keeps going, so line two up.
4. Visit the **woman at the well**. Listen to her hum.

The village is bigger now, so wander: a **market square** with striped stalls
and lanterns to the west, a **north lane** and a **south lane** of houses, an
**orchard** beyond the east wall, and a **stream** with two bridges. Cross it
to find an **old shrine on a hill** that nobody in town remembers the purpose of.

There's also a **training post** by the path, between the kids' house and the
festival stage. Armor up and practise the combo on it. Punches break field
stones too: a heavy smashes one, a light combo takes three hits.

## Tuning the feel

All the numbers that shape the feel are at the top of `scripts/earth_rock.gd`
(rise time, how far the stone pops past your hand, throw speed, how long a
landed stone lingers) and
`scripts/player.gd` (move speed, camera, look speed). Change one, press F5,
and feel the difference. The stomp's timing and every pose of it are the
`STOMP_KEYS` keyframes at the top of `scripts/player.gd`. Hit-pause, shake and rumble strengths are set where
each event happens, using the helpers in `scripts/feel.gd`.

## Voxel earth (Dec 8, 2026)

The field behind the kids' house can be real voxel earth, using Zylann's free
Voxel Tools (MIT license). Voxel earth can be carved in any direction: craters,
holes punched into the side of the dirt mound in the field's corner, and
tunnels if you keep throwing at the same spot.

**Setup (about 5 minutes, once):**

1. Install **Godot 4.7** (standard version, not .NET) from godotengine.org.
   The voxel add-on needs Godot 4.5 or newer.
2. Go to https://github.com/Zylann/godot_voxel/releases and find
   **"Voxel Tools 1.7x (GDExtension)"**. Download its zip from the Assets list.
3. Unzip it **into this project's folder** (next to `project.godot`). You should
   now have an `addons` folder here.
4. Open the project in Godot 4.7. If Godot asks to restart the editor or
   upgrade the project, say yes.
5. Press F5. The Output panel at the bottom should say
   "the field is voxel earth (Voxel Tools found)".

On a Mac, if Godot says the voxel library "can't be opened" or is damaged,
macOS has quarantined the download. Close Godot, open Terminal in the project
folder and run `xattr -dr com.apple.quarantine addons`, then open it again.

Without the add-on, the game still runs and the field uses the spring-sheet
earth below instead. So if anything about the voxel version breaks, delete the
`addons` folder to get back to a working game.

If the voxel field looks huge, blocky or in the wrong place, set `VOXEL` to
`1.0` at the top of `scripts/voxel_field.gd` and tell Claude what you saw.
Tuning for the voxel field is at the top of that same file.

## Feel upgrade (Dec 8, 2026)

**Setup:** same as before. Unzip, open `project.godot` in Godot 4.4 or newer
(the current 4.7 is fine; Godot may ask to upgrade the project, say yes), press F5.
No plugins to install.

What's new, and where to try it:

- **Earth that really moves.** The rocky field behind the kids' house is now
  real, shapeable ground. Stomp a stone up there and it tears out a crater that
  stays. Hammer-fist it (Y) and a crack runs away from you. Throw a stone into
  it and it leaves a dent. Every hit sends a ripple through the dirt and throws
  real clods that tumble and sink back in. Armored footsteps press into it. You
  can stand in the holes you make. Scars stay: the earth remembers.
- **The small vibration, then the smack.** The stomp and the hammer fist now
  start with a low buzz on the controller that builds as you wind up, while the
  ground under the stone trembles. Then one hard spike on impact, with a short
  low tail as the ground settles.
- **Jolt physics** is switched on (Project Settings > Physics > 3D > Physics
  Engine). It's built into Godot, and it keeps the flying clods steady.

Tuning: the numbers at the top of `scripts/earth_patch.gd` (how stiff the
ground is, how fast ripples travel, how quickly they die, how deep a crater can
go). The wind-up buzz and smack are `rumble_build` and `smack` in `scripts/feel.gd`.

Known rough edges: the field stones don't sink if you dig a crater under them,
and the ground outside the field doesn't reshape yet (that's the next step if
the field feels right).

## The painted look (Dec 22, 2026)

The art direction decided on Dec 18 is now in the game. The world is
painted in brush strokes that differ by element: earth is heavy and blocky,
water long and curling, air light and sweeping (the sky, wind through the
grass), and the lanterns have short, flickering fire strokes. Built things
sit halfway between fine strokes and the land's flowing ones. The world has
no outlines. Shapes get deeper color where they meet. The hero, the other
people and any earth he bends get a soft, dark painted edge that breaks where
the sun hits. Trees, banners, bunting and grass sway in the wind, and the
strokes drift. Houses move at half the land's pace.

Press M (Back on a controller) to fade the mist in. It's a light grey-green
hue, the hero keeps most of his color, and everything slows to half speed
without stopping. P switches the screen pass off, so you can compare how it
looks and how fast it runs.

## The home valley (Dec 30, 2026)

The village now sits in a real landscape: the first region, built with the
free **Terrain3D** add-on (MIT license). It's already in this repo, so
there's nothing to download. Pull and press F5.

Walk out of town in any direction (about 700 m across):

- **North:** a track follows the stream up the valley to the pool it starts
  from, under a wall of mountains and one tall snowy peak.
- **West:** past the stream and the old shrine hill, farm terraces climb the
  hillside. Old grey boundary stones stand along them, some with a fresh
  bowl of fruit at their foot.
- **East:** past the orchard, pine forest and a sandstone butte.
- **South:** the road leaves by the festival stage, passes a knoll you can
  climb (the overlook: an old carved stone, an offering, a bench, and the whole
  valley in view), and ends at a red gate where the valley opens. Beyond it,
  on its own hill, is the city where the festival is held. You can't reach it
  yet.

Press M in the valley to see the mist over the whole region.

**Sculpting it yourself:** open `scenes/valley_terrain.tscn` in Godot. The
first time, turn the add-on's tools on in **Project → Project Settings →
Plugins → Terrain3D → Enable**. Select the Terrain3D node and the sculpting
tools appear (raise, lower, smooth, flatten, and a Color brush for painting
roads and fields; anything not painted is colored by the shader). Save the
scene to keep your changes; they're stored in `terrain/valley/`.

The land's colors and brushwork are in `scripts/painted_terrain.gdshader`
(meadow, golden patches, rock on steep slopes, snow line). The first shape
came from `tools/valley/build_valley_maps.py`; running it again would wipe
any sculpting, so don't once you've started.

If Godot is open when you pull this, close and reopen the project once so it
loads the add-on. The Output panel should then say "Valley: Terrain3D found".
If Terrain3D can't load (for example, if you delete `addons/terrain_3d`), the
game falls back to the flat village from before. On a Mac, if Godot says the
terrain library "can't be opened", run `xattr -dr com.apple.quarantine addons`
in Terminal in the project folder and reopen it.

## What's placeholder

Everything you see and hear. The hero is a first rigged model (`models/hero.glb`); set `USE_HERO_MODEL` to false at the top of `scripts/player.gd` to go back to the capsule version. The other characters are made of capsules, the village of
boxes, and the sounds are synthesized in code. Commissioned art and real
audio replace them later without changing how the game plays.

## Files

- `scripts/earth_rock.gd` – a single stone: the rise, the throw, the impact
- `scripts/earth_patch.gd` – the field's shapeable earth: craters, trenches, ripples, flying clods
- `scripts/voxel_field.gd` – the same field as carvable voxel earth, when Voxel Tools is installed
- `scripts/player.gd` – movement, camera and aiming
- `scripts/main.gd` – builds the village
- `scripts/npc.gd` – the friend and the woman, and their dialogue
- `scripts/quest.gd` – the chore order
- `scripts/hud.gd` – objective, prompts and dialogue box
- `scripts/feel.gd`, `scripts/sfx.gd` – hit-pause, shake, rumble, dust and sounds
- `scripts/melee.gd` – stone armor, the light combo and the heavy attack
- `scripts/training_post.gd` – the post you practise on
- `scripts/character_anim.gd` – walk cycle, breathing, the stomp and throw animations
- `scripts/toon.gd` – the look: brush strokes per element, soft painted edge on people and bent earth, color pooling where shapes meet, painted sky
- `scripts/paint_world.gd` – the living world's clock (the mist slows it to half speed), mist level, wind, and the pooling pass on the camera
- `scripts/grass.gd` – grass tufts that ripple in the wind
- `models/hero.glb` – the hero's rigged model, from the Blender work (proposal look)
- `scripts/hero_model.gd` – loads the hero model, turns the existing animations into bone poses, swings the scarf bones, applies the toon look
- `scripts/character_model.gd` – the jointed placeholder body (the friend and the woman, and the hero's fallback)
- `scripts/scarf.gd` – the placeholder's scarf, simulated cloth
- `scripts/valley.gd` – the home valley around the village: loads the terrain, the stream beyond town, forests, landmarks, the city on its hill, the edge of the walkable area
- `scripts/painted_terrain.gdshader` – the valley's painted ground (Terrain3D shader)
- `scenes/valley_terrain.tscn`, `terrain/valley/` – the Terrain3D node and its sculpted land
- `tools/valley/` – the scripts that made the valley's first shape
- `addons/terrain_3d/` – the Terrain3D add-on (Mac, Windows and Linux builds)

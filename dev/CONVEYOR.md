# Conveyor rework (next)

His correction, 20:33: the squad does not travel. The camera is fixed, the road scrolls
toward the camera, the horde and the gates travel toward the camera. It reads as an
endless runner, not a squad moving down a course. It is also too slow.

## Model

One scalar per object: `d`, metres ahead of the squad (squad sits at d = 0, camera at
d = -CAM_BACK). Every frame `d -= (SCROLL + own_speed) * dt`.

- Squad: fixed at d = 0, lateral `lat` only. Camera fixed at d = -CAM_BACK, height CAM_H,
  no travel, no swing from track curvature.
- Road: tiles of TILE m along the road. Each tile has a `d`; it moves down and wraps to the
  back when `d < -CAM_BACK - 10`. Lateral shape comes from a sway function of the tile's
  absolute travelled distance: `x = SWAY_A * sin(SWAY_K * (travel + d))`, so a bend arrives
  at the camera and passes through it. Elevation stays flat; the void and the sky carry depth.

NO 360 LOOP (main, 20:34). With a fixed camera a loop doubling back reads as a mistake.
Use gentle S-curves and long sweeps only: the road bends away, disappears behind its own
kerb, and the next section swings back into view. `track.gd`'s loop segment is dropped from
the run; the turtle stays for previewing the lateral offset curve.

Two ways this breaks, both called out by main:
1. The curve must travel. Lateral offset is a function of `travel + d`, so the bend arrives
   and passes the camera. A far section that only slides sideways reads as a wiggle.
2. Gates and enemies take their yaw from the road tangent at their own `d`, recomputed every
   frame, so they stay square to the road as the bend comes at them. A gate with a fixed
   rotation looks pasted on.
- Horde: `d` per enemy, closes at SCROLL + WALK. Front line stops at d = 3.5.
- Gates: `d` per gate, closes at SCROLL. Passing the squad at d = 0 applies the lane.
- Boss: `d` from the level length, closes at SCROLL - 1.

## Speeds (target, roughly 1.6x current)

SCROLL 7.6 (was 4.6), WALK 2.0 (was 1.4), gate spacing 30 m (was 44), gate first at 40 m.

## Bullets

Tracers thicker (0.09 -> 0.22 radius), travel time 0.06 s instead of 0.13, a muzzle flash on
the firing soldier every volley, and an impact flash sized to the hit enemy. Bullets must
read as rounds leaving the barrel, not lines appearing.

## What carries over unchanged

Squad formation, gate lane logic, upgrades, coins, HUD, boss bar, win/lose, and the path
turtle in track.gd (still used to lay out tile lateral offsets and to preview the level).

## Two tracks (settled by his own words on input, 20:37)

His words: "I move right and left only, right and left, on the right track and the left track."

- Two parallel decks side by side, each its own road with its own kerbs, separated by a gap
  over the void. The squad sits on one deck and snaps to the other.
- Input is a horizontal drag (or tap on the other deck). It is a LANE SWITCH that snaps,
  with a short tween (~0.12 s) and a small lean, not a continuous free slide. No forward or
  backward control exists at all.
- Gates belong to a deck: a gate spans one deck, so the choice is which deck to be on when
  it arrives. Keep the gate lane logic data-driven so it can become one wide gate spanning
  both decks again if he changes his mind.
- Both decks follow the same lateral sway curve, offset by the deck separation, so the pair
  bends together and the far deck is visible bending away.
- Still NOT building: the barricade that blocks one deck with a health bar, the statues and
  the allied turrets. Those wait for his confirmation.

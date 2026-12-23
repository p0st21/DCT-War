# DCT War

Weapons for DataCenter Tycoon, built with [DCT ModKit](https://github.com/MajinBarx/DCTModKit).

> **In development.** Drawing, firing and the reaction of staff were checked in the game (1.0.2b, ModKit 0.9.0) with version 0.1.0.
> Machine damage was checked with 0.2.1: large transformers shot with weapons were repaired by service bots, and a broken cryo plant
> was repaired by hand. The weapon station, the hands and aiming (0.3.0) work too. Breaking substations and micro
> reactors is still to be checked.

## What it does

Build a **weapon station** ($5,000), look at it and press **E** to buy and equip weapons and ammo with company money.
What you own is stored with your save. The weapons have moving parts, and animations for drawing, firing and reloading. The hands have the colour of your avatar.

| Weapon | Price | Level | |
|---|---|---|---|
| Service wrench | $500 | 1 | Short reach, no ammo |
| Pistol | $2,500 | 1 | One shot per click, 12 rounds |
| Rifle | $25,000 | 4 | Automatic, 30 rounds |
| EMP zapper | $60,000 | 6 | Knocks a machine out for 10 seconds, no lasting damage |
| Rocket launcher | $250,000 | 8 | 4 m blast, one round at a time |

Machines break after enough damage and are repaired the normal way, by you or a service bot. This works on large transformers,
substations, micro reactors and cryo plants. Smaller generators and cooling units take no damage yet. Damage fades when you stop
shooting. Only transformers and cryo plants have been tested in the game so far. A broken machine stops working, so think before you shoot at your power supply: "damage to machines" can be switched off.

## Requirements

- DataCenter Tycoon (Windows, Steam)
- UE4SS 4.0.0 and DCT ModKit **0.8.9** or newer

## Install

1. Download `DCTWar-v….zip` from [Releases](https://github.com/p0st21/DCT-War/releases).
2. Drop the ZIP into the launcher's window, or unpack it so that `DCTMods/DCTWar/mod.json` is in the game folder.
3. Restart the game.

**Back up your saves first.** If you remove the mod, the weapon stations you built are gone from your save.

## Keys

| Key | Action |
|---|---|
| E | Armory, at a weapon station |
| H | Draw or put away the weapon |
| Left mouse | Fire |
| Right mouse (hold) | Aim down the sight: zooms in, shots spread less |
| R | Reload |
| X | Next weapon |

The setting "armory key" (off by default) also opens the armory with F5, anywhere.

Weapons don't fire while a menu is open, while you build, sit or carry a cable.

## Settings

Keys, armory key, damage to machines, staff reactions, damage factor, free weapons and volume: in the launcher or in `config.json`.

## Co-op

Single player and host only. Guests can't use weapons, and other players don't see yours.

## Development

The models are built in Blender by `tools/blender/build.py`. The animations are keyframes in `DCTWar/anims.lua`;
`node tools/preview.mjs out.json` and `tools/blender/animate.py` put them on the models in Blender. `npm install` in `tools/`, then `node tools/test.mjs`, runs the tests without the
game (needs the ModKit clone in `DCTModKit/`).

## License

MIT, see [LICENSE](LICENSE).

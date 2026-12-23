# DCT War

Weapons for DataCenter Tycoon, built with [DCT ModKit](https://github.com/MajinBarx/DCTModKit).

> **In development.** The mod loads and its tests pass in the game (1.0.2b, ModKit 0.9.0), and the reaction of staff was checked
> there. Drawing and firing the weapons is not confirmed yet, and damage to machines is switched off in the code until it is.

## What it does

Buy weapons and ammo in the armory with company money. What you own is stored with your save.

| Weapon | Price | Level | |
|---|---|---|---|
| Service wrench | $500 | 1 | Short reach, no ammo |
| Pistol | $2,500 | 1 | One shot per click, 12 rounds |
| Rifle | $25,000 | 4 | Automatic, 30 rounds |
| EMP zapper | $60,000 | 6 | Planned: knocks a machine out for 10 seconds |
| Rocket launcher | $250,000 | 8 | 4 m blast, one round at a time |

## Requirements

- DataCenter Tycoon (Windows, Steam)
- UE4SS 4.0.0 and DCT ModKit **0.8.9** or newer

## Install

Copy the `DCTWar` folder into `DCTMods` in the game folder, or run `deploy.ps1`. Then restart the game.
**Back up your saves first.**

## Keys

| Key | Action |
|---|---|
| F5 | Armory |
| H | Draw or put away the weapon |
| Left mouse | Fire |
| R | Reload |
| X | Next weapon |

Weapons don't fire while a menu is open, while you build, sit or carry a cable.

## Settings

Keys, damage to machines, staff reactions, damage factor, free weapons and volume: in the launcher or in `config.json`.

## Co-op

Single player and host only. Guests can't use weapons, and other players don't see yours.

## Development

`node tools/make_models.mjs` writes the models. `npm install` in `tools/`, then `node tools/test.mjs`, runs the tests without the
game (needs the ModKit clone in `DCTModKit/`).

## License

MIT, see [LICENSE](LICENSE).

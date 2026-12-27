# The working repository (22 December 2026)

**gj94/Train-Game-Work** (private) is where both PCs exchange work from now on. It starts at
R126 with no earlier history. `gj94/Train-Game-Backup` (81 GB, near GitHub's size quota) keeps
the full history up to then and gets no more pushes.

## Setting up a PC

```powershell
git clone https://github.com/gj94/Train-Game-Work.git train-game
```
```powershell
node tools/day-release.mjs fetch
```

The clone is about 4 GB; the second command (run in the clone, needs `gh` signed in) brings the
prepared day's recorded states, about 0.5 GB, and checks them. Then as `README.md`: build the native
core (`tools\native\railcore\build.bat`), import the project once, run the tests.

A PC that already has the old checkout keeps its untracked files (`.local`, downloaded map data,
`.godot`) and makes a fresh clone beside it; copy across what is wanted. Do not merge a branch of
the old history into the new one: take its changes as a patch
(`git diff <R126 e6530ab76>..<branch> | git apply -3` in the new clone).

## What is not in it

- **The day's recorded states** (`data/timetables/round_the_clock/**/*.bin`): a release
  (`day-r126`, ...). `day-release.json` beside them, in git, names the release that belongs to the
  commit. After a re-make: `node tools/day-release.mjs pack day-<name>`, `publish`, commit the
  note. Old day releases can be deleted at any time; they are not history.
- **Old evidence** (`art/performance`, but for the six folders the build puts beside its guides)
  and the candidate days of 1-3 December: in the backup's history only.

## Branches

- `main`: the shipped game. The main PC merges into it.
- `next/<topic>`: work in progress, by either PC. Each PC pushes only its own.
- `integrate/new-lines`: the Dindigul and Pollachi lines merged onto R126, being brought into the
  game's map (main PC). It takes the place of `next/extension`.

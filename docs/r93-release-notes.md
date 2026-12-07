# R93 release notes (2 December 2026)

**This is the build to play.** R92 with one fix: quitting no longer hangs. Everything in
R92 (the 1 FPS at Thiruvananthapuram Central fixed, sound only near you, cheaper sound) is
here unchanged; **R91 and R92 saves load**.

## Quitting no longer hangs

R92 sometimes stayed open after you quit (3 times in 4 in testing): if a piece of
scenery was still being built at that moment, the builder waited for the renderer and the
game waited for the builder. The game now keeps the renderer answering until the builder
has finished, then closes (4 of 4 clean in testing, 8 to 10 s after quitting).

## What to test

1. **Quit the game** a few times, from a journey and from Home: it closes by itself.
2. Everything in `r92-release-notes.md`: your L022 wait at Thiruvananthapuram Central,
   sound on the platform, your own cab, an R91 save.

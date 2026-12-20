# Decisions

Each entry records one design decision: what was decided, why, and what it ruled out. Add new entries at the top.

## 2026-12-20: The yank and paste flashes fade out

A flash holds its solid band for 100 ms, then fades out over 120 ms. The fade takes three 40 ms steps, each about half the last: 20%, 11%, then 5% of the flash's hue mixed into the editor background, `bg1`. A static 150 ms flash was the alternative. It ends in a hard cut, so the highlight blinks off where the fade lets it recede. The fade changes only color and moves nothing on screen, so it isn't motion in the reduced-motion sense.

The fade's band drops the flash's foreground, so the code's syntax colors show on it. At 20%, every syntax color holds at least 3.4:1 on both flashes in both themes, over the brief's 3:1 floor for text on a band. The solid flash draws its text in `bg1`, so fading its band while keeping that text would drop the text under the floor partway through.

The fade is the UI's only animation. An action as frequent as a yank rarely earns one, but the fade is short, never blocks a key, and a second yank restarts it solid.

## 2026-12-14: A float replaces `'inccommand'`'s split for `:s`

The lines a `:s` changes show in a float of their own, and `'inccommand'` drops to `nosplit`. Neovim draws the split as a plain buffer with no hook to color it, so it can't show syntax colors. It also marks only the new text, so the text a substitute removes never shows. Restyling the split was the alternative, and those two gaps ruled it out.

A match previewed before its replacement is typed takes `fg1` on the search band rather than its syntax color. Comment text on `sel1` holds only 2.1:1 in dark mode, under the 3:1 band floor. Ordinary `/` search highlighting keeps syntax colors on `sel1`; only this preview's lone matches override them.

## 2026-11-10: A Go construct folded onto one line takes no band

A Go construct folded onto one line draws on the editor's background, marked only by the gutter's chevron and a second chevron after the code. A Go file can hold dozens of these folds, one per `if err != nil`, so the `bg2` band every other closed fold takes would stripe the file and pull attention from the code. The band was the alternative. It is what GoLand draws behind a folded region, and it keeps `bg2` meaning "closed fold" everywhere, but it reads louder than the code it holds.

The chevron takes the fold bar's text color, which holds at least 4.5:1 on `bg1` and on the cursor line in both themes.

## 2026-10-29: The live grep puts its state and keys on the borders

The live grep's filters, sort, and ignored toggle show in the list's footer, and its keys show as a keybar on the preview's bottom border. Three variants were mocked up. A put everything on the borders, B added a state row above the results, and C added a filter panel under the preview. A keeps the UI quiet and costs no rows. B spent a row whenever any state was set, and C shortened the preview.

## 2026-10-27: Light-mode strings use `#007d77`

Strings in light mode take a teal tuned to 4.59:1 on `bg1`. They already used a teal override, `#108881`, in place of Alucard's orchid yellow, but it measured 3.97:1, under the 4.5:1 text floor. This decision only darkens it.

The teal keeps the strings' existing hue, darkened in OKLCH to the contrast the other Alucard accents hold, about 4.58:1. The gold `#715c0a` was the alternative. It held higher contrast and would have returned strings to Dracula Pro's yellow role, but it changed how every light-mode file looks.

## 2026-10-27: Light-mode overrides stay in highlights.lua

The three light-mode overrides stay in `lua/config/highlights.lua`, recorded in `exceptions.md`. Moving them into the dotfiles' `palette.toml` would have let other tools use them, but it would also stop the shared palette from being a copy of Alucard.

## 2026-10-27: design/ records the config as it stood

The direction started from what the config already did, so `design/` records those choices rather than redesigning them. The only change at setup was the light-mode string color.

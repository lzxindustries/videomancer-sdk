# Program Categories

Videomancer programs are tagged with 18 categories, grouped into six
families of three. Every program's TOML configuration **must** set
`categories` to an array of one to eight values from the list below.

The **first** value is the program's primary tag: the one a browser files
the program under. Any further values are secondary tags for search; use at
most two. A program's type (*processing* or *synthesis*) is declared
separately in `program_type`, so no tag says processing or synthesis.

## Category List

| Family | Category | Description |
|--------|----------|-------------|
| Correct | Utility | Test signals, scopes, pass-through and transparent correction: proc amp, white balance, mastering |
| Correct | Color | Hue, saturation and tone remapping: hue spin, false colour, posterize, duotone, bit-depth crush, tone curves, wavefolding |
| Correct | Mix | Keys, mattes, masks, windows, wipes and blends that cut or combine regions of the picture |
| Degrade | Analog | Broadcast and tape faults: RF interference, VHS head-switch, sync loss, composite chroma bleed, scrambling |
| Degrade | Glitch | Digital corruption: bit logic and rotation, RAM bends, pixel sorting, datamosh |
| Degrade | Mosaic | The picture rebuilt from cells: decimation, block averaging, triangles, posterized tiles |
| Transform | Warp | Continuous displacement: sine and noise warps, per-scanline waves, luma-depth and gravity lenses |
| Transform | Mirror | Mirrors, folds, kaleidoscopes, split panes and perspective planes |
| Transform | Time | Feedback, delay, trails, freeze, slit-scan and rolling shutter: anything built from earlier frames or lines |
| Stylize | Edges | Edge detection redrawn as line, neon, contour or derivative signals |
| Stylize | Print | Halftone, engraving, line screens, stipple, mezzotint, newsprint and typesetting |
| Stylize | Material | The picture rebuilt as a physical material or object: paint, stone, gold, lace, candy, dice, flip-discs |
| Emulate | Computer | Home-computer and console display modes, retro palettes, character sets and on-screen text |
| Emulate | Camera | Film stocks, darkroom processes, lenses, bloom, thermal and consumer-camera looks |
| Emulate | Arcade | Playable games, demoscene effects and screensavers |
| Generate | Scene | Rendered worlds and simulations: weather, fire, surf, landscapes, rooms, objects, swarms |
| Generate | Pattern | Abstract generated patterns: oscillators, ramps, noise, fractals, attractors, tilings, reaction-diffusion |
| Generate | Op-Art | Moire, interference rings, checkerboards and optical illusions |

## Choosing the Primary Tag

Pick the tag for what a viewer notices first in the output, in this order:

1. If the program recreates a named machine or medium, use that: a
   home-computer or console mode is Computer, a game or demo is Arcade, a
   film stock or camera is Camera, a printing process is Print.
2. If it generates the picture, use Scene for objects and worlds, Pattern
   for abstract fields, Op-Art for illusions.
3. Otherwise, use the main operation on the input: Color, Mix, Analog,
   Glitch, Mosaic, Warp, Mirror, Time, Edges or Material. Utility is only
   for programs meant to leave the picture correct.

Add a secondary tag only for a feature a user would search for, and not one
that restates the primary tag. Example: Faultplane is
`categories = ["Mirror", "Glitch", "Time"]`.

## Deprecated Categories

The 37-category list used before December 2026 is replaced by the list
above. Ten of its names are kept (Camera, Color, Computer, Edges, Glitch,
Material, Mirror, Pattern, Print, Warp), some with a wider meaning. The 27
names below are still accepted by the schema so that existing programs keep
validating, but the validator warns about them and the TOML editor no
longer offers them. They will be removed in the next major schema version.

| Deprecated | Use instead |
|------------|-------------|
| Analysis | Utility (scopes, test signals) or Camera (thermal imaging) |
| Craft | Material |
| Curve | Pattern |
| Demo | Arcade |
| Fairlight | The tag for what the program does |
| Film | Camera |
| Fractal | Pattern |
| Game | Arcade |
| Grid | Mosaic (cells) or Pattern (generated grids) |
| Illusion | Op-Art |
| Mask | Mix |
| NewTek | Mix |
| Noise | Pattern |
| Optics | Camera (lenses, bloom) or Op-Art (interference) |
| Organic | Scene (simulations) or Pattern (textures) |
| Pixel | Mosaic |
| Quantel | Mix |
| Render | Scene (objects, worlds) or Pattern (abstract fields) |
| Screen | Arcade |
| Shape | Scene |
| Signal | Analog |
| Temporal | Time |
| Text | Computer |
| Transition | Mix |
| Tube | Analog (CRT faults) or Time (phosphor persistence, feedback) |
| Vision | Mix |
| Weather | Scene |

## Adding a New Category

A new category is worth adding only when at least eight released programs
would take it as their primary tag.

1. Add the category to the Category List above, in its family.
2. Add the name to the `items.enum` list in
   `docs/schemas/vmprog_program_config_schema_v1_0.json`.
3. Rebuild the TOML editor: replace the `SCHEMA` constant in
   `tools/toml-editor/toml-editor.html` with the schema file's contents.

## Machine-Readable Lists

The schema's `items.enum` lists every accepted name, current and deprecated.
Its `x-deprecated` list names the deprecated ones. Tools that offer a choice
of categories should show `items.enum` minus `x-deprecated`.

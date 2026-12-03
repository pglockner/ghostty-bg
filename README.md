# ghostty-bg

[![test](https://github.com/pglockner/ghostty-bg/actions/workflows/test.yml/badge.svg)](https://github.com/pglockner/ghostty-bg/actions/workflows/test.yml)

Gradients, animated scenes and images as backgrounds for
[Ghostty](https://ghostty.org), switched from the command line or an fzf
picker with live color previews, while keeping your text readable.

![Jellyfish rising behind a terminal listing](docs/jellyfish.png)

- **41 gradients**, from deep (`orchid`, `velvet`, `coals`) to vivid
  (`wildfire`, `lagoon`, `prism`), as a smooth linear ramp or soft, cloudy
  plasma (`-t plasma`), still or animated with `-a` (drifting plasma on any
  gradient, and slowly fading into its partner and back for six pairs)
- **Four animated scenes:** `jellyfish`, sea nettles drifting up through
  deep water; `matrix`, slow, muted falling code, softly glowing, in three
  planes of depth; `hearth`, for winter, a fire crackling in a brick
  fireplace as played off a worn videotape, an homage to the fireplace
  videos that kept the yule log burning on TV; and, for light themes,
  `lake`, tiny boats crossing a calm lake at golden hour, seen from above
- **Your own images**, copied in from any format ImageMagick reads
- **A picker** (`ghostty-bg -p`) with color swatches and a preview of each
  gradient over your theme; ctrl-t tries one without leaving it
- **Readable text:** each gradient's bright end sits in the bottom-right
  corner, where text rarely goes; when a gradient washes out the theme's dim
  text colors, they are strengthened just enough, keeping their hue; and a
  gradient pushed past the opacity where text stays readable says so
- **Faint text that stays legible:** shell hints and dimmed labels are made
  just opaque enough to read over any gradient
- **Light themes too:** text colors darken instead of lighten, and deep
  gradients start gentler, so pale ones like `forest`, `glacier` and
  `orchard` look great over a light background
- **Automatic reload** with Ghostty 1.3 or later
- **PNG export** of any gradient, for apps that take a background image
- **macOS and Linux**

![The picker, previewing velvet](docs/picker.png)

![The matrix scene behind ghostty-bg's help](docs/matrix.png)

![Boats crossing the lake scene behind a README, on a light theme](docs/lake.png)

![The hearth scene, a videotaped fire, behind a git log](docs/hearth.png)

## Install

Needs Ghostty, 1.3 or later for gradients and scenes (images work from
1.2), and bash (3.2 or later, so macOS's own works). fzf 0.63 or later is
needed for the picker, and ImageMagick for importing images and `--png`;
everything else works without them.

```sh
git clone https://github.com/pglockner/ghostty-bg.git ~/projects/ghostty-bg
~/projects/ghostty-bg/scripts/install.sh
```

The script installs fzf and ImageMagick if they're missing, with Homebrew,
pacman, apt, dnf, zypper or apk, whichever it finds, and says so if that fzf
is too old for the picker; links `ghostty-bg` into `~/.local/bin`; and checks
Ghostty's config for the line below. It's safe to run again.

Then add this line to Ghostty's config file (cmd-, opens it on macOS,
ctrl-, on Linux); the `?` lets Ghostty start before the file exists:

```
config-file = ?~/.config/ghostty-bg/ghostty-bg.conf
```

## Use

| Command | Does |
|---|---|
| `ghostty-bg` | list the backgrounds, the active one starred |
| `ghostty-bg -p` | pick one in fzf, then set its opacity and animation |
| `ghostty-bg orchid` | switch to a gradient, scene or image by name |
| `ghostty-bg -o 0.4 wildfire` | switch, at an opacity remembered for next time |
| `ghostty-bg -t plasma orchid` | switch to a static, cloudy plasma gradient |
| `ghostty-bg -a reef` | switch to a gradient that slowly fades into its partner (`tropic`) and back |
| `ghostty-bg -t plasma -a reef` | animated plasma fading between `reef` and `tropic` (or drifting on any single gradient) |
| `ghostty-bg ~/Pictures/sky.jpg` | copy an image in and switch to it |
| `ghostty-bg -r` / `-R` | back to the starting opacity, for one or every background |
| `ghostty-bg -n` | no background: Ghostty as it is on its own |
| `ghostty-bg --png [-t plasma] dusk` | save a gradient as a 3840x2160 PNG in `~/Pictures/ghostty-bg/` |

`ghostty-bg -h` has the details.

![orchid behind a listing and a git log](docs/orchid.png)

## How it works

Gradients and scenes are Ghostty
[custom shaders](https://ghostty.org/docs/config/reference#custom-shader).
Ghostty hands a shader the finished screen, so ghostty-bg's shaders tint
only the pixels close to the theme's background color and leave text alone.
Each switch rewrites `~/.config/ghostty-bg/ghostty-bg.conf`, which names the
shader or image, and signals Ghostty to reload.

Where Ghostty blends linearly, as it does by default everywhere but macOS
(its `alpha-blending` setting), it hands a shader the screen in linear
light but its colors, `iBackgroundColor` among them, as stored. The
shaders turn the screen back to stored colors before comparing and
blending, and their result back to linear light, so they work the same on
Linux as on macOS. ghostty-bg reads `alpha-blending` when it writes a
shader; switch again after changing it.

Over a bright gradient that isn't enough to keep dim text readable, so
ghostty-bg also writes lighter versions of the theme's dim palette colors
into that file, worked out from the gradient's colors and opacity. Deep
gradients leave the palette as it is. On a light theme it is the other way
round: every gradient darkens the background, so text colors get darker to
match, the most for deep gradients. Faint text, which Ghostty draws
half-transparent, is made more opaque the same way when a gradient needs
it.

![wildfire, with the theme's dim colors lifted](docs/wildfire.png)

With `-t plasma`, the gradient's colors are distributed across a soft,
cloudy domain-warped fBm field instead of a straight diagonal ramp, blending
directly from color to color without dark bands or seams. It is static by
default; adding `-a` gently drifts the plasma on any gradient, and for paired
gradients fades between both palettes over the same cloud field.

With `-a`, the shader holds both gradients of a pair and fades from one
to the other: each shows for 30 seconds, then eases into the other over 15,
the pair tinted together at the one opacity, and the text fitted to both.
The pairs (`reef`/`tropic`, `orchid`/`abyss`, `velvet`/`coals`,
`moss`/`fjord`, `sunset`/`midnight`, `fuchsia`/`harbor`, listed in `FADES`)
are close enough in hue that their blend stays rich instead of going grey
halfway.

State lives in `~/.config/ghostty-bg/` (under `$XDG_CONFIG_HOME` if set):
the config Ghostty includes, `shaders/`, the remembered `opacity` per
background, and `backgrounds/`, your images. Point `GHOSTTY_BG_IMAGES` at
another folder, or make `backgrounds/` a link to one, to keep images
elsewhere or sync them between machines.

## Add a scene

A scene is a GLSL file in `scenes/` that defines `mainImage`, the way
[Shadertoy](https://www.shadertoy.com) shaders do. ghostty-bg puts
`const float STRENGTH` (the opacity), `const bool Y_DOWN`, `const bool
LINEAR` (whether the screen comes in linear light), and `screen_at` and
`to_screen`, which allow for it, in front of it. Read the screen with
`screen_at(uv)` rather than `texture(iChannel0, uv)`, hand the color back
through `to_screen`, and use `STRENGTH` and `iBackgroundColor` to tint only
the background, as `scenes/matrix.glsl` does. Ghostty's `fragCoord.y` runs
down the screen on macOS (Metal) and up it on Linux (OpenGL), so the scenes
take their own sense of up from `Y_DOWN` rather than from `fragCoord`. A
line `// ghostty-bg starts this scene at opacity N.` starts it somewhere
other than 0.25, as `scenes/lake.glsl` does. `scripts/test.sh` lints
ghostty-bg, runs it against a throwaway config folder, and compiles the
shaders if `glslangValidator` is installed.

## Credits

- Most gradients are WezTerm's presets: the
  [colorgrad](https://github.com/mazznoer/colorgrad-rs) crate's ports of
  [d3-scale-chromatic](https://github.com/d3/d3-scale-chromatic)'s schemes,
  sampled, trimmed and renamed here. They include ColorBrewer's palettes:
  this product includes color specifications and designs developed by
  Cynthia Brewer (http://colorbrewer.org/). The viridis family comes from
  matplotlib.
- The scenes' noise uses Dave Hoskins'
  [hash without sine](https://www.shadertoy.com/view/4djSRW), Copyright (c)
  2014 David Hoskins, MIT License.
- `jellyfish` was inspired by Aleksandar Rodic's
  [WebGL jellyfish](https://akirodic.com/p/jellyfish/).

## License

MIT; see [LICENSE](LICENSE).

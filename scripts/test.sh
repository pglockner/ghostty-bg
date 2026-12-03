#!/usr/bin/env bash
# Checks ghostty-bg: lints it (bash -n, then shellcheck if installed), then
# runs it with its state in a throwaway folder and checks what it writes:
# its config, the shader, the remembered opacities and exported images.
# Ghostty is left alone: its config doesn't include the throwaway one, so
# ghostty-bg doesn't signal it. The picker (-p) is interactive and not
# covered, beyond its preview pane. Needs ImageMagick; compiles the shaders
# too if glslangValidator is installed, and checks faint-opacity if Ghostty
# is. Exits non-zero if any check fails.
set -euo pipefail
cd "$(dirname "$0")/.."

bash -n bin/ghostty-bg scripts/test.sh
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -S warning bin/ghostty-bg scripts/test.sh
else
    echo "skip  shellcheck (not installed)"
fi

# A template with X's works with both macOS's and GNU's mktemp.
work="$(mktemp -d "${TMPDIR:-/tmp}/test-ghostty-bg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
export HOME="$work/home"   # --png saves under ~/Pictures
export XDG_CONFIG_HOME="$work/config"
state="$XDG_CONFIG_HOME/ghostty-bg"
conf="$state/ghostty-bg.conf"
shaders="$state/shaders"
opacities="$state/opacity"
# The theme the text-color checks read: a dark one, and with light, a light
# one. Copies of both are in scripts/themes/, so the checks don't need
# Ghostty itself.
export GHOSTTY_BG_THEME_NAME='Fish Tank'
mkdir -p "$HOME" "$state/backgrounds" "$XDG_CONFIG_HOME/ghostty"
cp -R scripts/themes "$XDG_CONFIG_HOME/ghostty/themes"

im() { if command -v magick >/dev/null 2>&1; then magick "$@"; else convert "$@"; fi; }
im -size 64x40 gradient:navy-teal "$state/backgrounds/sample.jpg"

bg() { bin/ghostty-bg "$@"; }
has() { grep -q -- "$2" "$1"; }   # FILE PATTERN
lacks() { ! grep -q -- "$2" "$1"; }
fails() { ! "$@"; }
says() { bg "$1" | grep -q -- "$2"; }   # NAME TEXT: switching to NAME prints TEXT
previews() { bg --preview "$1" | grep -- "$2" >/dev/null; }   # NAME TEXT (grep -q would cut the pipe short)
warns() { bg "$@" | grep -q 'readable up to'; }   # ARGS: switching warns it's too strong
light() { GHOSTTY_BG_THEME_NAME='Atom One Light' "$@"; }   # COMMAND...: run it over a light theme
pair() { GHOSTTY_BG_THEME_NAME='light:Atom One Light,dark:Fish Tank' "$@"; }   # COMMAND...: over one that follows the appearance
empty() { [ -z "$(ls -A "$1")" ]; }   # DIR
bg_stars() { bg | grep -q '^\*'; }   # the listing stars a background
pixel() { im "$1" -format "%[hex:p{$2}]" info:; }   # FILE X,Y
# awk functions for the color checks. Colors are "#rrggbb": ch(c, i) is
# the channel starting at i (2, 4 or 6), lum(c) the luminance in linear
# light, as the readability math measures it.
COLOR_AWK='
    function hx(c, i) { return index("0123456789abcdef", tolower(substr(c, i, 1))) - 1 }
    function ch(c, i) { return hx(c, i) * 16 + hx(c, i + 1) }
    function lin(c, i) { v = ch(c, i) / 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ^ 2.4 }
    function lum(c) { return 0.2126 * lin(c, 2) + 0.7152 * lin(c, 4) + 0.0722 * lin(c, 6) }
'
# Palette 4 (blue) in the config is lighter than the theme's #525fb8 and
# still has more blue in it than red or green.
blue_still_blue() {
    sed -n 's/^palette = 4=//p' "$conf" | awk "$COLOR_AWK"'{
        exit !(ch($1, 6) > ch($1, 2) && ch($1, 6) > ch($1, 4) && lum($1) > lum("#525fb8")) }'
}
# Palette 3 (yellow) in the config is darker than the light theme's #d2b67c.
yellow_darkened() {
    sed -n 's/^palette = 3=//p' "$conf" | awk "$COLOR_AWK"'{ exit !(lum($1) < lum("#d2b67c")) }'
}

# Every preset in bin/ghostty-bg is angled 135 (top left to bottom right)
# and its last color is at least as bright as its first.
bright_corner() {
    sed -n "/^PRESETS='/,/'\$/p" bin/ghostty-bg | sed "s/^PRESETS='//; s/'\$//" | awk "$COLOR_AWK"'
        { m = 0; for (i = 3; i <= NF; i++) if ($i ~ /^#/) c[++m] = $i
          if ($2 != 135 || lum(c[m]) < lum(c[1])) { print "wrong way round: " $1; bad = 1 } }
        END { exit bad }'
}

# The shader with a stand-in for the header Ghostty puts in front of it.
compiles() {
    {
        printf '%s\n' '#version 430 core' \
            'layout(binding = 1, std140) uniform Globals { vec3 iResolution; float iTime; vec3 iBackgroundColor; };' \
            'layout(binding = 0) uniform sampler2D iChannel0;' 'layout(location = 0) out vec4 _fragColor;' \
            'void mainImage(out vec4 fragColor, in vec2 fragCoord);' \
            'void main() { mainImage(_fragColor, gl_FragCoord.xy); }'
        cat "$shaders"/*.glsl
    } >"$work/check.frag"
    glslangValidator -G "$work/check.frag" -o /dev/null
}

# Which way fragCoord's y runs on this machine: down under Metal, up under OpenGL.
if [ "$(uname)" = Darwin ]; then ydown=true; else ydown=false; fi
# Whether Ghostty hands shaders the screen in linear light, at its default
# alpha-blending: native on macOS, linear-corrected elsewhere.
if [ "$(uname)" = Darwin ]; then linear=false; else linear=true; fi

failed=0
# check DESCRIPTION COMMAND...: run COMMAND quietly and report whether it held.
check() {
    local what=$1
    shift
    if "$@" >/dev/null 2>&1; then
        echo "ok    $what"
    else
        echo "FAIL  $what"
        failed=$((failed + 1))
    fi
}
glsl() {
    if command -v glslangValidator >/dev/null 2>&1; then check "$1" compiles; else echo "skip  $1 (no glslangValidator)"; fi
}

check "a config Ghostty doesn't include says how to add it" says ember "doesn't include"
check "every gradient runs to its brighter end at the bottom right" bright_corner

bg orchid >/dev/null
check "a gradient starts at its preset's opacity" test -e "$shaders/orchid-0.7.glsl"
check "a gradient is told which way y runs here" has "$shaders/orchid-0.7.glsl" "^const bool Y_DOWN = $ydown;"
check "a gradient is told whether the screen is in linear light" has "$shaders/orchid-0.7.glsl" "^const bool LINEAR = $linear;"
glsl "a still gradient compiles"
# Ghostty reads the throwaway config folder's alpha-blending, except on
# macOS, where it always reads the user's own.
if command -v ghostty >/dev/null 2>&1 && [ "$(uname)" != Darwin ]; then
    echo 'alpha-blending = native' >"$XDG_CONFIG_HOME/ghostty/config"
    bg velvet >/dev/null
    check "native alpha-blending leaves the screen as stored" has "$shaders/velvet-0.7.glsl" '^const bool LINEAR = false;'
    rm "$XDG_CONFIG_HOME/ghostty/config"
else
    echo "skip  alpha-blending from Ghostty's config (no Ghostty, or macOS)"
fi
check "a still gradient isn't animated" has "$conf" '^custom-shader-animation = false$'

bg -a reef >/dev/null
check "a five-color preset gives a five-color shader" has "$shaders/reef-0.3-animated.glsl" '^    const int N = 5;$'
check "-a fades a gradient into its partner" has "$shaders/reef-0.3-animated.glsl" 'mix(gradient_reef(p), gradient_tropic(p), fade())'
check "a fading gradient is animated" has "$conf" '^custom-shader-animation = true$'
glsl "a fading shader compiles"
check "-a on a gradient with no partner fails" fails bg -a thermal
check "the listing shows a gradient's partner" bash -c 'bin/ghostty-bg | grep -q "^  orchid .*fades with abyss$"'

bg -t plasma orchid >/dev/null
check "-t plasma writes a distinct plasma shader" test -e "$shaders/orchid-0.7-plasma.glsl"
check "a still plasma gradient isn't animated" has "$conf" '^custom-shader-animation = false$'
check "a still plasma shader freezes time at 0" has "$shaders/orchid-0.7-plasma.glsl" 'plasma(q, 0\.0)'
glsl "a still plasma shader compiles"
bg -t linear orchid >/dev/null
check "-t linear writes the linear shader" test -e "$shaders/orchid-0.7.glsl"
bg --type=plasma -a reef >/dev/null
check "-t plasma -a writes an animated plasma shader" test -e "$shaders/reef-0.3-plasma-animated.glsl"
check "an animated paired plasma fades both palettes over one field" has "$shaders/reef-0.3-plasma-animated.glsl" 'mix(palette_reef(pt), palette_tropic(pt), fade())'
check "an animated plasma gradient is animated" has "$conf" '^custom-shader-animation = true$'
check "an animated plasma shader advances with iTime" has "$shaders/reef-0.3-plasma-animated.glsl" 'plasma(q, iTime)'
glsl "an animated paired plasma shader compiles"
bg -o 0.4 >/dev/null
check "changing only the opacity keeps plasma and animation" test -e "$shaders/reef-0.4-plasma-animated.glsl"
bg -t linear >/dev/null
check "switching active paired plasma to linear keeps animation" test -e "$shaders/reef-0.4-animated.glsl"
bg -r reef >/dev/null
bg -t plasma -a thermal >/dev/null
check "-t plasma -a works on an unpaired gradient" test -e "$shaders/thermal-0.3-plasma-animated.glsl"
glsl "an animated unpaired plasma shader compiles"
bg -t linear >/dev/null
check "switching active unpaired animated plasma to linear drops animation" test -e "$shaders/thermal-0.3.glsl"
bg -t plasma orchid >/dev/null
bg -o 0.5 >/dev/null
check "changing only the opacity keeps still plasma" test -e "$shaders/orchid-0.5-plasma.glsl"
bg -r >/dev/null
check "-r keeps still plasma while resetting opacity" test -e "$shaders/orchid-0.7-plasma.glsl"
check "an unknown gradient type fails" fails bg -t swirl orchid
check "-t on a scene fails" fails bg -t plasma jellyfish
check "-t on an image fails" fails bg -t plasma sample
check "-t with -n fails" fails bg -n -t plasma

bg -a sunset >/dev/null
bg -o 0.4 >/dev/null
check "changing only the opacity keeps the animation" test -e "$shaders/sunset-0.4-animated.glsl"
check "-o is remembered" has "$opacities" '^sunset 0.4$'
bg -o .4 ocean >/dev/null
check "an opacity typed as .4 is 0.4, so it names the same shader" test -e "$shaders/ocean-0.4.glsl"
bg -r ocean >/dev/null
check "-r goes back to the starting opacity" test -e "$shaders/ocean-0.25.glsl"
check "-r forgets the remembered opacity" lacks "$opacities" '^ocean '
bg -o 0.5 orchid >/dev/null
bg -o 0.6 sample >/dev/null
bg -R >/dev/null
check "-R forgets every remembered opacity" fails test -s "$opacities"
check "-R puts the active background back at its own" has "$conf" '^background-image-opacity = 0.25$'

bg sample >/dev/null
check "an image clears the shader" empty "$shaders"
check "an image drops the shader lines" lacks "$conf" '^custom-shader'
check "an image is named in the config" has "$conf" '^background-image = .*/sample.jpg$'
mkdir -p "$work/else & where"
im -size 64x40 gradient:black-maroon "$work/else & where/other.jpg"
GHOSTTY_BG_IMAGES="$work/else & where" bg other >/dev/null
check "GHOSTTY_BG_IMAGES points at another image folder, even one with & in its path" has "$conf" "^background-image = $work/else & where/other.jpg$"
cp "$state/backgrounds/sample.jpg" "$state/backgrounds/two words.jpg"
bg -o 0.6 'two words' >/dev/null
check "an image with a space in its name keeps its opacity" has "$conf" '^background-image-opacity = 0.6$'

bg jellyfish >/dev/null
check "leaving an image drops its opacity line" lacks "$conf" '^background-image'
check "a scene gets its strength put in front" has "$shaders/jellyfish-0.25.glsl" '^const float STRENGTH = 0.250;$'
check "a scene is told which way y runs here" has "$shaders/jellyfish-0.25.glsl" "^const bool Y_DOWN = $ydown;"
check "a scene is told whether the screen is in linear light" has "$shaders/jellyfish-0.25.glsl" "^const bool LINEAR = $linear;"
check "a scene is animated" has "$conf" '^custom-shader-animation = true$'
glsl "a scene compiles"
bg lake >/dev/null
check "a scene starts at the opacity its file gives" test -e "$shaders/lake-0.5.glsl"
glsl "the lake scene compiles"
bg hearth >/dev/null
check "the hearth scene starts at the opacity its file gives" test -e "$shaders/hearth-0.4.glsl"
glsl "the hearth scene compiles"
bg matrix >/dev/null
glsl "the matrix scene compiles"

bg glacier >/dev/null
check "a pale gradient lifts the dim palette colors" has "$conf" '^palette = 4=#'
check "a lifted color keeps its hue (blue stays bluest)" blue_still_blue
bg -t plasma glacier >/dev/null
check "a pale plasma gradient also lifts the dim palette colors" has "$conf" '^palette = 4=#'
bg jellyfish >/dev/null
check "a scene drops the lifted colors" lacks "$conf" '^palette'
bg orchid >/dev/null
check "a deep gradient leaves the palette alone" lacks "$conf" '^palette'
check "a gradient past its readable opacity warns" warns -o 1 wildfire
check "a deep gradient at full opacity doesn't warn" fails warns -o 1 velvet
light bg orchid >/dev/null
check "a deep gradient on a light theme darkens its pale colors" yellow_darkened
check "a deep gradient on a light theme warns past its readable opacity" light warns -o 1 velvet
check "a light theme's foreground needs full contrast (orchid warns at 0.7)" light warns -o 0.7 orchid
light bg -r orchid >/dev/null
check "a deep gradient on a light theme starts at its readable opacity" has "$conf" '/orchid-0\.5\.glsl$'
# faint-opacity's starting value comes from Ghostty itself.
if command -v ghostty >/dev/null 2>&1 || [ -x /Applications/Ghostty.app/Contents/MacOS/ghostty ]; then
    check "a deep gradient on a light theme raises faint-opacity" has "$conf" '^faint-opacity = 0\.[6-9]'
    bg jellyfish >/dev/null
    check "a scene drops the raised faint-opacity" lacks "$conf" '^faint-opacity'
else
    echo "skip  faint-opacity (no Ghostty)"
fi
check "a theme that follows the system appearance says so" pair says glacier 'appearance changes'
check "a theme that follows the system appearance gets its text fitted" has "$conf" '^palette'

bg -o 0.5 glacier >/dev/null
bg -n >/dev/null
check "-n clears the shader" empty "$shaders"
check "-n drops the shader lines" lacks "$conf" '^custom-shader'
check "-n drops the image lines" lacks "$conf" '^background-image'
check "-n drops the lifted colors" lacks "$conf" '^palette'
check "-n keeps the remembered opacities" has "$opacities" '^glacier 0.5$'
check "-n stars nothing in the listing" fails bg_stars
check "-n says so" says -n 'Background: none'
check "-n with a name fails" fails bg -n orchid
check "-n with an opacity fails" fails bg -n -o 0.5
check "the picker previews none" previews -n 'no background'
check "an opacity with no background fails" fails bg -o 0.5

bg orchid >/dev/null
cp "$conf" "$work/before.conf"
bg --png orchid >/dev/null
png="$HOME/Pictures/ghostty-bg/orchid.png"
check "--png leaves the background alone" cmp -s "$conf" "$work/before.conf"
check "--png renders 3840x2160" test "$(im "$png" -format '%wx%h' info:)" = 3840x2160
check "--png starts at the first color" test "$(pixel "$png" 0,0)" = 6A1B6E
check "--png ends at the last color" test "$(pixel "$png" 3839,2159)" = 0D4A8A
check "--png refuses an image" fails bg --png sample
bg --png -t plasma orchid >/dev/null
plasma_png="$HOME/Pictures/ghostty-bg/orchid-plasma.png"
check "--png -t plasma leaves the background alone" cmp -s "$conf" "$work/before.conf"
check "--png -t plasma renders 3840x2160" test "$(im "$plasma_png" -format '%wx%h' info:)" = 3840x2160
check "--png -t plasma outputs color (not grayscale)" test "$(im "$plasma_png" -format '%[colorspace]' info:)" = sRGB

check "an unknown name fails" fails bg nope
check "an opacity over 1 fails" fails bg -o 2 orchid
check "the picker previews a gradient's colors" previews orchid '#6a1b6e #3b1f8a #0d4a8a'
check "the picker previews a scene's description" previews jellyfish 'Sea nettles'
check "a scene's preview leaves out the copying note" fails previews jellyfish 'ghostty-bg puts'
# A stand-in for an fzf too old for the picker, as Ubuntu 24.04's is: it
# gives its version and knows none of the picker's options.
mkdir -p "$work/oldfzf"
printf '%s\n' '#!/bin/sh' 'if [ "$1" = --version ]; then echo "0.44.1 (stand-in)"; else echo "unknown option: $1" >&2; exit 2; fi' >"$work/oldfzf/fzf"
chmod +x "$work/oldfzf/fzf"
# With it first on the PATH, -p fails and names the version it needs.
old_fzf_refused() {
    local said
    if said="$(PATH="$work/oldfzf:$PATH" bin/ghostty-bg -p 2>&1 </dev/null)"; then return 1; fi
    printf '%s\n' "$said" | grep -q 'fzf 0\.63'
}
check "the picker refuses an fzf too old for it, and says which it needs" old_fzf_refused
# The picker's search, without a keyboard: a stand-in fzf that hands the
# picker's own rows and options to the real one with --filter, once for each
# word of $PICK_QUERIES, saves the row ranked first for each, and cancels.
# That is the ranking only: which row is highlighted is fzf's doing as keys
# are typed, which --filter doesn't run.
if bin/ghostty-bg --has picker 2>/dev/null; then
    mkdir -p "$work/filter"
    printf '%s\n' '#!/bin/sh' "[ \"\$1\" != --version ] || exec '$(command -v fzf)' --version" "cat >'$work/rows'" \
        "for q in \$PICK_QUERIES; do '$(command -v fzf)' \"\$@\" --filter \"\$q\" <'$work/rows' | head -n 1; done >'$work/first'" \
        'exit 130' >"$work/filter/fzf"
    chmod +x "$work/filter/fzf"
    # Every gradient that fades with another, as the listing has them.
    paired="$(bg | sed -n 's/^[* ] \([a-z]*\) .*fades with.*/\1/p')"
    name_ranks_first() {
        PICK_QUERIES="$(printf '%s' "$paired" | tr '\n' ' ')" PATH="$work/filter:$PATH" bin/ghostty-bg -p </dev/null
        [ "$(cat "$work/first")" = "$paired" ]
    }
    check "typing a paired gradient's name in the picker ranks it first, not its partner" name_ranks_first
else
    echo "skip  the picker's search (no fzf, or one older than the picker needs)"
fi

# A stand-in Ghostty whose config, wherever it keeps it, includes the
# throwaway ghostty-bg.conf, and a stand-in fzf new enough for the picker,
# so scripts/install.sh finds nothing to install. The Ghostty answers only
# +show-config: with a version too, a switch would signal a real Ghostty.
mkdir -p "$work/installed"
printf '%s\n' '#!/bin/sh' "[ \"\$1\" != +show-config ] || echo 'config-file = ?$conf'" >"$work/installed/ghostty"
printf '%s\n' '#!/bin/sh' 'echo "0.63.0 (stand-in)"' >"$work/installed/fzf"
chmod +x "$work/installed/ghostty" "$work/installed/fzf"
installs() { PATH="$work/installed:$PATH" scripts/install.sh | grep -- "$1" >/dev/null; }   # TEXT: install.sh prints TEXT
check "install.sh asks Ghostty whether its config includes ghostty-bg" installs 'already includes'

if [ "$failed" -gt 0 ]; then
    echo "$failed failed"
    exit 1
fi
echo "all passed"

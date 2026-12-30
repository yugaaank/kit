#!/usr/bin/env python3
# switchwall.sh activates the python environment and then runs this with `python3 <path>`, so
# the venv is already on PATH here. The old shebang sourced it through /bin/sh, which is dash on
# most distros and has no `source`.
import argparse
import math
import json
import re
from PIL import Image
from materialyoucolor.quantize import QuantizeCelebi
from materialyoucolor.score.score import Score
from materialyoucolor.hct import Hct
from materialyoucolor.dynamiccolor.material_dynamic_colors import MaterialDynamicColors
from materialyoucolor.utils.color_utils import (rgba_from_argb, argb_from_rgb, argb_from_rgba)
from materialyoucolor.utils.math_utils import (sanitize_degrees_double, difference_degrees, rotation_direction)

parser = argparse.ArgumentParser(description='Color generation script')
parser.add_argument('--path', type=str, default=None, help='generate colorscheme from image')
parser.add_argument('--size', type=int , default=128 , help='bitmap image size')
parser.add_argument('--color', type=str, default=None, help='generate colorscheme from color')
parser.add_argument('--mode', type=str, choices=['dark', 'light'], default='dark', help='dark or light mode')
parser.add_argument('--scheme', type=str, default='vibrant', help='material scheme to use')
parser.add_argument('--smart', action='store_true', default=False, help='decide scheme type based on image color')
parser.add_argument('--transparency', type=str, choices=['opaque', 'transparent'], default='opaque', help='enable transparency')
parser.add_argument('--termscheme', type=str, default=None, help='JSON file containg the terminal scheme for generating term colors')
parser.add_argument('--term_force_dark', action='store_true', default=False, help='Make terminal colors dark even when the rest of the scheme is light')
parser.add_argument('--harmony', type=float , default=0.8, help='(0-1) Color hue shift towards accent')
parser.add_argument('--harmonize_threshold', type=float , default=100, help='(0-180) Max threshold angle to limit color hue shift')
parser.add_argument('--term_fg_boost', type=float , default=0.35, help='Make terminal foreground more different from the background')
parser.add_argument('--blend_bg_fg', action='store_true', default=False, help='Shift terminal background or foreground towards accent')
parser.add_argument('--cache', type=str, default=None, help='file path to store the generated color')
parser.add_argument('--debug', action='store_true', default=False, help='debug mode')
args = parser.parse_args()

rgba_to_hex = lambda rgba: "#{:02X}{:02X}{:02X}".format(rgba[0], rgba[1], rgba[2])
argb_to_hex = lambda argb: "#{:02X}{:02X}{:02X}".format(*map(round, rgba_from_argb(argb)))
def hex_to_argb(hex_code):
    # switchwall.sh accepts the accent with or without the '#'
    hex_code = hex_code.lstrip('#')
    return argb_from_rgb(int(hex_code[0:2], 16), int(hex_code[2:4], 16), int(hex_code[4:], 16))
display_color = lambda rgba : "\x1B[38;2;{};{};{}m{}\x1B[0m".format(rgba[0], rgba[1], rgba[2], "\x1b[7m   \x1b[7m")

def calculate_optimal_size (width: int, height: int, bitmap_size: int) -> (int, int):
    image_area = width * height;
    bitmap_area = bitmap_size ** 2
    scale = math.sqrt(bitmap_area/image_area) if image_area > bitmap_area else 1
    new_width = round(width * scale)
    new_height = round(height * scale)
    if new_width == 0:
        new_width = 1
    if new_height == 0:
        new_height = 1
    return new_width, new_height

def harmonize (design_color: int, source_color: int, threshold: float = 35, harmony: float = 0.5) -> int:
    from_hct = Hct.from_int(design_color)
    to_hct = Hct.from_int(source_color)
    difference_degrees_ = difference_degrees(from_hct.hue, to_hct.hue)
    rotation_degrees = min(difference_degrees_ * harmony, threshold)
    output_hue = sanitize_degrees_double(
        from_hct.hue + rotation_degrees * rotation_direction(from_hct.hue, to_hct.hue)
    )
    return Hct.from_hct(output_hue, from_hct.chroma, from_hct.tone).to_int()

def boost_chroma_tone (argb: int, chroma: float = 1, tone: float = 1) -> int:
    hct = Hct.from_int(argb)
    return Hct.from_hct(hct.hue, hct.chroma * chroma, hct.tone * tone).to_int()

darkmode = (args.mode == 'dark')
transparent = (args.transparency == 'transparent')

if args.path is not None:
    image = Image.open(args.path)

    if image.format == "GIF":
        # a still GIF has no second frame
        try:
            image.seek(1)
        except EOFError:
            pass

    # the quantizer takes RGB tuples only: transparency, 16-bit and CMYK images are flattened
    image = image.convert('RGB')
    wsize, hsize = image.size
    wsize_new, hsize_new = calculate_optimal_size(wsize, hsize, args.size)
    if wsize_new < wsize or hsize_new < hsize:
        image = image.resize((wsize_new, hsize_new), Image.Resampling.BICUBIC)
    colors = QuantizeCelebi(list(image.getdata()), 128)
    scored = Score.score(colors, desired=4)
    # Dark/minimal wallpapers often have a huge low-chroma background that wins
    # Score.score()[0]; for colorful schemes, prefer the highest-ranked vivid
    # accent candidate when one is present.
    argb = scored[0]
    if args.scheme not in ('scheme-monochrome', 'scheme-neutral') and Hct.from_int(argb).chroma < 18:
        argb = next((c for c in scored if Hct.from_int(c).chroma >= 18), argb)

    if args.cache is not None:
        with open(args.cache, 'w') as file:
            file.write(argb_to_hex(argb))
    hct = Hct.from_int(argb)
    if(args.smart):
        if(hct.chroma < 20):
            args.scheme = 'neutral'
elif args.color is not None:
    argb = hex_to_argb(args.color)
    hct = Hct.from_int(argb)

if args.scheme == 'scheme-fruit-salad':
    from materialyoucolor.scheme.scheme_fruit_salad import SchemeFruitSalad as Scheme
elif args.scheme == 'scheme-expressive':
    from materialyoucolor.scheme.scheme_expressive import SchemeExpressive as Scheme
elif args.scheme == 'scheme-monochrome':
    from materialyoucolor.scheme.scheme_monochrome import SchemeMonochrome as Scheme
elif args.scheme == 'scheme-rainbow':
    from materialyoucolor.scheme.scheme_rainbow import SchemeRainbow as Scheme
elif args.scheme == 'scheme-tonal-spot':
    from materialyoucolor.scheme.scheme_tonal_spot import SchemeTonalSpot as Scheme
elif args.scheme == 'scheme-neutral':
    from materialyoucolor.scheme.scheme_neutral import SchemeNeutral as Scheme
elif args.scheme == 'scheme-fidelity':
    from materialyoucolor.scheme.scheme_fidelity import SchemeFidelity as Scheme
elif args.scheme == 'scheme-content':
    from materialyoucolor.scheme.scheme_content import SchemeContent as Scheme
elif args.scheme == 'scheme-vibrant':
    from materialyoucolor.scheme.scheme_vibrant import SchemeVibrant as Scheme
else:
    from materialyoucolor.scheme.scheme_tonal_spot import SchemeTonalSpot as Scheme
# Generate
scheme = Scheme(hct, darkmode, 0.0)

material_colors = {}
term_colors = {}

for color in vars(MaterialDynamicColors).keys():
    color_name = getattr(MaterialDynamicColors, color)
    if hasattr(color_name, "get_hct"):
        rgba = color_name.get_hct(scheme).to_rgba()
        material_colors[color] = rgba_to_hex(rgba)

def camel_to_snake(name: str) -> str:
    return re.sub(r'([A-Z])', r'_\1', name).lower()

# Keep the dark shell grounded in near-black surfaces, while carrying enough of
# the wallpaper's hue that the palette reads as themed rather than flat grey.
# MaterialDynamicColors emits both camelCase and snake_case keys, and
# MaterialThemeLoader loads snake_case later, so update both spellings.
if darkmode:
    surface_scale = 0.0 if args.scheme == 'scheme-monochrome' else 0.16 if args.scheme == 'scheme-neutral' else 0.32
    surface_cap = 0.0 if args.scheme == 'scheme-monochrome' else 3.0 if args.scheme == 'scheme-neutral' else 7.0
    dark_surface_tones = {
        'background': 5.0,
        'surface': 6.0,
        'surfaceDim': 5.0,
        'surfaceBright': 18.0,
        'surfaceContainerLowest': 3.0,
        'surfaceContainerLow': 7.0,
        'surfaceContainer': 9.0,
        'surfaceContainerHigh': 12.0,
        'surfaceContainerHighest': 16.0,
        'surfaceVariant': 14.0,
    }
    for color, tone in dark_surface_tones.items():
        source_key = color if color in material_colors else camel_to_snake(color)
        if source_key not in material_colors:
            continue
        surface = Hct.from_int(hex_to_argb(material_colors[source_key]))
        tinted = Hct.from_hct(surface.hue, min(surface.chroma * surface_scale, surface_cap), tone)
        hex_val = argb_to_hex(tinted.to_int())
        for key in (color, camel_to_snake(color)):
            if key in material_colors:
                material_colors[key] = hex_val

# Give non-neutral, non-monochrome palettes a modest HCT chroma lift on accent
# and container roles; HCT keeps hue and tone fixed for contrast.
if args.scheme not in ('scheme-monochrome', 'scheme-neutral'):
    vibrant_roles = (
        'primary', 'primaryDim', 'primaryContainer', 'inversePrimary',
        'primaryFixed', 'primaryFixedDim',
        'secondary', 'secondaryDim', 'secondaryContainer',
        'secondaryFixed', 'secondaryFixedDim',
        'tertiary', 'tertiaryDim', 'tertiaryContainer',
        'tertiaryFixed', 'tertiaryFixedDim',
        'surfaceTint',
    )
    for role in vibrant_roles:
        source_key = role if role in material_colors else camel_to_snake(role)
        if source_key not in material_colors:
            continue
        hct_role = Hct.from_int(hex_to_argb(material_colors[source_key]))
        boosted = Hct.from_hct(hct_role.hue, hct_role.chroma * 1.22, hct_role.tone)
        hex_val = argb_to_hex(boosted.to_int())
        for key in (role, camel_to_snake(role)):
            if key in material_colors:
                material_colors[key] = hex_val

# Extended material
if darkmode == True:
    material_colors['success'] = '#B5CCBA'
    material_colors['onSuccess'] = '#213528'
    material_colors['successContainer'] = '#374B3E'
    material_colors['onSuccessContainer'] = '#D1E9D6'
else:
    material_colors['success'] = '#4F6354'
    material_colors['onSuccess'] = '#FFFFFF'
    material_colors['successContainer'] = '#D1E8D5'
    material_colors['onSuccessContainer'] = '#0C1F13'

# Terminal Colors
if args.termscheme is not None:
    with open(args.termscheme, 'r') as f:
        json_termscheme = f.read()
    # Settings can force the terminal dark while the desktop follows a light
    # wallpaper: the base scheme and the direction of the foreground boost
    # then follow the terminal's mode, not the desktop's.
    term_darkmode = darkmode or args.term_force_dark
    term_source_colors = json.loads(json_termscheme)['dark' if term_darkmode else 'light']
    # the roles the blended ground and foreground come from follow it too.
    # snake_case names: the installed materialyoucolor exposes the roles under
    # those aliases (the older camelCase spelling is not there for every one).
    term_scheme = scheme if term_darkmode == darkmode else Scheme(hct, term_darkmode, 0.0)
    term_role = lambda name: rgba_to_hex(getattr(MaterialDynamicColors, name).get_hct(term_scheme).to_rgba())

    # the source color the palette was built from is its key color
    primary_color_argb = argb
    for color, val in term_source_colors.items():
        if args.blend_bg_fg and color == "term0":
            harmonized = hex_to_argb(material_colors.get('surface_container_low', term_role('surface_container_low')) if term_darkmode == darkmode else term_role('surface_container_low'))
        elif args.blend_bg_fg and color == "term15":
            harmonized = hex_to_argb(material_colors.get('on_surface', term_role('on_surface')) if term_darkmode == darkmode else term_role('on_surface'))
        else:
            harmonized = harmonize(hex_to_argb(val), primary_color_argb, args.harmonize_threshold, args.harmony)
            harmonized = boost_chroma_tone(harmonized, 1, 1 + (args.term_fg_boost * (1 if term_darkmode else -1)))
        if args.scheme == 'scheme-monochrome':
            # grey, at the tone worked out above: copied from the base scheme as they were, the terminal got Gruvbox's
            # warm ground and saturated red and green, and tripling the grey text's near-zero chroma tints it blue
            harmonized = boost_chroma_tone(harmonized, 0, 1)
        term_colors[color] = argb_to_hex(harmonized)

if args.debug == False:
    print(f"$darkmode: {darkmode};")
    print(f"$transparent: {transparent};")
    for color, code in material_colors.items():
        print(f"${color}: {code};")
    for color, code in term_colors.items():
        print(f"${color}: {code};")
else:
    if args.path is not None:
        print('\n--------------Image properties-----------------')
        print(f"Image size: {wsize} x {hsize}")
        print(f"Resized image: {wsize_new} x {hsize_new}")
    print('\n---------------Selected color------------------')
    print(f"Dark mode: {darkmode}")
    print(f"Scheme: {args.scheme}")
    print(f"Accent color: {display_color(rgba_from_argb(argb))} {argb_to_hex(argb)}")
    print(f"HCT: {hct.hue:.2f}  {hct.chroma:.2f}  {hct.tone:.2f}")
    print('\n---------------Material colors-----------------')
    for color, code in material_colors.items():
        rgba = rgba_from_argb(hex_to_argb(code))
        print(f"{color.ljust(32)} : {display_color(rgba)}  {code}")
    print('\n----------Harmonize terminal colors------------')
    for color, code in term_colors.items():
        rgba = rgba_from_argb(hex_to_argb(code))
        code_source = term_source_colors[color]
        rgba_source = rgba_from_argb(hex_to_argb(code_source))
        print(f"{color.ljust(6)} : {display_color(rgba_source)} {code_source} --> {display_color(rgba)} {code}")
    print('-----------------------------------------------')

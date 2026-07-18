import numpy as np
from PIL import Image, ImageFilter


# ---------------------------------------------------------------------------
# Pixelated Kisses  (from pissinthewind.py)
# ---------------------------------------------------------------------------

def pixelated_kisses(img, midtone_pos=75):
    """
    Applies the 'Pixelated Kisses' gradient map filter to an image.

    Converts the image to grayscale, then maps it through a
    black -> warm gray -> red gradient palette, with a hard clip to
    white at the very top of the range. `midtone_pos` is the adjustable
    luminance stop (0-255) where the warm gray sits between black and red.
    """
    img = img.convert('L')
    midtone_pos = max(1, min(254, int(round(midtone_pos))))

    # Gradient keyframes: (position 0-255, (R, G, B))
    keyframes = [
        (0,   (0,   0,   0)),          # Black
        (midtone_pos, (73,  68,  62)),  # Warm gray
        (255, (247, 57,  48)),         # Red
    ]
    highlight_clip_color = (242, 242, 242)  # Kind of White, clipped at 255

    # Build the 256-color palette via linear interpolation
    full_palette = []
    for i in range(len(keyframes) - 1):
        start_pos, start_col = keyframes[i]
        end_pos,   end_col   = keyframes[i + 1]
        steps = end_pos - start_pos
        for j in range(steps):
            r = int(start_col[0] + (end_col[0] - start_col[0]) * j / steps)
            g = int(start_col[1] + (end_col[1] - start_col[1]) * j / steps)
            b = int(start_col[2] + (end_col[2] - start_col[2]) * j / steps)
            full_palette.extend([r, g, b])

    # Append the clip color to complete the 256-entry palette
    full_palette.extend(highlight_clip_color)

    # Apply palette and convert to RGB
    img.putpalette(full_palette)
    return img.convert('RGB')


def add_noise(pil_image, intensity):
    """Adds random Gaussian noise to a PIL image object."""
    img_array = np.array(pil_image.convert('RGB'), dtype=np.float32)

    noise = np.random.normal(loc=0, scale=intensity, size=img_array.shape)
    noisy_array = np.clip(img_array + noise, 0, 255).astype(np.uint8)

    return Image.fromarray(noisy_array)


# ---------------------------------------------------------------------------
# Deluxe  (from pissinthewind(deluxe).py)
# ---------------------------------------------------------------------------

# Colors for each stop, in luminance order. Positions (below) are the
# adjustable part; the endpoints (0 and 255) stay pinned so the palette
# always covers the full 0-255 range.
stop_colors = [
    (5,   5,  16),   # Deep navy black    -> shadows
    (109, 16,  32),  # Dark maroon        -> dark midtones
    (247, 57,  48),  # Crimson red        -> midtones
    (26, 128, 128),  # Teal               -> mid pivot point
    (64, 192, 176),  # Turquoise          -> upper midtones
    (160, 200,  32),  # Olive / yellow-green -> bright midtones
    (212, 216, 112),  # Pale yellow        -> highlights
]


def build_stops(stop1_pos=38, stop2_pos=89, stop3_pos=108, stop4_pos=166, stop5_pos=204):
    positions = [0, stop1_pos, stop2_pos, stop3_pos, stop4_pos, stop5_pos, 255]
    positions = [int(round(p)) for p in positions]
    # Sort by position so dragging one luminance stop past another still
    # produces a valid ascending gradient instead of a broken/negative one.
    combined = sorted(zip(positions, stop_colors), key=lambda pair: pair[0])
    return [(pos, r, g, b) for pos, (r, g, b) in combined]


def apply_gradient_map(img, stops):
    gray = img.convert("L")
    arr = np.array(gray)
    lut_r = np.zeros(256, dtype=np.uint8)
    lut_g = np.zeros(256, dtype=np.uint8)
    lut_b = np.zeros(256, dtype=np.uint8)
    for i in range(len(stops) - 1):
        l0, r0, g0, b0 = stops[i]
        l1, r1, g1, b1 = stops[i + 1]
        if l1 <= l0:
            continue  # two stops collided at the same position; skip
        for v in range(l0, l1 + 1):
            t = (v - l0) / (l1 - l0)
            lut_r[v] = int(r0 + t * (r1 - r0))
            lut_g[v] = int(g0 + t * (g1 - g0))
            lut_b[v] = int(b0 + t * (b1 - b0))
    out = np.stack([lut_r[arr], lut_g[arr], lut_b[arr]], axis=-1)
    return Image.fromarray(out.astype(np.uint8), "RGB")


def desaturate_mute(img, amount=0.45):
    """Pull saturation down so colors read dusty/muted not neon"""
    arr = np.array(img).astype(np.float32)
    gray = arr.mean(axis=2, keepdims=True)
    arr = gray + (arr - gray) * (1.0 - amount)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))


def smear_color_zones(img, radius=4):
    """Blur after gradient map so color zone edges bleed into each other"""
    return img.filter(ImageFilter.GaussianBlur(radius=radius))


def add_chromatic_scatter(img, shift=3):
    """Slightly misalign R and B channels -- gives painted/film scatter look"""
    arr = np.array(img)
    h, w = arr.shape[:2]
    result = arr.copy()
    # Shift red channel slightly up-left
    result[:, :, 0] = np.roll(np.roll(arr[:, :, 0], -shift, axis=0), -shift, axis=1)
    # Shift blue channel slightly down-right
    result[:, :, 2] = np.roll(np.roll(arr[:, :, 2], shift, axis=0), shift, axis=1)
    return Image.fromarray(result)


def add_film_grain(img, intensity=18):
    arr = np.array(img).astype(np.float32)
    h, w = arr.shape[:2]

    lum = arr.mean(axis=2) / 255.0
    grain_mask = 1.0 - (2.0 * lum - 1.0) ** 2

    # Coarse clumped grain
    small_h, small_w = h // 3, w // 3
    coarse = np.random.normal(0, 1, (small_h, small_w, 3)).astype(np.float32)
    coarse = np.array(Image.fromarray(
        ((coarse + 3) / 6 * 255).clip(0, 255).astype(np.uint8)
    ).resize((w, h), Image.BILINEAR), dtype=np.float32)
    coarse = (coarse / 255.0) * 2.0 - 1.0

    fine = np.random.normal(0, 0.4, (h, w, 3)).astype(np.float32)

    noise = (coarse * 0.75 + fine * 0.25) * intensity
    noise *= grain_mask[:, :, np.newaxis]

    noise[:, :, 0] *= 1.1
    noise[:, :, 2] *= 0.85

    arr = np.clip(arr + noise, 0, 255).astype(np.uint8)
    return Image.fromarray(arr)


def add_halation(img, radius=18, strength=0.2):
    arr = np.array(img).astype(np.float32)
    lum = arr.mean(axis=2)
    highlight_mask = np.clip((lum - 140) / 115.0, 0, 1)
    highlight_layer = arr * highlight_mask[:, :, np.newaxis]
    highlight_img = Image.fromarray(np.clip(highlight_layer, 0, 255).astype(np.uint8))
    blurred = highlight_img.filter(ImageFilter.GaussianBlur(radius=radius))
    blurred_arr = np.array(blurred).astype(np.float32)
    base = arr / 255.0
    bloom = blurred_arr / 255.0
    result = 1.0 - (1.0 - base) * (1.0 - bloom * strength)
    return Image.fromarray(np.clip(result * 255, 0, 255).astype(np.uint8))


def crush_output_luminance(img, factor=0.62):
    arr = np.array(img).astype(np.float32)
    arr = arr * factor
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))


def process(img, grain_intensity=24, blur_radius=1.5, chromatic_shift=2, halation_strength=0.2,
            stop1_pos=38, stop2_pos=89, stop3_pos=108, stop4_pos=166, stop5_pos=204):
    # 1. Gradient map
    stops = build_stops(stop1_pos, stop2_pos, stop3_pos, stop4_pos, stop5_pos)
    img = apply_gradient_map(img, stops)

    # 2. Mute saturation
    img = desaturate_mute(img, amount=0.45)

    # 3. Smear color zones -- but subtle, just enough to kill hard edges
    img = smear_color_zones(img, radius=blur_radius)

    # 4. Crush brightness
    img = crush_output_luminance(img, factor=0.8)

    # 5. Halation
    img = add_halation(img, radius=18, strength=halation_strength)

    # 6. Chromatic scatter
    img = add_chromatic_scatter(img, shift=chromatic_shift)

    # 7. Grain -- dense so it reads soft without blurring
    img = add_film_grain(img, intensity=grain_intensity)

    return img


# ---------------------------------------------------------------------------
# Entry points called from Swift via the Objective-C bridge.
# rgb_bytes is a raw interleaved RGB buffer (width * height * 3 bytes),
# decoded on the Swift side from whatever format the user picked (JPEG,
# PNG, HEIC, ...) so Pillow never needs a HEIC decoder here.
# ---------------------------------------------------------------------------

def run_pixelated_kisses(rgb_bytes, width, height, noise_intensity=25, midtone_pos=75):
    img = Image.frombytes('RGB', (width, height), bytes(rgb_bytes))
    filtered = pixelated_kisses(img, midtone_pos=midtone_pos)
    noisy = add_noise(filtered, intensity=noise_intensity)
    return noisy.tobytes()


def run_deluxe(rgb_bytes, width, height, grain_intensity=24, blur_radius=1.5,
               chromatic_shift=2, halation_strength=0.2,
               stop1_pos=38, stop2_pos=89, stop3_pos=108, stop4_pos=166, stop5_pos=204):
    img = Image.frombytes('RGB', (width, height), bytes(rgb_bytes))
    deluxed = process(
        img,
        grain_intensity=grain_intensity,
        blur_radius=blur_radius,
        chromatic_shift=chromatic_shift,
        halation_strength=halation_strength,
        stop1_pos=stop1_pos,
        stop2_pos=stop2_pos,
        stop3_pos=stop3_pos,
        stop4_pos=stop4_pos,
        stop5_pos=stop5_pos,
    )
    noisy = add_noise(deluxed, intensity=25)
    return noisy.tobytes()

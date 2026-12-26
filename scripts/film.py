"""Makes docs/jig-screen.mp4 and docs/jig-screen.webp from the frames of `JigScreen --film <folder>`.

    python3 scripts/film.py <folder> <docs>

The story: four sessions run, you walk away, the screen comes up over your photos, one session needs you and the
photo turns gray, and you see it from across the room. You answer, and the color comes back. The laptop and its
desktop are drawn here. The clock and the panel are the app itself. The photos are from mock/photos. They move, fade
and turn gray here with the numbers in Sources/JigScreen/Backgrounds/Slideshow.swift.
"""
import bisect
import glob
import subprocess
import sys
import tempfile
from multiprocessing import Pool
from PIL import Image, ImageDraw, ImageFont

W, H, FPS, LENGTH = 1280, 800, 30, 24.0
SCREEN = (2560, 1600)          # the app's frames
EDGE, PAD = 56, 120            # the bezel, and clear room around the laptop
UP = 2.6                       # the video's second at which the screen comes up: the film's second 0
END = 21.4                     # the end card
ROOM = (58, 63, 82), (30, 32, 43)  # the wall, from its top to its bottom
# The app's photo, from which second of the film, and the two ends of its slow move: zoom, x and y from -1 to 1.
PHOTOS = [("1-flow-ocean", 0.0, (1.20, -0.6, 0.4), (1.05, 0.5, -0.3)), ("2-ridges-alpenglow", 2.9, (1.04, 0.0, 0.0), (1.22, 0.7, 0.3))]
MOVE, FADE, GRAY = 24.0, 2.2, 2.0  # seconds: one photo's move, the fade to the next photo, the turn to gray
BLOCKED, ANSWERED = 6.4, 15.7      # the film's seconds, from Film.swift
FONT = "/System/Library/Fonts/SFNS.ttf"
MONO = "/System/Library/Fonts/Menlo.ttc"

SESSIONS = [
    ("shop", "Fix the cart total", ["Read cart.ts", "Edit cart.ts", "Run the tests"]),
    ("site", "Speed up the pricing page", ["Read pricing.tsx", "Edit pricing.tsx", "Edit image.ts"]),
    ("docs", "Write the install guide", ["Read README.md", "Read install.sh", "Write install.md"]),
    ("api", "Add rate limits", ["Read limits.go", "Edit limits.go", "Run the tests"]),
]
CAPTIONS = [
    (0.3, 2.5, "Four Claude Code sessions. You walk away."),
    (3.0, 5.0, "Your Mac goes idle. Jig Screen comes up."),
    (5.3, 7.4, "It shows your photos and your logo."),
    (9.3, 12.0, "One session needs you."),
    (12.9, 14.8, "Another one is done."),
    (15.9, 18.0, "You see it from across the room."),
    (18.6, 21.1, "You answer, and the color comes back."),
]
# The camera: second, zoom (1 = the laptop fills the picture), and the point of the screen in the middle.
CAMERA = [
    (0.0, 0.74, 0.5, 0.52), (7.2, 0.74, 0.5, 0.52), (8.9, 1.5, 0.68, 0.655),
    (14.6, 1.5, 0.68, 0.655), (16.0, 0.42, 0.5, 0.52), (24.0, 0.42, 0.5, 0.52),
]


def font(size, weight=None, path=FONT):
    f = ImageFont.truetype(path, size)
    if weight:
        f.set_variation_by_name(weight)
    return f


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def camera(t):
    for (a, *p), (b, *q) in zip(CAMERA, CAMERA[1:]):
        if t <= b:
            k = ease((t - a) / (b - a))
            # The zoom moves by ratio, so it looks even.
            return p[0] * (q[0] / p[0]) ** k, p[1] + (q[1] - p[1]) * k, p[2] + (q[2] - p[2]) * k
    return CAMERA[-1][1:]


def photo(source, zoom, x, y):
    """One photo at one moment of its move. It fills the screen."""
    fill = max(SCREEN[0] / source.width, SCREEN[1] / source.height) * zoom
    w, h = SCREEN[0] / fill, SCREEN[1] / fill
    cx = source.width / 2 - x * w * (zoom - 1) / 2
    cy = source.height / 2 - y * h * (zoom - 1) / 2
    return source.resize(SCREEN, Image.BICUBIC, box=(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2))


def background(second):
    image = None
    for source, start, a, b in PICTURES:
        shown = 1.0 if image is None else ease((second - start) / FADE)
        if shown <= 0:
            continue
        k = (second - start) / MOVE
        picture = photo(source, *(p + (q - p) * k for p, q in zip(a, b)))
        image = picture if shown >= 1 else Image.blend(image, picture, shown)
    gray = ease((second - BLOCKED) / GRAY) - ease((second - ANSWERED) / GRAY)
    if gray > 0:
        image = Image.blend(image, image.convert("L").convert("RGB"), gray)
    return Image.blend(image, Image.new("RGB", SCREEN), 0.18)      # the app's shade over every photo


def room():
    image = Image.new("RGB", (W, H))
    draw = ImageDraw.Draw(image)
    for y in range(H):
        draw.line([(0, y), (W, y)], fill=tuple(int(a + (b - a) * y / H) for a, b in zip(*ROOM)))
    return image


def desktop():
    """The Mac before it goes idle: four windows, one for each session."""
    image = Image.new("RGB", SCREEN, (22, 27, 40))
    draw = ImageDraw.Draw(image)
    for y in range(SCREEN[1]):
        k = y / SCREEN[1]
        draw.line([(0, y), (SCREEN[0], y)], fill=(int(24 + 16 * k), int(30 + 14 * k), int(48 + 30 * k)))
    w, h, gap = 1180, 700, 60
    for i, (name, task, steps) in enumerate(SESSIONS):
        x, y = 70 + (i % 2) * (w + gap), 70 + (i // 2) * (h + gap)
        draw.rounded_rectangle((x, y, x + w, y + h), 22, fill=(17, 18, 22), outline=(70, 74, 88), width=2)
        for j, color in enumerate([(236, 106, 94), (244, 191, 79), (97, 197, 84)]):
            draw.ellipse((x + 28 + j * 38, y + 26, x + 50 + j * 38, y + 48), fill=color)
        draw.text((x + w / 2, y + 37), name, font=font(28, "Semibold"), fill=(160, 164, 176), anchor="mm")
        draw.text((x + 44, y + 110), "> " + task, font=font(38, path=MONO), fill=(236, 238, 242))
        for j, step in enumerate(steps):
            draw.text((x + 44, y + 206 + j * 74), "●", font=font(26, path=MONO), fill=(110, 170, 255))
            draw.text((x + 92, y + 198 + j * 74), step, font=font(36, path=MONO), fill=(168, 173, 186))
    return image


def laptop():
    """The bezel and the base, with a hole for the screen."""
    w, h = SCREEN[0] + 2 * (EDGE + PAD), SCREEN[1] + 2 * (EDGE + PAD)
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((PAD - 5, PAD - 5, w - PAD + 5, h - PAD + 5), 74, fill=(92, 95, 104, 255))
    draw.rounded_rectangle((PAD, PAD, w - PAD, h - PAD), 70, fill=(9, 9, 11, 255))
    draw.rounded_rectangle((0, h - PAD + 2, w, h - PAD + 62), 30, fill=(126, 130, 140, 255))
    draw.rounded_rectangle((w / 2 - 210, h - PAD + 2, w / 2 + 210, h - PAD + 22), 12, fill=(88, 91, 100, 255))
    return image


def words(image, t):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for start, stop, text in CAPTIONS:
        shown = ease((t - start) / 0.35) * ease((stop - t) / 0.35)
        if shown <= 0:
            continue
        # Close up, the words go over the photo, on a dark card. From far, they go above the laptop.
        near = camera(t)[0] > 1.2
        if near:
            text, f = text.replace(" needs", "\nneeds").replace(" is", "\nis"), font(58, "Semibold")
            x0, y0, x1, y1 = draw.multiline_textbbox((92, H / 2), text, font=f, anchor="lm", spacing=10)
            draw.rounded_rectangle((x0 - 40, y0 - 34, x1 + 40, y1 + 34), 26, fill=(0, 0, 0, int(184 * shown)))
            draw.multiline_text((92, H / 2), text, font=f, fill=(255, 255, 255, int(255 * shown)), anchor="lm", spacing=10)
        else:
            draw.text((W / 2, 64), text, font=font(40, "Semibold"), fill=(255, 255, 255, int(255 * shown)), anchor="mm")
    return Image.alpha_composite(image.convert("RGBA"), layer).convert("RGB")


def card():
    image = photo(PICTURES[0][0], 1.1, 0, 0).resize((W, H), Image.LANCZOS)
    image = Image.blend(image, Image.new("RGB", (W, H), (4, 8, 24)), 0.62)
    draw = ImageDraw.Draw(image)
    draw.text((W / 2, 300), "Jig Screen", font=font(92, "Bold"), fill=(255, 255, 255), anchor="mm")
    draw.text((W / 2, 385), "Free and open source, for macOS and Claude Code", font=font(32, "Medium"), fill=(222, 228, 240), anchor="mm")
    line, f = "brew install hammaridgeventures/tap/jig-screen", font(31, path=MONO)
    half = draw.textlength(line, font=f) / 2 + 34
    draw.rounded_rectangle((W / 2 - half, 460, W / 2 + half, 536), 16, fill=(8, 11, 22), outline=(92, 104, 140), width=2)
    draw.text((W / 2, 498), line, font=f, fill=(143, 214, 148), anchor="mm")
    return image


def start(folder):
    global frames, seconds, folder_, PICTURES, DESKTOP, LAPTOP, WALL, CARD
    folder_ = folder
    frames, seconds = zip(*((n, float(s)) for n, s in (line.split() for line in open(folder + "/frames.txt"))))
    PICTURES = [(Image.open(f"mock/photos/{name}.jpg").convert("RGB"), *rest) for name, *rest in PHOTOS]
    DESKTOP, LAPTOP, WALL, CARD = desktop(), laptop(), room(), card()


def shot(number):
    t = number / FPS
    if t >= END + 0.5:
        return CARD.tobytes()
    app = None
    if t >= UP:
        # The newest frame at this second.
        layer = Image.open(folder_ + "/" + frames[max(0, bisect.bisect_right(seconds, t - UP) - 1)]).convert("RGBA")
        if layer.size != SCREEN:
            layer = layer.resize(SCREEN, Image.LANCZOS)     # a display that is not Retina gives half the size
        app = background(t - UP)
        app.paste(layer, (0, 0), layer)
    screen = DESKTOP if app is None else app if t >= UP + 0.6 else Image.blend(DESKTOP, app, ease((t - UP) / 0.6))
    mac = LAPTOP.copy()
    mac.paste(screen, (PAD + EDGE, PAD + EDGE))

    zoom, cx, cy = camera(t)
    k = zoom * W / SCREEN[0]
    left = W / 2 - (PAD + EDGE + cx * SCREEN[0]) * k
    top = H / 2 - (PAD + EDGE + cy * SCREEN[1]) * k
    if zoom < 1:
        top += 40 * min(1, (1 - zoom) / 0.2)       # room for the words
    x0, y0 = max(0, int(left)), max(0, int(top))
    x1, y1 = min(W, int(left + mac.width * k)), min(H, int(top + mac.height * k))
    box = tuple(max(0, v) for v in ((x0 - left) / k, (y0 - top) / k, (x1 - left) / k, (y1 - top) / k))
    box = (box[0], box[1], min(box[2], mac.width), min(box[3], mac.height))
    part = mac.resize((x1 - x0, y1 - y0), Image.LANCZOS, box=box)
    image = WALL.copy()
    image.paste(part, (x0, y0), part)
    image = words(image, t)
    return (Image.blend(image, CARD, ease((t - END) / 0.5)) if t > END else image).tobytes()


if __name__ == "__main__":
    folder, docs = sys.argv[1:3]
    film = docs + "/jig-screen.mp4"
    pipe = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
                             "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", film],
                            stdin=subprocess.PIPE)
    with Pool(6, start, (folder,)) as pool:
        for picture in pool.imap(shot, range(int(LENGTH * FPS)), chunksize=8):
            pipe.stdin.write(picture)
    pipe.stdin.close()
    if pipe.wait():
        sys.exit("ffmpeg could not make the video")
    # GitHub plays an animated WebP in a README, and not a video file from the repo. A GIF of the photos is 3 times as big.
    with tempfile.TemporaryDirectory() as stills:
        subprocess.run(["ffmpeg", "-v", "error", "-i", film, "-vf", "fps=12,scale=960:-1:flags=lanczos", stills + "/%04d.png"], check=True)
        subprocess.run(["img2webp", "-loop", "0", "-d", "83", "-lossy", "-q", "78", "-m", "4", *sorted(glob.glob(stills + "/*.png")),
                        "-o", docs + "/jig-screen.webp"], check=True, stdout=subprocess.DEVNULL)

"""Makes docs/jig-screen.mp4 and docs/jig-screen.gif from the frames of `JigScreen --film <folder>`.

    python3 scripts/film.py <folder> <docs>

The story: four sessions run, you walk away, the screen comes up, one session needs you, and you see it from
across the room. The laptop and its desktop are drawn here. What is on the screen is the app itself.
"""
import bisect
import subprocess
import sys
from multiprocessing import Pool
from PIL import Image, ImageDraw, ImageFont

W, H, FPS, LENGTH = 1280, 800, 30, 20.0
SCREEN = (2560, 1600)          # the app's frames
EDGE, PAD = 56, 120            # the bezel, and clear room around the laptop
UP = 3.0                       # the video's second at which the screen comes up: the film's second 0
END = 17.2                     # the end card
ROOM = (20, 21, 27)              # a dark room
FONT = "/System/Library/Fonts/SFNS.ttf"
MONO = "/System/Library/Fonts/Menlo.ttc"

SESSIONS = [
    ("shop", "Fix the cart total", ["Read cart.ts", "Edit cart.ts", "Run the tests"]),
    ("site", "Speed up the pricing page", ["Read pricing.tsx", "Edit pricing.tsx", "Edit image.ts"]),
    ("docs", "Write the install guide", ["Read README.md", "Read install.sh", "Write install.md"]),
    ("api", "Add rate limits", ["Read limits.go", "Edit limits.go", "Run the tests"]),
]
CAPTIONS = [
    (0.3, 2.9, "Four Claude Code sessions. You walk away."),
    (3.5, 5.7, "Your Mac goes idle. Jig Screen comes up."),
    (8.4, 11.6, "One session needs you."),
    (12.2, 14.2, "Another one is done."),
    (14.8, 17.0, "You see it from across the room."),
]
# The camera: second, zoom (1 = the laptop fills the picture), and the point of the screen in the middle.
CAMERA = [
    (0.0, 0.74, 0.5, 0.52), (5.6, 0.74, 0.5, 0.52), (7.4, 1.58, 0.69, 0.665),
    (14.0, 1.58, 0.69, 0.665), (15.4, 0.36, 0.5, 0.52), (20.0, 0.36, 0.5, 0.52),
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
        # Close up, the left of the screen is empty. From far, the room above the laptop is.
        near = camera(t)[0] > 1.2
        if near:
            draw.multiline_text((70, H / 2), text.replace(" needs", "\nneeds").replace(" is", "\nis"), font=font(58, "Semibold"),
                                fill=(255, 255, 255, int(255 * shown)), anchor="lm", spacing=10)
        else:
            draw.text((W / 2, 64), text, font=font(40, "Semibold"), fill=(255, 255, 255, int(255 * shown)), anchor="mm")
    return Image.alpha_composite(image.convert("RGBA"), layer).convert("RGB")


def card():
    image = Image.new("RGB", (W, H), (10, 11, 14))
    draw = ImageDraw.Draw(image)
    draw.text((W / 2, 300), "Jig Screen", font=font(92, "Bold"), fill=(255, 255, 255), anchor="mm")
    draw.text((W / 2, 385), "Free and open source, for macOS and Claude Code", font=font(32, "Medium"), fill=(176, 181, 194), anchor="mm")
    line, f = "brew install hammaridgeventures/tap/jig-screen", font(31, path=MONO)
    half = draw.textlength(line, font=f) / 2 + 34
    draw.rounded_rectangle((W / 2 - half, 460, W / 2 + half, 536), 16, fill=(27, 29, 36), outline=(62, 66, 80), width=2)
    draw.text((W / 2, 498), line, font=f, fill=(143, 214, 148), anchor="mm")
    return image


def start(folder):
    global frames, seconds, folder_, DESKTOP, LAPTOP, CARD
    folder_ = folder
    frames, seconds = zip(*((n, float(s)) for n, s in (line.split() for line in open(folder + "/frames.txt"))))
    DESKTOP, LAPTOP, CARD = desktop(), laptop(), card()


def shot(number):
    t = number / FPS
    if t >= END + 0.5:
        return CARD.tobytes()
    app = None
    if t >= UP:
        # The newest frame at this second.
        app = Image.open(folder_ + "/" + frames[max(0, bisect.bisect_right(seconds, t - UP) - 1)]).convert("RGB")
        if app.size != SCREEN:
            app = app.resize(SCREEN, Image.LANCZOS)     # a display that is not Retina gives half the size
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
    image = Image.new("RGB", (W, H), ROOM)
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
    # GitHub plays a GIF in a README, and not a video file from the repo.
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", film, "-filter_complex",
                    "fps=12,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle",
                    "-loop", "0", docs + "/jig-screen.gif"], check=True)

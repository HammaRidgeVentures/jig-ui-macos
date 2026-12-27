"""Makes docs/flying-workbenches.mp4 and docs/flying-workbenches.webp from the frames of `JigScreen --film <folder> --flying`.

    python3 scripts/flying-film.py <folder> <docs>

The story: the flock, one robot at work, its session needs you and its bench comes to you, you answer, and another
session finishes. Every frame is the app's own screen. This only moves the camera: it goes close to one robot,
comes back as that robot's bench comes to you, and goes close to the other robot before its session finishes.
The film's end fades into the frames from before its start, so it loops. Every color is changed to sRGB.
The times are the ones in Sources/JigScreen/FlyingFilm.swift.
"""
import glob
import io
import subprocess
import sys
import tempfile
from multiprocessing import Pool
from PIL import Image, ImageCms

W, H, FPS, LENGTH, LEAD = 1920, 1080, 30, 16.0, 0.5
SRGB = ImageCms.createProfile("sRGB")
# The camera: second, zoom (1 = the whole screen), and what it looks at. 0: the bench that asks. 1: the bench that
# finishes. A point: that place on the screen. None: the middle.
WAITS = (1180, 650)  # the bench that hovers, and the panel that says who waits
CAMERA = [
    (0.0, 1.0, None), (2.3, 1.0, None), (3.2, 2.0, 0), (5.0, 2.0, 0), (6.3, 1.35, WAITS), (9.0, 1.35, WAITS),
    (9.9, 1.0, None), (10.2, 1.0, None), (11.0, 1.7, 1), (14.3, 1.7, 1), (15.2, 1.0, None), (16.0, 1.0, None),
]


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def camera(t, places):
    """The zoom at second t, and the point in the middle of the picture. `places`: where the two benches are."""
    def point(at):
        if at is None:
            return W / 2, H / 2
        if isinstance(at, tuple):
            return at
        # A bench with its robot, its bubble and its name: its middle is a little over the bench's own.
        x, y, u = places[3 * at:3 * at + 3]
        return x, y - 38 * u
    for (t0, z0, at0), (t1, z1, at1) in zip(CAMERA, CAMERA[1:]):
        if t <= t1:
            p = ease((t - t0) / (t1 - t0))
            (x0, y0), (x1, y1) = point(at0), point(at1)
            return z0 + (z1 - z0) * p, x0 + (x1 - x0) * p, y0 + (y1 - y0) * p
    return 1.0, W / 2, H / 2


def start(folder):
    global frames, folder_
    folder_ = folder
    frames = {}
    for line in open(folder + "/frames.txt"):
        name, second, *places = line.split()
        frames[round(float(second) * FPS)] = (name, [float(v) for v in places])


def picture(number):
    """The app's frame `number` thirtieths of a second into the story, as the camera sees it at second t."""
    name, places = frames[number]
    image = Image.open(folder_ + "/" + name)
    profile = image.info.get("icc_profile")
    image = image.convert("RGB")
    zoom, cx, cy = camera(max(0, number) / FPS, places)
    if zoom > 1.001:
        k = image.width / W
        w, h = W / zoom, H / zoom
        left = min(W - w, max(0, cx - w / 2))
        top = min(H - h, max(0, cy - h / 2))
        image = image.resize((W, H), Image.LANCZOS, box=(left * k, top * k, (left + w) * k, (top + h) * k))
    else:
        image = image.resize((W, H), Image.LANCZOS)
    if profile:
        image = ImageCms.profileToProfile(image, ImageCms.ImageCmsProfile(io.BytesIO(profile)), SRGB)
    return image


def shot(number):
    t = number / FPS
    image = picture(number)
    if t > LENGTH - LEAD:
        # The end fades into the frames from before the start.
        image = Image.blend(image, picture(number - round(LENGTH * FPS)), ease((t - (LENGTH - LEAD)) / LEAD))
    return image.tobytes()


if __name__ == "__main__":
    folder, docs = sys.argv[1:3]
    film = docs + "/flying-workbenches.mp4"
    pipe = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
                             "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", film],
                            stdin=subprocess.PIPE)
    with Pool(6, start, (folder,)) as pool:
        for image in pool.imap(shot, range(int(LENGTH * FPS)), chunksize=4):
            pipe.stdin.write(image)
    pipe.stdin.close()
    if pipe.wait():
        sys.exit("ffmpeg could not make the video")
    # GitHub plays an animated WebP in a README, and not a video file from the repo.
    with tempfile.TemporaryDirectory() as stills:
        subprocess.run(["ffmpeg", "-v", "error", "-i", film, "-vf", "fps=15,scale=960:-1:flags=lanczos", stills + "/%04d.png"], check=True)
        subprocess.run(["img2webp", "-loop", "0", "-d", "67", "-lossy", "-q", "72", "-m", "4", *sorted(glob.glob(stills + "/*.png")),
                        "-o", docs + "/flying-workbenches.webp"], check=True, stdout=subprocess.DEVNULL)

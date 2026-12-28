"""Draws the README's pictures with `JigScreen --snapshot`, from the sample data and the photos in mock/photos.

    python3 scripts/pictures.py <JigScreen> <docs>

The four photos go into one picture, two by two, and two pictures of the flying workbenches into one, side by side.
The flying workbenches get a short moving picture too. Every color is changed to sRGB, so a browser shows what the app shows.
"""
import glob
import io
import os
import shutil
import subprocess
import sys
import tempfile
from PIL import Image, ImageCms

SRGB = ImageCms.createProfile("sRGB")


def picture(path, width=None, box=None):
    image = Image.open(path)
    profile = image.info.get("icc_profile")
    image = image.convert("RGB")
    if profile:
        image = ImageCms.profileToProfile(image, ImageCms.ImageCmsProfile(io.BytesIO(profile)), SRGB)
    if box:
        image = image.crop(box)
    if width:
        image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
    return image


jig, docs = sys.argv[1:3]
with tempfile.TemporaryDirectory() as shots:
    # The app shows a folder, so each photo gets its own.
    for n, photo in enumerate(sorted(glob.glob("mock/photos/*.jpg")), 1):
        os.mkdir(f"{shots}/{n}")
        shutil.copy(photo, f"{shots}/{n}")
    logo = ["--logo", "mock/your-logo.png"]
    wanted = {f"photo-{n}": ["--no-queue", "--clear", "--photos", f"{shots}/{n}", *logo] for n in (1, 2, 3, 4)}
    wanted["screen"] = ["--no-queue", "--photos", f"{shots}/2", *logo]
    wanted["screen-jig"] = ["--photos", f"{shots}/1", *logo]
    wanted["panel-12"] = ["--no-queue", "--agents", "12"]
    wanted["screen-12"] = ["--no-queue", "--clear", "--agents", "12", "--photos", f"{shots}/1", *logo]
    wanted["flying"] = ["--no-queue", "--clear", "--flying", "--at", "64", *logo]
    wanted["flying-waits"] = ["--no-queue", "--flying", "--at", "119", *logo]
    wanted["inbox"] = ["--inbox", "--size", "480x930"]
    wanted["hide-names"] = ["--photos", f"{shots}/3", "--hide-names", *logo]
    # Six seconds of the flying workbenches, 8 pictures a second.
    for n in range(48):
        wanted[f"flying-{n:02d}"] = ["--no-queue", "--clear", "--flying", "--size", "1280x800", "--at", str(1000 + n / 8)]
    runs = [subprocess.Popen([jig, "--snapshot", f"{shots}/{name}.png", *flags]) for name, flags in wanted.items()]
    if any([run.wait() for run in runs]):
        sys.exit("a picture could not be drawn")

    four = [picture(f"{shots}/photo-{n}.png", 1000) for n in (1, 2, 3, 4)]
    (w, h), gap = four[0].size, 20
    grid = Image.new("RGB", (2 * w + gap, 2 * h + gap), (255, 255, 255))
    for n, image in enumerate(four):
        grid.paste(image, (n % 2 * (w + gap), n // 2 * (h + gap)))
    grid.save(f"{docs}/photos.jpg", quality=86, optimize=True, progressive=True)
    frames = [picture(f"{shots}/flying-{n:02d}.png", 800) for n in range(48)]
    frames[0].save(f"{docs}/flying.webp", save_all=True, append_images=frames[1:], duration=125, loop=0, quality=72, method=6)
    two = [picture(f"{shots}/{name}.png", 1000) for name in ("flying", "flying-waits")]
    pair = Image.new("RGB", (2 * w + gap, two[0].height), (255, 255, 255))
    for n, image in enumerate(two):
        pair.paste(image, (n * (w + gap), 0))
    pair.save(f"{docs}/flying.jpg", quality=88, optimize=True, progressive=True)
    for name in ("screen", "screen-jig"):
        picture(f"{shots}/{name}.png", 1920).save(f"{docs}/{name}.png", optimize=True)
    picture(f"{shots}/screen-12.png", 1920).save(f"{docs}/screen-12.jpg", quality=88, optimize=True, progressive=True)
    picture(f"{shots}/hide-names.png", 1920).save(f"{docs}/hide-names.jpg", quality=88, optimize=True, progressive=True)
    picture(f"{shots}/inbox.png").save(f"{docs}/inbox.png", optimize=True)
    # The panel only, from a Retina picture.
    picture(f"{shots}/panel-12.png", box=(2150, 325, 2850, 1765)).save(f"{docs}/panel-12.png", optimize=True)

"""Pack RGB565 bird animation bundles for the HoloCubic player."""
import csv
import struct
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

PACKAGE = Path(__file__).parent / "package"
WIDTH = HEIGHT = 120


def frames(source):
    data = source.read_bytes()
    magic, version, count, w, h, _, index, _, total = struct.unpack_from("<I4H4I", data)
    if (magic, version, w, h, total) != (0x42495244, 1, WIDTH, HEIGHT, len(data)):
        raise ValueError(f"Invalid bundle: {source}")
    for i in range(count):
        start, size, _ = struct.unpack_from("<3I", data, index+12*i)
        fmt, _, fw, fh, _, _, n = struct.unpack_from("<IIHHIII", data, start)
        if (fmt, fw, fh, n, size) != (0x37000012, w, h, w*h*2, w*h*2+24):
            raise ValueError(f"Invalid frame {i} in {source}")
        yield np.frombuffer(data, "<u2", w*h, start+24).reshape(h,w)


def rgb(frame):
    channels = ((frame>>11)*255//31, ((frame>>5)&63)*255//63, (frame&31)*255//31)
    return Image.fromarray(np.stack(channels, axis=-1).astype("uint8"))


def enhance(frame, source):
    image = rgb(frame)
    # Near-black chroma-key residue is predominantly RGB(0,4,0) or (0,8,0).
    background = ((source >> 11) <= 1) & ((source & 31) <= 1) & (((source >> 5) & 63) <= 6)
    image = ImageEnhance.Color(image).enhance(1.20)
    image = image.point(CONTRAST_LUT * 3)
    image = image.filter(ImageFilter.UnsharpMask(radius=0.8, percent=50, threshold=3))
    pixels = np.asarray(image).astype("uint16")
    r, g, b = pixels.transpose(2, 0, 1)
    packed = ((r * 31 + 127) // 255 << 11) | ((g * 63 + 127) // 255 << 5) | ((b * 31 + 127) // 255)
    packed[background] = 0
    return packed.astype("<u2")


# Fixed S-curve so contrast stays consistent throughout an animation.
CONTRAST_LUT = [round(v + 0.18 * (v-127.5) * (1-abs(v-127.5)/127.5)) for v in range(256)]


def stable_pixels(frame, prev):
    # Compare with the last displayed pixel so small differences never accumulate.
    red = (frame>>11).astype("i2") - (prev>>11)
    green = ((frame>>5)&63).astype("i2") - ((prev>>5)&63)
    blue = (frame&31).astype("i2") - (prev&31)
    close = (abs(red)<=1) & (abs(green)<=1) & (abs(blue)<=1) & (frame != 0)
    return np.where(close, prev, frame).astype("<u2")


def pack(job):
    source, target = job
    prev = None
    prev_source = None
    count = 0
    with target.open("wb") as out:
        out.write(b"\0\0")
        for original in frames(source):
            frame = original if prev_source is None else stable_pixels(original, prev_source)
            prev_source = frame
            frame = enhance(frame, original)
            if prev is None:
                mode, block = 0, zlib.compress(frame.tobytes(), 6)
                if target.stem == "1001":
                    rgb(frame).resize((64,64), Image.Resampling.LANCZOS).save(PACKAGE/"main.png")
            else:
                frame = stable_pixels(frame, prev)
                deltas = (frame ^ prev, frame - prev)
                mode, block = min(((i,zlib.compress(d.tobytes(),6)) for i,d in enumerate(deltas,1)),
                                  key=lambda pair: len(pair[1]))
            out.write(struct.pack("<BH", mode, len(block)))
            out.write(block)
            prev = frame
            count += 1
        out.seek(0)
        out.write(struct.pack("<H", count))
    return count


if __name__ == "__main__":
    resources = Path(sys.argv[1])
    config = resources/"configs"/"bird_config.csv"
    (PACKAGE/"birds.csv").write_bytes(config.read_bytes())
    assets = PACKAGE/"birds"
    assets.mkdir(exist_ok=True)
    with config.open(encoding="utf-8-sig") as f:
        ids = [b["id"] for b in csv.DictReader(f, skipinitialspace=True)]
    jobs = [(resources/"birds"/i/"bundle.bin", assets/(i+".cbw")) for i in ids]
    with ProcessPoolExecutor(4) as workers:
        print(f"Packed {sum(workers.map(pack, jobs))} frames from {len(ids)} birds.")

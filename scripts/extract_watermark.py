#!/usr/bin/env python3
"""从微北洋截图中提取常驻全屏隐形水印（UID）。

用法：
    python scripts/extract_watermark.py <截图路径> [-o 输出目录]

依赖：
    - PNG 截图（Android / iOS 系统原生截屏）无需任何第三方依赖，Python 3 开箱即用；
    - 如需处理 JPG / WebP（如微信压缩图），安装 Pillow 即可：`pip install pillow`
      （可选安装 numpy 以进一步加速）。

会输出 3 张增强图：
  1. <stem>_highpass.png : 高通局部残差增强（通吃浅色/深色/彩色复杂页面，推荐先看这张）
  2. <stem>_light.png    : 高亮区域色阶拉伸（提取纯白/浅灰背景上的暗色水印）
  3. <stem>_dark.png     : 暗部区域色阶拉伸（提取纯黑/深灰背景上的亮色水印）
"""

from __future__ import annotations

import argparse
import struct
import zlib
from pathlib import Path

try:
    from PIL import Image, ImageFilter  # type: ignore
except ImportError:  # pragma: no cover
    Image = None
    ImageFilter = None

try:
    import numpy as np  # type: ignore
except ImportError:  # pragma: no cover
    np = None


# ---------------------------------------------------------------------------
# 零依赖 PNG 读写（纯标准库，支持 8-bit Gray / GrayA / RGB / RGBA）
# ---------------------------------------------------------------------------

_PNG_SIG = b"\x89PNG\r\n\x1a\n"


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def _read_png_grayscale(path: Path) -> tuple[int, int, bytes]:
    data = path.read_bytes()
    if not data.startswith(_PNG_SIG):
        raise SystemExit(
            f"当前环境未安装 Pillow，内置解码器仅支持 PNG 文件（{path.name} 不是 PNG）。\n"
            "请先安装 Pillow 后再处理 JPG/WebP：pip install pillow"
        )

    pos = 8
    width = height = bit_depth = color_type = 0
    idat_chunks: list[bytes] = []

    while pos + 8 <= len(data):
        length, chunk_type = struct.unpack(">I4s", data[pos : pos + 8])
        chunk_data = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, comp, flt, interlace = struct.unpack(
                ">IIBBBBB", chunk_data
            )
            if bit_depth != 8 or comp != 0 or flt != 0 or interlace != 0:
                raise SystemExit(
                    f"暂不支持该 PNG 格式（bit_depth={bit_depth}, interlace={interlace}），"
                    "请安装 Pillow 后重试：pip install pillow"
                )
        elif chunk_type == b"IDAT":
            idat_chunks.append(chunk_data)
        elif chunk_type == b"IEND":
            break

    bpp_map = {0: 1, 2: 3, 4: 2, 6: 4}
    if color_type not in bpp_map:
        raise SystemExit(
            f"暂不支持索引色 PNG（color_type={color_type}），请安装 Pillow 后重试：pip install pillow"
        )

    bpp = bpp_map[color_type]
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_chunks))

    gray = bytearray(width * height)
    prev = bytearray(stride)
    cur = bytearray(stride)
    idx = 0
    out_offset = 0

    for _ in range(height):
        ftype = raw[idx]
        idx += 1
        row_end = idx + stride
        scan = raw[idx:row_end]
        idx = row_end

        if ftype == 0:
            cur[:] = scan
        elif ftype == 1:
            for x in range(stride):
                left = cur[x - bpp] if x >= bpp else 0
                cur[x] = (scan[x] + left) & 0xFF
        elif ftype == 2:
            for x in range(stride):
                cur[x] = (scan[x] + prev[x]) & 0xFF
        elif ftype == 3:
            for x in range(stride):
                left = cur[x - bpp] if x >= bpp else 0
                cur[x] = (scan[x] + ((left + prev[x]) >> 1)) & 0xFF
        elif ftype == 4:
            for x in range(stride):
                left = cur[x - bpp] if x >= bpp else 0
                up = prev[x]
                up_left = prev[x - bpp] if x >= bpp else 0
                cur[x] = (scan[x] + _paeth(left, up, up_left)) & 0xFF
        else:
            raise SystemExit(f"未知的 PNG 滤镜类型: {ftype}")

        if color_type == 0:
            gray[out_offset : out_offset + width] = cur
        elif color_type == 4:
            gray[out_offset : out_offset + width] = cur[0::2]
        else:
            # RGB / RGBA -> 近似 Rec.601 灰度
            step = bpp
            for x in range(width):
                base = x * step
                gray[out_offset + x] = (
                    77 * cur[base] + 150 * cur[base + 1] + 29 * cur[base + 2]
                ) >> 8

        out_offset += width
        prev, cur = cur, prev

    return width, height, bytes(gray)


def _png_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + chunk_type + payload + struct.pack(">I", crc)


def _write_png_grayscale(path: Path, width: int, height: int, pixels: bytes) -> None:
    raw = bytearray((width + 1) * height)
    dst = 0
    for y in range(height):
        raw[dst] = 0  # Filter None
        src = y * width
        raw[dst + 1 : dst + 1 + width] = pixels[src : src + width]
        dst += width + 1

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    compressed = zlib.compress(bytes(raw), level=6)
    png_bytes = (
        _PNG_SIG
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", compressed)
        + _png_chunk(b"IEND", b"")
    )
    path.write_bytes(png_bytes)


def _stretch_window_bytes(pixels: bytes, low: int, high: int) -> bytes:
    span = max(1, high - low)
    lut = bytes(
        0 if v <= low else (255 if v >= high else int((v - low) * 255 / span))
        for v in range(256)
    )
    return pixels.translate(lut)


def _highpass_bytes_pure(
    width: int, height: int, pixels: bytes, radius: int = 12, gain: float = 28.0
) -> bytes:
    """使用二维积分图在 O(W*H) 内完成局部均值高通增强（零依赖）。"""
    w1 = width + 1
    integral = [0] * (w1 * (height + 1))

    for y in range(height):
        row_acc = 0
        src = y * width
        cur_row = (y + 1) * w1
        prev_row = y * w1
        for x in range(width):
            row_acc += pixels[src + x]
            integral[cur_row + x + 1] = integral[prev_row + x + 1] + row_acc

    out = bytearray(width * height)
    for y in range(height):
        y0 = 0 if y < radius else y - radius
        y1 = height if y + radius + 1 > height else y + radius + 1
        r0 = y0 * w1
        r1 = y1 * w1
        src = y * width
        dy = y1 - y0
        for x in range(width):
            x0 = 0 if x < radius else x - radius
            x1 = width if x + radius + 1 > width else x + radius + 1
            area = (x1 - x0) * dy
            s = (
                integral[r1 + x1]
                - integral[r0 + x1]
                - integral[r1 + x0]
                + integral[r0 + x0]
            )
            mean = s / area
            v = int(128.0 + (pixels[src + x] - mean) * gain)
            out[src + x] = 0 if v < 0 else (255 if v > 255 else v)
    return bytes(out)


# ---------------------------------------------------------------------------
# Pillow 加速路径（支持 PNG / JPG / WebP）
# ---------------------------------------------------------------------------


def _enhance_highpass_pil(
    gray: "Image.Image", radius: float = 10.0, gain: float = 28.0
) -> "Image.Image":
    blurred = gray.filter(ImageFilter.GaussianBlur(radius=radius))
    if np is not None:
        g = np.asarray(gray, dtype=np.float32)
        b = np.asarray(blurred, dtype=np.float32)
        out = np.clip(128.0 + (g - b) * gain, 0, 255).astype(np.uint8)
        return Image.fromarray(out, mode="L")

    g_bytes = gray.tobytes()
    b_bytes = blurred.tobytes()
    out_bytes = bytes(
        min(255, max(0, int(128 + (gv - bv) * gain)))
        for gv, bv in zip(g_bytes, b_bytes)
    )
    return Image.frombytes("L", gray.size, out_bytes)


def _stretch_window_pil(gray: "Image.Image", low: int, high: int) -> "Image.Image":
    span = max(1, high - low)
    lut = [
        0 if v <= low else (255 if v >= high else int((v - low) * 255 / span))
        for v in range(256)
    ]
    return gray.point(lut)


def extract(input_path: Path, output_dir: Path, gain: float = 28.0) -> list[Path]:
    output_dir.mkdir(parents=True, exist_ok=True)
    stem = input_path.stem

    highpass_path = output_dir / f"{stem}_highpass.png"
    light_path = output_dir / f"{stem}_light.png"
    dark_path = output_dir / f"{stem}_dark.png"

    if Image is not None:
        with Image.open(input_path) as img:
            gray = img.convert("L")
        _enhance_highpass_pil(gray, gain=gain).save(highpass_path)
        _stretch_window_pil(gray, 240, 255).save(light_path)
        _stretch_window_pil(gray, 0, 32).save(dark_path)
    else:
        width, height, pixels = _read_png_grayscale(input_path)
        _write_png_grayscale(
            highpass_path, width, height, _highpass_bytes_pure(width, height, pixels, gain=gain)
        )
        _write_png_grayscale(
            light_path, width, height, _stretch_window_bytes(pixels, 240, 255)
        )
        _write_png_grayscale(
            dark_path, width, height, _stretch_window_bytes(pixels, 0, 32)
        )

    return [highpass_path, light_path, dark_path]


def main() -> None:
    parser = argparse.ArgumentParser(description="提取微北洋截屏中的常驻隐形水印（UID）")
    parser.add_argument("image", type=Path, help="待提取的截图文件路径")
    parser.add_argument(
        "-o",
        "--output-dir",
        type=Path,
        default=None,
        help="输出目录（默认与原图同目录）",
    )
    parser.add_argument(
        "-g",
        "--gain",
        type=float,
        default=28.0,
        help="高通残差放大倍率（默认 28.0，压缩严重的图可适当调大到 40~60）",
    )
    args = parser.parse_args()

    input_path = args.image.resolve()
    if not input_path.is_file():
        raise SystemExit(f"找不到输入图片: {input_path}")

    out_dir = (args.output_dir or input_path.parent).resolve()
    written = extract(input_path, out_dir, gain=args.gain)
    print("已生成隐水印提取结果：")
    for p in written:
        print(f"  - {p}")


if __name__ == "__main__":
    main()

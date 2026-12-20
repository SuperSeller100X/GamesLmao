#!/usr/bin/env python3
"""Generate deterministic, tileable PBR material maps using only the Python stdlib."""
from __future__ import annotations

import math
import random
import struct
import zlib
from pathlib import Path

SIZE = 512
OUT = Path(__file__).resolve().parents[1] / "assets" / "materials"


def smooth(t: float) -> float:
    return t * t * (3.0 - 2.0 * t)


def lattice(x: float, y: float, scale: int, seed: int) -> float:
    x0, y0 = math.floor(x * scale), math.floor(y * scale)
    fx, fy = smooth(x * scale - x0), smooth(y * scale - y0)
    def cell(ix: int, iy: int) -> float:
        # Coordinate wrapping makes the fields tile seamlessly at the texture edge.
        h = (ix % scale) * 374761393 + (iy % scale) * 668265263 + seed * 1442695041
        h = (h ^ (h >> 13)) * 1274126177
        return ((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967295.0
    a = cell(x0, y0) * (1.0 - fx) + cell(x0 + 1, y0) * fx
    b = cell(x0, y0 + 1) * (1.0 - fx) + cell(x0 + 1, y0 + 1) * fx
    return a * (1.0 - fy) + b * fy


def fbm(x: float, y: float, seed: int, octaves: tuple[int, ...]) -> float:
    total = weight = 0.0
    for octave, grid in enumerate(octaves):
        amp = 0.52 ** octave
        total += lattice(x, y, grid, seed + octave * 31) * amp
        weight += amp
    return total / weight


def png(path: Path, width: int, height: int, channels: int, rows: list[bytes]) -> None:
    color_type = {1: 0, 3: 2, 4: 6}[channels]
    raw = b"".join(b"\0" + row for row in rows)
    def chunk(kind: bytes, body: bytes) -> bytes:
        data = kind + body
        return struct.pack(">I", len(body)) + data + struct.pack(">I", zlib.crc32(data) & 0xFFFFFFFF)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", width, height, 8, color_type, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def make_material(name: str, seed: int, style: str) -> None:
    albedo_rows: list[bytes] = []
    normal_rows: list[bytes] = []
    rough_rows: list[bytes] = []
    height_grid: list[list[float]] = []
    for py in range(SIZE):
        albedo = bytearray()
        normal = bytearray()
        rough = bytearray()
        height_row: list[float] = []
        v = py / SIZE
        for px in range(SIZE):
            u = px / SIZE
            broad = fbm(u, v, seed, (5, 11, 23, 47)) - 0.5
            fine = fbm(u, v, seed + 101, (37, 83, 167)) - 0.5
            micro = lattice(u, v, 997, seed + 211) - 0.5
            if style == "soil":
                height = broad * 0.42 + fine * 0.10 + micro * 0.035
                color = (76 + broad * 48 + fine * 26, 83 + broad * 40 + fine * 32, 59 + broad * 30 + fine * 18)
                r = 0.88 + fine * 0.08
            elif style == "bark":
                furrow = math.sin((u * 11.0 + broad * 1.8) * math.tau)
                height = broad * 0.12 + furrow * 0.075 + fine * 0.035
                color = (75 + broad * 35 + furrow * 17, 53 + broad * 27 + furrow * 14, 35 + broad * 22 + furrow * 10)
                r = 0.92 + fine * 0.045
            elif style == "foliage":
                fleck = lattice(u, v, 61, seed + 401)
                height = broad * 0.22 + fine * 0.15 + (fleck - 0.5) * 0.12
                color = (37 + broad * 22 + fine * 20 + (fleck - 0.5) * 28,
                         69 + broad * 32 + fine * 28 + (fleck - 0.5) * 39,
                         44 + broad * 18 + fine * 18 + (fleck - 0.5) * 23)
                r = 0.78 + broad * 0.08
            elif style == "rock":
                height = broad * 0.34 + fine * 0.15 + micro * 0.06
                color = (111 + broad * 48 + fine * 26, 108 + broad * 45 + fine * 23, 96 + broad * 42 + fine * 22)
                r = 0.82 + fine * 0.09
            elif style == "water":
                ripple = math.sin((u * 5.0 + v * 1.7 + broad * 0.5) * math.tau)
                height = broad * 0.08 + fine * 0.035 + ripple * 0.015
                color = (62 + broad * 14 + ripple * 4, 112 + broad * 19 + ripple * 6, 119 + broad * 18 + ripple * 8)
                r = 0.12 + fine * 0.025
            else:  # weathered cabin boards
                grain = math.sin((v * 8.0 + broad * 0.7) * math.tau)
                height = broad * 0.18 + fine * 0.08 + grain * 0.025
                color = (91 + broad * 30 + grain * 13, 68 + broad * 25 + grain * 11, 46 + broad * 20 + grain * 8)
                r = 0.91 + fine * 0.05
            # Finite differences produce tangent-space normals from the same height field.
            eps = 1.0 / SIZE
            dx = (fbm(u + eps, v, seed, (5, 11, 23, 47)) - fbm(u - eps, v, seed, (5, 11, 23, 47))) * 2.8
            dy = (fbm(u, v + eps, seed, (5, 11, 23, 47)) - fbm(u, v - eps, seed, (5, 11, 23, 47))) * 2.8
            nx, ny, nz = -dx, -dy, 1.0
            length = math.sqrt(nx * nx + ny * ny + nz * nz)
            normal.extend((round((nx / length * 0.5 + 0.5) * 255), round((ny / length * 0.5 + 0.5) * 255), round((nz / length * 0.5 + 0.5) * 255)))
            albedo.extend(max(0, min(255, round(c))) for c in color)
            rough.append(max(0, min(255, round(r * 255))))
            height_row.append(height)
        height_grid.append(height_row)
        albedo_rows.append(bytes(albedo))
        normal_rows.append(bytes(normal))
        rough_rows.append(bytes(rough))
    ao_rows: list[bytes] = []
    offsets = ((-3, 0), (3, 0), (0, -3), (0, 3), (-2, -2), (-2, 2), (2, -2), (2, 2))
    for y in range(SIZE):
        ao = bytearray()
        for x in range(SIZE):
            center = height_grid[y][x]
            neighbor_lift = 0.0
            for dx, dy in offsets:
                neighbor = height_grid[(y + dy) % SIZE][(x + dx) % SIZE]
                neighbor_lift += max(0.0, neighbor - center)
            cavity = neighbor_lift / len(offsets)
            ao.append(max(128, min(255, round((0.96 - cavity * 8.0) * 255))))
        ao_rows.append(bytes(ao))
    png(OUT / f"{name}_albedo.png", SIZE, SIZE, 3, albedo_rows)
    png(OUT / f"{name}_normal.png", SIZE, SIZE, 3, normal_rows)
    png(OUT / f"{name}_roughness.png", SIZE, SIZE, 1, rough_rows)
    png(OUT / f"{name}_ao.png", SIZE, SIZE, 1, ao_rows)


def make_grass_card() -> None:
    size = 256
    blades = []
    for i in range(11):
        base = 12 + i * 23
        tip = base + ((i * 37) % 71) - 35
        top = 16 + ((i * 29) % 106)
        bend = ((i * 17) % 37) - 18
        width = 5 + (i % 4)
        blades.append((base, tip, top, bend, width, i))
    rows = []
    for y in range(size):
        row = bytearray(size * 4)
        for x in range(size):
            chosen = None
            for base, tip, top, bend, width, idx in blades:
                if y < top:
                    continue
                t = (y - top) / max(1, size - top)
                center = tip + (base - tip) * t + math.sin(t * math.pi) * bend
                blade_width = max(0.35, width * (t ** 0.72))
                distance = abs(x - center)
                if distance <= blade_width:
                    edge = max(0.0, min(1.0, (blade_width - distance) * 2.0))
                    green = 67 + ((idx * 19 + int(t * 37)) % 47)
                    candidate = (27 + int(green * 0.45), green, 30 + int(green * 0.22), int(255 * edge))
                    if chosen is None or candidate[3] > chosen[3]:
                        chosen = candidate
            if chosen:
                off = x * 4
                row[off:off + 4] = bytes(chosen)
        rows.append(bytes(row))
    png(OUT / "grass_cards.png", size, size, 4, rows)


if __name__ == "__main__":
    materials = (("forest_floor", "soil"), ("bark", "bark"), ("canopy", "foliage"), ("granite", "rock"), ("weathered_wood", "wood"), ("water", "water"))
    for idx, (name, style) in enumerate(materials, 1):
        make_material(name, idx * 97, style)
        print(f"generated: {name}")
    make_grass_card()
    print("generated: grass_cards")

"""Build Room_1's 8px brick borders from the authored floor and border masks."""

import argparse
from collections import Counter
from copy import deepcopy
import json
from pathlib import Path
import re
import tempfile

from PIL import Image, ImageChops, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
ATLAS_PATH = "assets/tiles/wall/ghost_tutorial_bricks.png"
ATLAS_ID = "GhostTutorialBricks_8"
GRID = 8
COLUMNS = 24
DECODER = json.JSONDecoder()


def layer_image(level, layer, tilesets):
    source = Image.open(ROOT / tilesets[layer["__tilesetDefUid"]]["relPath"]).convert("RGBA")
    surface = Image.new("RGBA", (level["pxWid"], level["pxHei"]))
    grid = layer["__gridSize"]
    offset_x, offset_y = layer["__pxTotalOffsetX"], layer["__pxTotalOffsetY"]
    for tile in layer["autoLayerTiles"] + layer["gridTiles"]:
        sx, sy = tile["src"]
        x, y = tile["px"]
        piece = source.crop((sx, sy, sx + grid, sy + grid))
        if tile["f"] & 1:
            piece = piece.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if tile["f"] & 2:
            piece = piece.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        surface.alpha_composite(piece, (x + offset_x, y + offset_y))
    return surface


def masonry(floor, guide):
    opaque = Counter(pixel for pixel in floor.get_flattened_data() if pixel[3] == 255)
    margin, interior = sorted(color for color, _ in opaque.most_common(2))
    margin_mask = Image.new("L", floor.size)
    interior_mask = Image.new("L", floor.size)
    pixels = floor.get_flattened_data()
    margin_mask.putdata([255 if pixel == margin else 0 for pixel in pixels])
    interior_mask.putdata([255 if pixel == interior else 0 for pixel in pixels])
    # Only follow edges reachable from the old wall. Interior holes and the
    # dash gap are left as painted, even if they also have a dirt contour.
    near_old_wall = guide.getchannel("A").filter(ImageFilter.MaxFilter(41))
    near_ground = interior_mask.filter(ImageFilter.MaxFilter(23))
    work = ImageChops.multiply(ImageChops.multiply(margin_mask, near_old_wall), near_ground)
    boundary = work.getbbox()
    result = Image.new("RGBA", floor.size)
    if boundary is None:
        raise ValueError("No floor margin under the authored border")
    offsets = sorted(
        (dx * dx + dy * dy, dx, dy)
        for dx in range(-11, 12)
        for dy in range(-11, 12)
        if 0 < dx * dx + dy * dy <= 121
    )
    solid = interior_mask.load()
    candidate = work.load()
    target = result.load()
    x0, y0, x1, y1 = boundary
    r, g, b, _ = interior
    for y in range(y0, y1):
        for x in range(x0, x1):
            if not candidate[x, y]:
                continue
            for distance, dx, dy in offsets:
                sx, sy = x + dx, y + dy
                if 0 <= sx < floor.width and 0 <= sy < floor.height and solid[sx, sy]:
                    break
            else:
                continue
            horizontal = abs(dy) >= abs(dx)
            width = 11 if horizontal and dy < 0 else 9
            if distance > width * width:
                continue
            depth = round(distance ** 0.5)
            along = x if horizontal else y
            course = (depth - 1) // 5
            joint = (along + course * 7) % 14
            brick = (along + course * 7) // 14
            shift = (brick * 7 + course * 11) % 9 - 4
            light = 34 + shift * 2
            if joint == 0 or depth == 6:
                light = 13
            elif depth == width:
                light = 10
            elif depth in (1, 7):
                light = 51 + shift
            elif joint == 1:
                light = 41 + shift
            elif (x * 17 + y * 13) % 23 == 0:
                light -= 9
            target[x, y] = (r + light, g + light + 6, b + light + 8, 255)
    return result


def build_atlas(level, layer, rim):
    # Editor stamps show complete horizontal, vertical, and corner shapes.
    samples = [
        (64, 368, 32, 16), (48, 400, 16, 32),
        (48, 368, 24, 24), (232, 512, 24, 24),
        (288, 576, 32, 16), (816, 384, 16, 32),
    ]
    atlas = Image.new("RGBA", (COLUMNS * GRID, 80))
    selections = []
    for index, (x, y, width, height) in enumerate(samples):
        sx = index % 3 * 48
        sy = index // 3 * 40
        piece = rim.crop((x, y, x + width, y + height))
        if piece.getbbox() is None:
            continue
        atlas.paste(piece, (sx, sy))
        ids = [
            (cy + sy // GRID) * COLUMNS + cx + sx // GRID
            for cy in range(height // GRID)
            for cx in range(width // GRID)
        ]
        selections.append({"ids": ids, "mode": "Stamp"})

    tiles = []
    images = []
    ids_by_image = {}
    for y in range(0, level["pxHei"], GRID):
        for x in range(0, level["pxWid"], GRID):
            piece = rim.crop((x, y, x + GRID, y + GRID))
            if piece.getbbox() is None:
                continue
            signature = piece.tobytes()
            if signature not in ids_by_image:
                ids_by_image[signature] = len(images)
                images.append(piece)
            index = ids_by_image[signature]
            source_y = atlas.height + index // COLUMNS * GRID
            source_x = index % COLUMNS * GRID
            tiles.append({
                "px": [x, y], "src": [source_x, source_y], "f": 0, "t": source_y // GRID * COLUMNS + index % COLUMNS,
                "d": [y // GRID * layer["__cWid"] + x // GRID], "a": 1,
            })
    packed = Image.new("RGBA", (atlas.width, atlas.height + (len(images) + COLUMNS - 1) // COLUMNS * GRID))
    packed.paste(atlas)
    for index, piece in enumerate(images):
        packed.paste(piece, (index % COLUMNS * GRID, atlas.height + index // COLUMNS * GRID))
    return packed, tiles, selections


def field_span(source, key):
    start = re.search(rf'"{re.escape(key)}":\s*', source).end()
    _, length = DECODER.raw_decode(source[start:])
    return start, start + length


def replace_field(source, key, replacement):
    start, end = field_span(source, key)
    return source[:start] + replacement + source[end:]


def source_axis(length, setbacks):
    """Map placed cells back to whole atlas tiles, repeating tiles on longer runs."""
    anchors = [(0, 0), *setbacks, (length, 0)]
    result = []
    for (start, shift), (end, next_shift) in zip(anchors, anchors[1:]):
        left, right = start + shift, end + next_shift
        for position in range(left, right, GRID):
            progress = (position - left) / (right - left)
            result.append((position, round((start + progress * (end - start)) / GRID) * GRID))
    return result


def set_back_placements(level, layer, tiles):
    # Recess Room_1's three platforms and the corridor around the dash gap.
    horizontal = source_axis(level["pxWid"], [
        (48, -8), (64, -8), (232, 8), (248, 8), (456, -8), (480, -8),
        (808, 8), (832, 8), (888, 0), (952, 0), (1008, -8), (1024, -8),
        (1184, 8), (1200, 8),
    ])
    vertical = source_axis(level["pxHei"], [
        (192, -8), (208, -8), (272, -8), (288, -8), (328, 8), (344, 8),
        (368, -8), (392, -8), (416, 8), (432, 8), (512, -8), (536, -8),
        (576, 8), (592, 8),
    ])
    source = {tuple(tile["px"]): tile for tile in tiles}
    placed = []
    for y, sy in vertical:
        for x, sx in horizontal:
            tile = source.get((sx, sy))
            if tile is not None:
                placed.append(dict(tile, px=[x, y], d=[y // GRID * layer["__cWid"] + x // GRID]))
    return placed


def register(source, level, definition, tiles):
    start, end = field_span(source, "tilesets")
    before = source[start:end - 1].rstrip()
    indent = re.search(r'(?m)^([\t ]*)"uid":', source[start:end])[1][:-1]
    entry = json.dumps(definition, ensure_ascii=False, indent="\t")
    entry = "\n".join(indent + line for line in entry.splitlines())
    source = source[:start] + before + ",\n" + entry + "\n" + indent[:-1] + source[end-1:]
    token = f'"identifier": "{level["identifier"]}"'
    border_at = source.index('"__identifier": "Borders"', source.index(token))
    left = source.rindex("{", 0, border_at)
    _, length = DECODER.raw_decode(source[left:])
    original = source[left:left + length]
    updated = original
    for key, value in (
        ("__tilesetDefUid", definition["uid"]),
        ("__tilesetRelPath", definition["relPath"]),
        ("overrideTilesetUid", definition["uid"]),
    ):
        updated = replace_field(updated, key, json.dumps(value))
    tile_indent = re.search(r'(?m)^([\t ]*)"gridTiles":', updated)[1]
    tile_lines = [tile_indent + "\t" + json.dumps(tile, ensure_ascii=False) for tile in tiles]
    updated = replace_field(updated, "gridTiles", "[\n" + ",\n".join(tile_lines) + "\n" + tile_indent + "]")
    source = source[:left] + updated + source[left + length:]
    return replace_field(source, "nextUid", str(definition["uid"] + 1))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Write the PNG and the Room_1 layer")
    parser.add_argument("--preview", type=Path, help="Save a map preview without changing the project")
    options = parser.parse_args()
    project = ROOT / "monster_booster.ldtk"
    original = project.read_bytes()
    source = original.decode("utf-8").replace("\r\n", "\n")
    data = json.loads(source)
    level = next(item for item in data["levels"] if item["identifier"] == "Room_1")
    layers = {item["__identifier"]: item for item in level["layerInstances"]}
    border = layers["Borders"]
    definitions = {item["uid"]: item for item in data["defs"]["tilesets"]}
    template = definitions[border["__tilesetDefUid"]]
    if template["identifier"] == ATLAS_ID:
        print("Room_1 already uses " + ATLAS_ID)
        return
    if template["identifier"] != "Borders_8" or border["__gridSize"] != GRID or border["__pxTotalOffsetX"] or border["__pxTotalOffsetY"]:
        raise ValueError("Expected Room_1's authored Borders_8 layer without offsets")
    floor = layer_image(level, layers["Floor"], definitions)
    rim = masonry(floor, layer_image(level, border, definitions))
    atlas, tiles, selections = build_atlas(level, border, rim)
    tiles = set_back_placements(level, border, tiles)
    definition = deepcopy(template)
    definition.update(
        identifier=ATLAS_ID, uid=data["nextUid"], relPath=ATLAS_PATH, pxWid=atlas.width, pxHei=atlas.height,
        __cWid=atlas.width // GRID, __cHei=atlas.height // GRID, savedSelections=selections,
        customData=[{"tileId": stamp["ids"][0], "data": '{"collision":"opaque_alpha","layer":"Borders"}'} for stamp in selections],
        cachedPixelData=None,
    )
    if options.preview:
        preview = Image.new("RGBA", floor.size, (18, 14, 21, 255))
        preview.alpha_composite(floor)
        for tile in tiles:
            x, y = tile["src"]
            preview.alpha_composite(atlas.crop((x, y, x + GRID, y + GRID)), tuple(tile["px"]))
        preview.save(options.preview)
    if options.apply:
        revised = register(source, level, definition, tiles)
        expected = deepcopy(data)
        expected["defs"]["tilesets"].append(definition)
        expected["nextUid"] += 1
        target = next(item for item in expected["levels"] if item["identifier"] == "Room_1")
        next(item for item in target["layerInstances"] if item["__identifier"] == "Borders").update(
            __tilesetDefUid=definition["uid"], __tilesetRelPath=ATLAS_PATH,
            overrideTilesetUid=definition["uid"], gridTiles=tiles,
        )
        if json.loads(revised) != expected or project.read_bytes() != original:
            raise ValueError("Unexpected LDtk changes")
        backup = ROOT / "tmp" / "godot-path-qa" / "ghost-borders-before.ldtk"
        backup.parent.mkdir(parents=True, exist_ok=True)
        backup.write_bytes(original)
        atlas.save(ROOT / ATLAS_PATH)
        if b"\r\n" in original:
            revised = revised.replace("\n", "\r\n")
        with tempfile.NamedTemporaryFile(mode="wb", dir=project.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(revised.encode("utf-8"))
        try:
            if project.read_bytes() != original:
                raise ValueError("LDtk changed while generating the atlas")
            temporary.replace(project)
        finally:
            temporary.unlink(missing_ok=True)
    print(f"{len(tiles)} placed tiles, {len(selections)} editor stamps, PNG {atlas.width}x{atlas.height}")


if __name__ == "__main__":
    main()

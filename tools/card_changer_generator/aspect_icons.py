"""Preview and export the three hand-drawn, transparent 32 px aspect icons."""

import argparse
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFilter


SIZE = 32
EXPORT_DIR = Path(__file__).resolve().parents[2] / "output" / "card_aspect_icons"
PALETTE = {
    "manifestacao": ("Manifestação", "#F3A15B", "#FFDA9B", "#BA653E"),
    "infusao": ("Infusão", "#C69AF2", "#F0D9FF", "#8658B3"),
    "mutacao": ("Mutação", "#66C9BD", "#BCF1DF", "#3D857F"),
}
OUTLINE = "#2A2034"


def fireball(paint, main, light, shade):
    # A compact head leads a narrow diagonal flame and two separate streaks.
    paint.polygon(
        [(4, 27), (11, 19), (15, 14), (16, 9), (19, 6), (24, 5),
         (27, 6), (29, 9), (29, 12), (27, 15), (24, 17), (19, 17),
         (16, 19), (12, 22), (8, 24)],
        fill=main,
    )
    paint.polygon([(11, 22), (16, 17), (19, 15), (23, 15), (27, 13),
                   (27, 15), (24, 17), (19, 17), (16, 19), (12, 22)],
                  fill=shade)
    paint.polygon([(19, 10), (21, 8), (25, 7), (26, 8), (22, 9), (20, 11)],
                  fill=light)
    paint.line([(3, 20), (10, 13)], fill=main)
    paint.line([(10, 28), (17, 21)], fill=main)


def star(paint, main, light, shade):
    # Distances from the half-pixel center keep every tip identical at 32 px.
    tip_widths = (12, 9, 7, 5, 4, 3, 2, 2, 1, 1, 0, 0, 0)
    for y in range(SIZE):
        for x in range(SIZE):
            diagonal, axis = sorted((abs(2 * x + 1 - SIZE) // 2, abs(2 * y + 1 - SIZE) // 2))
            if axis >= len(tip_widths) or diagonal > tip_widths[axis]:
                continue
            color = main
            if axis + diagonal <= 4:
                color = light
            elif 0 < diagonal == tip_widths[axis]:
                color = shade
            paint.point((x, y), fill=color)


def branches(paint, main, light, shade):
    # Three upward paths share a single trunk and have separate rune tips.
    for path in [
        [(16, 28), (16, 6)],
        [(16, 21), (11, 21), (7, 17), (7, 12)],
        [(16, 21), (21, 21), (25, 17), (25, 12)],
    ]:
        paint.line(path, fill=main, width=3)
    for x, y in [(7, 10), (16, 6), (25, 10)]:
        paint.polygon([(x, y - 3), (x + 3, y), (x, y + 3), (x - 3, y)],
                      fill=main)
        paint.point((x, y - 1), fill=light)
    paint.line([(15, 9), (15, 18)], fill=light, width=1)
    paint.line([(17, 22), (17, 28)], fill=shade, width=1)
    paint.point((16, 20), fill=light)


SHAPES = (fireball, star, branches)


def build_icons():
    icons = {}
    for (id_, (_, main, light, shade)), shape in zip(PALETTE.items(), SHAPES):
        glyph = Image.new("RGBA", (SIZE, SIZE))
        shape(ImageDraw.Draw(glyph), main, light, shade)
        mask = glyph.getchannel("A").filter(ImageFilter.MaxFilter(3))
        icon = Image.new("RGBA", glyph.size, OUTLINE)
        icon.putalpha(mask)
        icon.alpha_composite(glyph)
        icons[id_] = icon
    return icons


def export(icons, destination):
    destination.mkdir(parents=True, exist_ok=True)
    for id_, icon in icons.items():
        icon.save(destination / f"{id_}.png")


def preview(icons, destination):
    import tkinter as tk
    from tkinter import filedialog

    from PIL import ImageTk

    window = tk.Tk()
    window.title("Ícones dos aspectos · Monster Booster")
    window.configure(bg="#211929")
    bg = "#211929"
    status = tk.StringVar(value="PNG RGBA · 32 × 32")
    previews = []
    for column, (id_, (label, color, *_)) in enumerate(PALETTE.items()):
        panel = tk.Frame(window, bg="#30243A", padx=18, pady=12)
        panel.grid(row=0, column=column, padx=8, pady=(12, 0), sticky="nsew")
        tk.Label(panel, text=label, font=("Segoe UI", 12, "bold"), fg=color,
                 bg=panel["bg"]).pack()
        large = icons[id_].resize((160, 160), Image.Resampling.NEAREST)
        for image in (large, icons[id_]):
            previews.append(ImageTk.PhotoImage(image))
            tk.Label(panel, image=previews[-1], bg=panel["bg"]).pack(pady=5)
        tk.Label(panel, text=color, fg="#F5E9F8", bg=panel["bg"],
                 font=("Consolas", 11)).pack()

    def save():
        folder = filedialog.askdirectory(title="Exportar PNGs", initialdir=destination)
        if folder:
            export(icons, Path(folder))
            status.set(f"Três ícones exportados em {folder}")

    tk.Button(window, text="Exportar 3 PNGs", command=save).grid(
        row=1, column=0, columnspan=3, pady=(12, 4))
    tk.Label(window, textvariable=status, fg="#F5E9F8", bg=bg).grid(
        row=2, column=0, columnspan=3, pady=(0, 12))
    window.mainloop()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=EXPORT_DIR)
    parser.add_argument("--preview", action="store_true", help="Open the visual preview.")
    args = parser.parse_args()
    icons = build_icons()
    for id_, icon in icons.items():
        pixels = icon.get_flattened_data()
        assert icon.mode == "RGBA" and icon.size == (SIZE, SIZE)
        assert {pixel[3] for pixel in pixels} == {0, 255}
        assert ImageColor.getcolor(PALETTE[id_][1], "RGBA") in pixels
    if args.preview:
        preview(icons, args.out)
    else:
        export(icons, args.out)
        print(f"3 PNGs · 32 × 32 · {args.out.resolve()}")


if __name__ == "__main__":
    main()

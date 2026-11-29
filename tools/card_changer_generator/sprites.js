"use strict";

const CardChangerSprites = (() => {
  const states = ["normal", "hover", "pressed", "disabled"];
  const palette = {
    shadow: "#161019", depth: "#251b2c", outline: "#48364d",
    edge: "#745a7b", light: "#987598", ivory: "#eee0cc",
    rose: "#e292c6", glow: "#f9b5d9",
  };
  const buttonPalettes = {
    normal:   { face: "#483255", edge: "#82618c", top: "#aa80b0", mark: palette.ivory },
    hover:    { face: "#62426f", edge: "#b583bc", top: "#dfa8df", mark: "#fff1d7" },
    pressed:  { face: "#35233e", edge: "#765083", top: "#99699e", mark: "#f3c6e5" },
    disabled: { face: "#2c2532", edge: "#514657", top: "#67566b", mark: "#8b7d8c" },
  };

  function pixel(ctx, color, x, y, width = 1, height = 1) {
    ctx.fillStyle = color;
    ctx.fillRect(x, y, width, height);
  }

  function cutRect(ctx, color, x, y, width, height, cut) {
    for (let row = 0; row < height; row++) {
      const inset = Math.max(0, cut - Math.min(row, height - 1 - row));
      pixel(ctx, color, x + inset, y + row, width - inset * 2, 1);
    }
  }

  function frame(ctx, w, h, cut, edge, fill) {
    cutRect(ctx, palette.shadow, 0, 1, w, h - 1, cut);
    cutRect(ctx, edge, 0, 0, w, h - 2, cut);
    cutRect(ctx, palette.depth, 1, 1, w - 2, h - 4, cut);
    cutRect(ctx, palette.outline, 2, 2, w - 4, h - 6, cut - 1);
    cutRect(ctx, fill, 3, 3, w - 6, h - 8, cut - 1);
    pixel(ctx, palette.light, cut + 1, 0, w - (cut + 1) * 2);
  }

  function pocket(ctx, w, h, selected) {
    const border = selected ? palette.rose : palette.edge;
    frame(ctx, w, h, 5, border, "#211829");
    for (const x of [6, w - 10]) {
      for (const y of [6, h - 12]) {
        pixel(ctx, selected ? palette.glow : palette.light, x, y, 4);
        pixel(ctx, border, x + (x === 6 ? 0 : 3), y, 1, 3);
      }
    }
    if (selected) pixel(ctx, palette.glow, 11, 1, w - 22);
  }

  function sleeve(ctx, w, h) {
    frame(ctx, w, h, 4, "#856f8a", "#312638");
    // The center remains clear for the existing card graphic.
    ctx.clearRect(5, 5, w - 10, h - 11);
    for (let x = 7; x <= w - 8; x += 3) {
      pixel(ctx, "#9c819e", x, 2);
      pixel(ctx, "#66586f", x, h - 4);
    }
    pixel(ctx, "#aa93ad", 4, 6, 1, h - 14);
  }

  function pages(ctx, w, h, mirror) {
    if (mirror) {
      ctx.translate(w, 0);
      ctx.scale(-1, 1);
    }
    for (let i = 0; i < 5; i++) {
      const x = i * 4;
      const y = (4 - i) * 3;
      cutRect(ctx, palette.shadow, x, y, w - x, h - y * 2, 4);
      cutRect(ctx, i === 4 ? "#695571" : "#54445c", x + 1, y + 1, w - x - 1, h - y * 2 - 2, 4);
      cutRect(ctx, "#2d2232", x + 2, y + 2, w - x - 2, h - y * 2 - 4, 3);
      pixel(ctx, "#392b41", x + 3, y + 7, 1, h - y * 2 - 14);
    }
  }

  function button(ctx, w, h, state, symbol) {
    const colors = buttonPalettes[state];
    cutRect(ctx, palette.shadow, 0, 2, w, h - 2, 3);
    cutRect(ctx, colors.edge, 0, 0, w, h - 2, 3);
    cutRect(ctx, colors.face, 1, 1, w - 2, h - 4, 3);
    pixel(ctx, colors.top, 4, 1, w - 8);
    pixel(ctx, palette.depth, 4, h - 4, w - 8);
    const centerX = Math.floor(w / 2) - 1;
    const centerY = Math.floor(h / 2) - 1 + +(state === "pressed");
    if (symbol === "left" || symbol === "right") {
      const direction = symbol === "left" ? 1 : -1;
      for (let y = -3; y <= 3; y++) {
        pixel(ctx, colors.mark, centerX + (Math.abs(y) - 1) * direction, centerY + y, 2);
      }
    }
    if (symbol === "close") {
      for (let offset = -3; offset <= 3; offset++) {
        pixel(ctx, colors.mark, centerX + offset, centerY + offset, 2);
        pixel(ctx, colors.mark, centerX - offset, centerY + offset, 2);
      }
    }
  }

  const assets = {
    plaque:            { title: "Placa de título",      size: [78, 15],   draw: (c, w, h) => frame(c, w, h, 4, "#725977", "#302237") },
    equipped_frame:    { title: "Quadro de equipadas",  size: [207, 131], draw: (c, w, h) => frame(c, w, h, 6, palette.edge, "#2d2233") },
    collection_frame:  { title: "Quadro da coleção",    size: [194, 151], draw: (c, w, h) => frame(c, w, h, 6, palette.edge, "#2b2030") },
    slot:              { title: "Slot equipado",      size: [57, 92],   draw: (c, w, h) => pocket(c, w, h, false) },
    slot_selected:     { title: "Slot selecionado",    size: [57, 92],   draw: (c, w, h) => pocket(c, w, h, true) },
    card_sleeve:       { title: "Bolsa da carta",       size: [68, 105],  draw: sleeve },
    pages_left:        { title: "Páginas à esquerda",  size: [32, 100],  draw: (c, w, h) => pages(c, w, h, false) },
    pages_right:       { title: "Páginas à direita",   size: [32, 100],  draw: (c, w, h) => pages(c, w, h, true) },
    arrow_left:        { title: "Seta esquerda",       size: [18, 21],   draw: (c, w, h, s) => button(c, w, h, s, "left"), states },
    arrow_right:       { title: "Seta direita",        size: [18, 21],   draw: (c, w, h, s) => button(c, w, h, s, "right"), states },
    equip_button:      { title: "Botão Equipar",       size: [46, 17],   draw: button, states },
    close_button:      { title: "Botão Fechar",        size: [16, 15],   draw: (c, w, h, s) => button(c, w, h, s, "close"), states },
    scroll_track:      { title: "Trilho de rolagem",   size: [91, 5],    draw: (c, w) => {
      pixel(c, "#1c1321", 0, 1, w, 3);
      pixel(c, "#96729e", 1, 2, w - 2);
      pixel(c, palette.light, 0, 0, 2, 5);
      pixel(c, palette.light, w - 2, 0, 2, 5);
    } },
    scroll_thumb:      { title: "Cursor da rolagem",   size: [16, 9],    draw: button, states },
  };

  const cache = new Map();
  function render(id, state = "normal") {
    const asset = assets[id];
    const key = asset.states ? id + "_" + state : id;
    if (cache.has(key)) return cache.get(key);
    const canvas = document.createElement("canvas");
    [canvas.width, canvas.height] = asset.size;
    asset.draw(canvas.getContext("2d"), canvas.width, canvas.height, state);
    const result = { filename: key + ".png", canvas, url: canvas.toDataURL("image/png") };
    cache.set(key, result);
    return result;
  }

  return { assets, render };
})();

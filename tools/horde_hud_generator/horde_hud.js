"use strict";

const colors = {
  shadow: "#160f19", track: "#251824", outline: "#4b354f", lilac: "#97719b",
  bevel: "#c49ac4", goldDark: "#a4532a", gold: "#efa32f", goldBright: "#ffc559",
  gleam: "#fff1bb", wine: "#52192d",
};

function pixels(ctx, color, x, y, width = 1, height = 1) {
  if (width <= 0) return;
  ctx.fillStyle = color;
  ctx.fillRect(x, y, width, height);
}

function bevel(ctx, color, x, y, width, height, cut) {
  for (let row = 0; row < height; row++) {
    const inset = Math.max(0, cut - Math.min(row, height - 1 - row));
    pixels(ctx, color, x + inset, y + row, width - 2 * inset);
  }
}

function diamond(ctx, color, cx, cy, radius) {
  for (let row = -radius; row <= radius; row++) {
    const span = radius - Math.abs(row);
    pixels(ctx, color, cx - span, cy + row, 2 * span + 1);
  }
}

function fill(ctx, width, height, top, body) {
  bevel(ctx, colors.goldDark, 0, 0, width, height, 2);
  bevel(ctx, body, 1, 0, width - 2, height - 1, 2);
  pixels(ctx, top, 3, 0, width - 6);
}

const pieces = {
  horde_track: [184, 13, "Moldura e trilho", (ctx, w) => {
    bevel(ctx, colors.shadow, 0, 1, w, 12, 5);
    bevel(ctx, colors.lilac, 0, 0, w, 11, 5);
    bevel(ctx, colors.outline, 1, 1, w - 2, 9, 4);
    bevel(ctx, colors.track, 3, 2, w - 6, 7, 3);
    pixels(ctx, colors.bevel, 6, 0, w - 12);
  }],
  horde_fill_charge: [176, 6, "Preenchimento da preparação",
    (ctx, w, h) => fill(ctx, w, h, colors.gleam, colors.goldBright)],
  horde_fill_combat: [176, 6, "Preenchimento do combate",
    (ctx, w, h) => fill(ctx, w, h, colors.goldBright, colors.gold)],
  horde_charge_tip: [9, 8, "Brilho da borda em movimento", ctx => {
    for (let y = 1; y <= 6; y++) {
      const inset = Math.min(y - 1, 6 - y);
      pixels(ctx, colors.goldBright, 2 + inset, y, 3);
      pixels(ctx, colors.gleam, 4 + inset, y);
    }
    pixels(ctx, colors.gleam, 7, 3, 2);
    pixels(ctx, colors.gleam, 7, 4);
  }],
  horde_altar_badge: [17, 18, "Emblema do altar", ctx => {
    diamond(ctx, colors.shadow, 8, 9, 8);
    diamond(ctx, colors.gold, 8, 8, 7);
    diamond(ctx, colors.wine, 8, 8, 6);
    bevel(ctx, colors.goldBright, 5, 4, 7, 9, 1);
    pixels(ctx, colors.wine, 6, 5, 5, 7);
    diamond(ctx, colors.gleam, 8, 8, 1);
  }],
  horde_elite_marker: [11, 11, "Marcador de elite", ctx => {
    diamond(ctx, colors.shadow, 5, 5, 5);
    diamond(ctx, colors.gold, 5, 5, 4);
    diamond(ctx, colors.wine, 5, 5, 3);
    pixels(ctx, colors.gleam, 5, 4, 1, 3);
  }],
};

const stage = document.querySelector(".stage");
const gallery = document.querySelector("#pieces");
const label = document.querySelector("#label");
const sprites = {};
for (const [id, [width, height, title, draw]] of Object.entries(pieces)) {
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  draw(canvas.getContext("2d"), width, height);
  const url = canvas.toDataURL("image/png");
  const image = document.createElement("img");
  image.src = url;
  image.alt = "";
  image.style.width = width / 4.8 + "%";
  image.style.height = height / 2.7 + "%";
  stage.append(image);
  sprites[id] = image;
  const link = document.createElement("a");
  link.href = url;
  link.download = id + ".png";
  link.textContent = title;
  gallery.append(link);
}

function place(id, x, y) {
  sprites[id].style.left = x / 4.8 + "%";
  sprites[id].style.top = y / 2.7 + "%";
}

place("horde_track", 148, 33);
place("horde_altar_badge", 231.5, 1);
place("horde_elite_marker", 190.5, 42);
place("horde_fill_charge", 152, 35);
place("horde_fill_combat", 152, 35);

function show(state, remaining) {
  const charging = state === "charge";
  label.textContent = charging ? "PREPARAÇÃO" : "HORDA";
  sprites.horde_fill_charge.hidden = !charging;
  sprites.horde_fill_combat.hidden = charging;
  const remainingPixels = Math.round(176 * remaining);
  const sprite = charging ? sprites.horde_fill_charge : sprites.horde_fill_combat;
  sprite.style.clipPath = `inset(0 ${(176 - remainingPixels) / 1.76}% 0 0)`;
  sprites.horde_charge_tip.hidden = !charging || remainingPixels < 4 || remainingPixels >= 174;
  place("horde_charge_tip", 152 + remainingPixels - 6, 34);
  sprites.horde_elite_marker.hidden = state !== "combat";
}

let animation = 0;
const states = { charge: 0.55, start: 1, combat: 0.30 };
for (const button of document.querySelectorAll("[data-state]")) {
  button.addEventListener("click", () => {
    cancelAnimationFrame(animation);
    show(button.dataset.state, states[button.dataset.state]);
  });
}
document.querySelector("#replay").addEventListener("click", () => {
  cancelAnimationFrame(animation);
  const started = performance.now();
  function advance(now) {
    const elapsed = now - started;
    if (elapsed < 1400) show("charge", elapsed / 1400);
    else if (elapsed < 1850) show("start", 1);
    else if (elapsed < 5750) {
      const progress = (elapsed - 1850) / 3900;
      const ofHorde = Math.floor(progress * 7) / 7;
      show("combat", 1 - 0.75 * Math.pow(ofHorde, 1.35));
    } else if (elapsed < 6700) {
      show("combat", 0.25);
    } else {
      show("cleared", Math.max(0, 0.25 * (1 - (elapsed - 6700) / 180)));
    }
    if (elapsed < 6880) animation = requestAnimationFrame(advance);
  }
  animation = requestAnimationFrame(advance);
});
show("charge", states.charge);

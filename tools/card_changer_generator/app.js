"use strict";

const { assets, render } = CardChangerSprites;
const source = "../../assets/";
const stage = document.querySelector("#stage");
const aspectNames = ["Manifestação", "Infusão", "Mutação"];
const cardFaces = ["manifestacao", "infusao", "mutacao"];
const collection = [
  { name: "Gotas de Slime", aspect: 0, description: "Uma gota explode ao atingir o primeiro inimigo." },
  { name: "Núcleo de Golem", aspect: 1, description: "Abates geram explosões que podem se propagar." },
  { name: "Chão Carnívoro", aspect: 2, description: "O chão se abre sob os inimigos e os morde." },
  { name: "Prisma Fendido", aspect: 0, description: "Um cristal se divide em dois estilhaços durante o voo." },
  { name: "Núcleo de Gelo", aspect: 1, description: "Espinhos brotam do chão e congelam inimigos." },
  { name: "Espada do Herói", aspect: 2, description: "A espada possuída persegue monstros por conta própria." },
];
const equipped = collection.slice(0, 3);
let pageIndex = 3;

// Logical pixels in a 480 × 270 menu. These positions also travel in the ZIP.
const layout = {
  equipped_frame: [27, 80], collection_frame: [253, 72],
  equipped_title: [91, 58], collection_title: [311, 51],
  slots: [[37, 96], [102, 96], [167, 96]],
  card_sleeve: [317, 86], card_preview: [323, 91, 56, 94],
  slot_card_inset: [5, 5, 47, 79], pages_left: [291, 89], pages_right: [379, 89],
  arrow_left: [263, 128], arrow_right: [421, 128],
  equip_button: [390, 196], close_button: [438, 30],
  scroll_track: [270, 207], scroll_thumb: [312, 205],
};

function place(element, x, y, width, height) {
  element.classList.add("placed");
  const ratio = (value, total) => (100 * value / total) + "%";
  Object.assign(element.style, {
    left: ratio(x, 480), top: ratio(y, 270), width: ratio(width, 480), height: ratio(height, 270),
  });
  stage.append(element);
  return element;
}

function image(url, className = "art") {
  const node = document.createElement("img");
  if (url) node.src = url;
  node.alt = "";
  node.className = className;
  node.draggable = false;
  return node;
}

function sprite(id, point) {
  return place(image(render(id).url), ...point, ...assets[id].size);
}

function label(text, bounds, fontSize) {
  const node = document.createElement("span");
  node.className = "text";
  node.textContent = text;
  node.style.fontSize = (fontSize / 4.8) + "cqw";
  return place(node, ...bounds);
}

function card(bounds) {
  const picture = place(image(), ...bounds);
  const [x, y, width, height] = bounds;
  const title = label("", [x + 2, y + 8, width - 4, height * 0.21], width > 50 ? 7.5 : 6.5);
  const description = label("", [x + 4, y + height * 0.32, width - 8, height * 0.32], width > 50 ? 5.8 : 5);
  return {
    set(model, direction = 0) {
      picture.src = source + "cards/base/new_models/base_" + cardFaces[model.aspect] + ".png";
      title.textContent = model.name;
      description.textContent = model.description;
      if (direction && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
        for (const node of [picture, title, description]) {
          node.getAnimations().forEach(animation => animation.cancel());
          node.animate([{ translate: (direction * 25) + "% 0", opacity: 0.15 }, { translate: "0 0", opacity: 1 }], {
            duration: 180, easing: "ease-out",
          });
        }
      }
    },
  };
}

function previewButton(id, accessibleName, callback, caption = "") {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "preview-button";
  button.setAttribute("aria-label", accessibleName);
  const icon = image(render(id).url);
  button.append(icon);
  if (caption) {
    const text = document.createElement("span");
    text.className = "text";
    text.textContent = caption;
    text.style.fontSize = "2.1cqw";
    button.append(text);
  }
  const tone = state => { icon.src = render(id, button.disabled ? "disabled" : state).url; };
  button.addEventListener("pointerenter", () => tone("hover"));
  button.addEventListener("pointerleave", () => tone("normal"));
  button.addEventListener("pointerdown", () => tone("pressed"));
  button.addEventListener("pointerup", () => tone("hover"));
  button.addEventListener("pointercancel", () => tone("normal"));
  button.addEventListener("click", callback);
  place(button, ...layout[id], ...assets[id].size);
  return { button, enabled(value) { button.disabled = !value; tone("normal"); } };
}

const back = image(source + "UI/card_change_bg.png", "art background");
place(back, 0, 0, 480, 270);
label("Troca de cartas", [146, 28, 188, 18], 16);
sprite("plaque", layout.equipped_title);
sprite("plaque", layout.collection_title);
label("Equipadas", [...layout.equipped_title, 78, 13], 10);
label("Coleção", [...layout.collection_title, 78, 13], 10);
sprite("equipped_frame", layout.equipped_frame);
sprite("collection_frame", layout.collection_frame);
const slots = layout.slots.map(([x, y], index) => {
  const [insetX, insetY, width, height] = layout.slot_card_inset;
  const border = sprite("slot", [x, y]);
  const face = card([x + insetX, y + insetY, width, height]);
  label(aspectNames[index], [x - 3, y + 94, 63, 11], 8);
  return { border, face };
});
sprite("pages_left", layout.pages_left);
sprite("pages_right", layout.pages_right);
sprite("card_sleeve", layout.card_sleeve);
const currentCard = card(layout.card_preview);
const counter = label("", [310, 191, 82, 13], 10);
counter.setAttribute("aria-live", "polite");
const previous = previewButton("arrow_left", "Carta anterior", () => showPage(pageIndex - 1));
const next = previewButton("arrow_right", "Próxima carta", () => showPage(pageIndex + 1));
const equip = previewButton("equip_button", "Equipar carta", () => {
  const model = collection[pageIndex];
  equipped[model.aspect] = model;
  refreshEquipment();
  updateEquipButton();
}, "Equipar");
const reopen = document.querySelector("#reopen");
previewButton("close_button", "Fechar prévia", () => {
  stage.hidden = true;
  reopen.hidden = false;
  reopen.focus();
});
reopen.addEventListener("click", () => {
  stage.hidden = false;
  reopen.hidden = true;
  stage.focus();
});

const slider = document.createElement("input");
slider.type = "range";
slider.className = "preview-slider";
slider.min = 0;
slider.max = collection.length - 1;
slider.setAttribute("aria-label", "Rolar coleção");
slider.style.setProperty("--track", "url(" + render("scroll_track").url + ")");
function setThumb(state) {
  slider.style.setProperty("--thumb", "url(" + render("scroll_thumb", state).url + ")");
}
setThumb("normal");
for (const [event, state] of [["pointerenter", "hover"], ["pointerdown", "pressed"], ["pointerup", "hover"], ["pointerleave", "normal"], ["pointercancel", "normal"]]) {
  slider.addEventListener(event, () => setThumb(state));
}
slider.addEventListener("input", () => showPage(Number(slider.value)));
place(slider, 270, 204, 91, 11);
stage.addEventListener("keydown", event => {
  if (event.target === slider || !["ArrowLeft", "ArrowRight"].includes(event.key)) return;
  event.preventDefault();
  showPage(pageIndex + (event.key === "ArrowRight" ? 1 : -1));
});

function refreshEquipment() {
  slots.forEach((slot, index) => {
    slot.face.set(equipped[index]);
    slot.border.src = render(index === collection[pageIndex].aspect ? "slot_selected" : "slot").url;
  });
}

function updateEquipButton() {
  const model = collection[pageIndex];
  equip.enabled(equipped[model.aspect] !== model);
}

function showPage(index, animate = true) {
  const target = Math.max(0, Math.min(collection.length - 1, index));
  const direction = animate ? Math.sign(target - pageIndex) : 0;
  pageIndex = target;
  currentCard.set(collection[pageIndex], direction);
  counter.textContent = (pageIndex + 1) + "/" + collection.length;
  slider.value = pageIndex;
  previous.enabled(pageIndex > 0);
  next.enabled(pageIndex < collection.length - 1);
  refreshEquipment();
  updateEquipButton();
}
showPage(pageIndex, false);

const gallery = document.querySelector("#assets");
const status = document.querySelector("#status");
const state = document.querySelector("#state");

function download(url, filename) {
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.append(link);
  link.click();
  link.remove();
}

function showGallery() {
  gallery.replaceChildren();
  for (const [id, asset] of Object.entries(assets)) {
    const item = document.createElement("article");
    item.className = "asset";
    const art = render(id, state.value);
    const title = document.createElement("strong");
    title.textContent = asset.title;
    const size = document.createElement("small");
    size.textContent = asset.size.join(" × ") + " px";
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = "Baixar PNG";
    button.setAttribute("aria-label", "Baixar " + asset.title);
    button.addEventListener("click", () => {
      download(art.url, art.filename);
      status.textContent = "PNG exportado: " + art.filename;
    });
    item.append(image(art.url, "thumbnail"), title, size, button);
    gallery.append(item);
  }
}
state.addEventListener("change", showGallery);
showGallery();

function zipStored(files) {
  const checksumTable = Uint32Array.from({ length: 256 }, (_, index) => {
    for (let bit = 0; bit < 8; bit++) index = (index >>> 1) ^ (index & 1 ? 0xedb88320 : 0);
    return index;
  });
  const encoder = new TextEncoder();
  const local = [];
  const central = [];
  let offset = 0;
  let centralLength = 0;
  for (const { filename, bytes } of files) {
    const name = encoder.encode(filename);
    let crc = 0xffffffff;
    for (const byte of bytes) crc = (crc >>> 8) ^ checksumTable[(crc ^ byte) & 0xff];
    crc ^= 0xffffffff;
    const header = new DataView(new ArrayBuffer(30));
    header.setUint32(0, 0x04034b50, true);
    header.setUint16(4, 20, true);
    header.setUint16(12, 33, true); // 1980-01-01, DOS date.
    header.setUint32(14, crc, true);
    header.setUint32(18, bytes.length, true);
    header.setUint32(22, bytes.length, true);
    header.setUint16(26, name.length, true);
    local.push(header.buffer, name, bytes);
    const directory = new DataView(new ArrayBuffer(46));
    directory.setUint32(0, 0x02014b50, true);
    directory.setUint16(4, 20, true);
    new Uint8Array(directory.buffer).set(new Uint8Array(header.buffer, 4, 26), 6);
    directory.setUint32(42, offset, true);
    central.push(directory.buffer, name);
    offset += 30 + name.length + bytes.length;
    centralLength += 46 + name.length;
  }
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true);
  end.setUint16(8, files.length, true);
  end.setUint16(10, files.length, true);
  end.setUint32(12, centralLength, true);
  end.setUint32(16, offset, true);
  return new Blob([...local, ...central, end.buffer], { type: "application/zip" });
}

function buildPackage() {
  const files = [];
  const manifest = { canvas: [480, 270], layout, sprites: {}, existing_art: {
    background: "assets/UI/card_change_bg.png",
    card_bases: cardFaces.map(aspect => "assets/cards/base/new_models/base_" + aspect + ".png"),
    font: "assets/font/determination.ttf",
  } };
  for (const [id, asset] of Object.entries(assets)) {
    manifest.sprites[id] = { size: asset.size, files: {} };
    for (const assetState of asset.states ?? ["normal"]) {
      const art = render(id, assetState);
      const bytes = Uint8Array.from(atob(art.url.split(",")[1]), char => char.charCodeAt(0));
      files.push({ filename: art.filename, bytes });
      manifest.sprites[id].files[assetState] = art.filename;
    }
  }
  files.push({ filename: "manifesto.json", bytes: new TextEncoder().encode(JSON.stringify(manifest, null, 2)) });
  return zipStored(files);
}

document.querySelector("#export-all").addEventListener("click", () => {
  const url = URL.createObjectURL(buildPackage());
  download(url, "card-changer-deslizante.zip");
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  status.textContent = "Pacote ZIP exportado.";
});

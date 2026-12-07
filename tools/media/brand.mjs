// The Flux Island mark and the backdrop the README media share (stills.html, compose.html).
// The mark is the same as FluxIsland.ico (tools/make-icon.ps1) and qml/components/BrandMark.qml: a
// light screen, its top holding the island (a black pill) and the island's bubble. Change all three
// together.

/** The mark, s px square, its top left at (x, y). */
export function drawMark(ctx, x, y, s, { shadow = true } = {}) {
  ctx.save();
  const inset = s * 0.02, side = s * 0.96;
  ctx.beginPath(); ctx.roundRect(x + inset, y + inset, side, side, s * 0.225);
  if (shadow) { ctx.shadowColor = 'rgba(0,0,0,0.42)'; ctx.shadowBlur = s * 0.3; ctx.shadowOffsetY = s * 0.06; }
  const sky = ctx.createLinearGradient(0, y + inset, 0, y + inset + side);
  sky.addColorStop(0, '#ffffff'); sky.addColorStop(1, '#e4e4e9');
  ctx.fillStyle = sky; ctx.fill();
  ctx.shadowColor = 'transparent'; ctx.shadowBlur = 0; ctx.shadowOffsetY = 0;
  ctx.lineWidth = Math.max(1, s * 0.012); ctx.strokeStyle = '#c9c9d1'; ctx.stroke();
  // the island and its bubble, centred as a pair near the top
  const px = x + s * 0.1645, py = y + s * 0.12, pw = s * 0.5, ph = s * 0.18, br = s * 0.068;
  ctx.fillStyle = '#0b0b0d';
  ctx.beginPath(); ctx.roundRect(px, py, pw, ph, ph / 2); ctx.fill();
  ctx.beginPath(); ctx.arc(px + pw + s * 0.035 + br, py + ph / 2, br, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
}

/** The mark and "Flux Island" in Inter Bold `size` px, centred on cx, the text's baseline at y. */
export function drawWordmark(ctx, cx, y, size, { color = '#fff', shadowBlur = 24 } = {}) {
  ctx.save();
  ctx.font = `700 ${size}px Inter`;
  const tw = ctx.measureText('Flux Island').width;
  const s = size * 0.9, gap = size * 0.3, x0 = cx - (s + gap + tw) / 2;
  drawMark(ctx, x0, y - size * 0.36 - s / 2, s);
  ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic'; ctx.fillStyle = color;
  ctx.shadowColor = 'rgba(0,0,0,0.45)'; ctx.shadowBlur = shadowBlur; ctx.shadowOffsetY = shadowBlur / 6;
  ctx.fillText('Flux Island', x0 + s + gap, y);
  ctx.restore();
}

/** The wallpaper behind the island: dark graphite lit softly from the top, no colour of its own
 *  (the island's music and accents bring that), with fine grain. */
export function drawBackdrop(ctx, x, y, w, h, { grain = 9 } = {}) {
  ctx.save();
  const g = ctx.createLinearGradient(0, y, 0, y + h);
  g.addColorStop(0, '#3a3d45'); g.addColorStop(0.5, '#202227'); g.addColorStop(1, '#121317');
  ctx.fillStyle = g; ctx.fillRect(x, y, w, h);
  // soft light, drawn small and scaled up so it stays smooth
  const q = new OffscreenCanvas(Math.ceil(w / 4), Math.ceil(h / 4)); const c = q.getContext('2d');
  const blob = (fx, fy, fr, col) => {
    const bx = fx * q.width, by = fy * q.height, r = fr * q.width;
    const rg = c.createRadialGradient(bx, by, 0, bx, by, r); rg.addColorStop(0, col); rg.addColorStop(1, 'rgba(0,0,0,0)');
    c.fillStyle = rg; c.fillRect(0, 0, q.width, q.height);
  };
  blob(0.5, -0.06, 0.45, 'rgba(255,255,255,0.17)');
  blob(0.14, 0.38, 0.42, 'rgba(150,160,180,0.10)');
  blob(0.86, 0.46, 0.40, 'rgba(200,192,180,0.08)');
  blob(0.5, 1.12, 0.6, 'rgba(0,0,0,0.38)');
  ctx.drawImage(q, x, y, w, h);
  const n = new OffscreenCanvas(256, 256); const nc = n.getContext('2d'); const id = nc.createImageData(256, 256);
  for (let k = 0; k < id.data.length; k += 4) { const v = Math.random() * 255; id.data[k] = id.data[k + 1] = id.data[k + 2] = v; id.data[k + 3] = grain; }
  nc.putImageData(id, 0, 0);
  ctx.translate(x, y); ctx.fillStyle = ctx.createPattern(n, 'repeat'); ctx.fillRect(0, 0, w, h);
  ctx.restore();
}

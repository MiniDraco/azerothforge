'use strict';
// blp-decode.js — native BLP2 (WotLK) decoder -> RGBA, so the app can preview textures with no external tool.
// Decodes mip 0 of: palettized (encoding 1), DXTC (encoding 2: DXT1/3/5), and uncompressed BGRA (encoding 3).
// Layout (see docs/FORMATS.md): 148-byte header, then (palettized only) 256*BGRA palette, then mip data.
const fs = require('fs');

function rgb565(v) {
  const r = (v >> 11) & 0x1f, g = (v >> 5) & 0x3f, b = v & 0x1f;
  return [(r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)];
}

// Decode a DXT1/3/5 block stream into an RGBA buffer.
function decodeDXT(buf, off, w, h, format) {
  const out = Buffer.alloc(w * h * 4);
  const bx = Math.ceil(w / 4), by = Math.ceil(h / 4);
  let p = off;
  for (let cy = 0; cy < by; cy++) {
    for (let cx = 0; cx < bx; cx++) {
      const alpha = new Array(16).fill(255);
      if (format === 'DXT3') {
        for (let i = 0; i < 8; i++) { const b = buf[p + i]; alpha[i*2] = (b & 0x0f) * 17; alpha[i*2+1] = (b >> 4) * 17; }
        p += 8;
      } else if (format === 'DXT5') {
        const a0 = buf[p], a1 = buf[p+1];
        const ac = [a0, a1];
        if (a0 > a1) for (let i = 1; i < 7; i++) ac.push(Math.round(((7-i)*a0 + i*a1) / 7));
        else { for (let i = 1; i < 5; i++) ac.push(Math.round(((5-i)*a0 + i*a1) / 5)); ac.push(0, 255); }
        let bits = 0n; for (let i = 0; i < 6; i++) bits |= BigInt(buf[p+2+i]) << BigInt(8*i);
        for (let i = 0; i < 16; i++) alpha[i] = ac[Number((bits >> BigInt(3*i)) & 7n)];
        p += 8;
      }
      // color block (DXT1-style)
      const c0 = buf.readUInt16LE(p), c1 = buf.readUInt16LE(p+2);
      const idx = buf.readUInt32LE(p+4); p += 8;
      const [r0,g0,b0] = rgb565(c0), [r1,g1,b1] = rgb565(c1);
      const cols = [[r0,g0,b0],[r1,g1,b1],[0,0,0],[0,0,0]];
      let a3 = false;
      if (c0 > c1 || format !== 'DXT1') {
        cols[2] = [(2*r0+r1)/3|0,(2*g0+g1)/3|0,(2*b0+b1)/3|0];
        cols[3] = [(r0+2*r1)/3|0,(g0+2*g1)/3|0,(b0+2*b1)/3|0];
      } else {
        cols[2] = [(r0+r1)/2|0,(g0+g1)/2|0,(b0+b1)/2|0];
        cols[3] = [0,0,0]; a3 = true; // index 3 = transparent black (DXT1 1-bit alpha)
      }
      for (let i = 0; i < 16; i++) {
        const ci = (idx >> (2*i)) & 3;
        const px = cx*4 + (i % 4), py = cy*4 + (i >> 2);
        if (px >= w || py >= h) continue;
        const o = (py*w + px) * 4;
        out[o] = cols[ci][0]; out[o+1] = cols[ci][1]; out[o+2] = cols[ci][2];
        out[o+3] = (format === 'DXT1') ? (a3 && ci === 3 ? 0 : 255) : alpha[i];
      }
    }
  }
  return out;
}

function decode(filePath) {
  const buf = fs.readFileSync(filePath);
  if (buf.toString('ascii', 0, 4) !== 'BLP2') throw new Error('not a BLP2 file');
  const encoding = buf[8];      // 1=palettized, 2=DXTC, 3=ARGB8888
  const alphaSize = buf[9];     // 0,1,4,8
  const alphaEnc = buf[10];     // 0=DXT1,1=DXT3,7=DXT5
  const width = buf.readUInt32LE(12);
  const height = buf.readUInt32LE(16);
  const mipOff = buf.readUInt32LE(20); // mipOffsets[0]
  let rgba;

  if (encoding === 2) {
    const fmt = alphaEnc === 7 ? 'DXT5' : alphaEnc === 1 ? 'DXT3' : (alphaSize > 1 ? 'DXT5' : 'DXT1');
    rgba = decodeDXT(buf, mipOff, width, height, fmt);
  } else if (encoding === 3) {
    rgba = Buffer.alloc(width*height*4);
    for (let i = 0; i < width*height; i++) { const s = mipOff + i*4;
      rgba[i*4] = buf[s+2]; rgba[i*4+1] = buf[s+1]; rgba[i*4+2] = buf[s]; rgba[i*4+3] = buf[s+3]; } // BGRA->RGBA
  } else { // palettized
    const pal = 148;
    const n = width*height;
    rgba = Buffer.alloc(n*4);
    for (let i = 0; i < n; i++) {
      const pi = buf[mipOff + i] * 4;
      rgba[i*4] = buf[pal+pi+2]; rgba[i*4+1] = buf[pal+pi+1]; rgba[i*4+2] = buf[pal+pi];
      let a = 255;
      if (alphaSize === 8) a = buf[mipOff + n + i];
      else if (alphaSize === 1) { const ab = buf[mipOff + n + (i>>3)]; a = ((ab >> (i&7)) & 1) ? 255 : 0; }
      rgba[i*4+3] = a;
    }
  }
  const fmtName = encoding === 2 ? (alphaEnc===7?'DXT5':alphaEnc===1?'DXT3':'DXT1') : encoding === 3 ? 'BGRA8888' : 'Palettized';
  return { width, height, format: fmtName, alphaSize, rgbaB64: rgba.toString('base64') };
}

module.exports = { decode };

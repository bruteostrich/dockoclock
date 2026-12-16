// Run with Node and sharp (built with sharp 0.35.5). No fonts or artwork
// are loaded from the host. The resulting TGAs ship with the addon.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const media = path.resolve(__dirname, '..', 'DockOClock', 'Media');

// Hand-drawn station lettering on a 36 by 40 grid. Keep the order in sync
// with Display.lua. Quotes and spaces are real drum positions.
const alphabet = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:-~.'?/";
const glyph = {
  ' ': '',
  A: 'M1 40 L13 0 H23 L35 40 H26 L24 32 H12 L10 40 Z M14 25 H22 L18 9 Z',
  B: 'M4 0 H20 Q32 0 32 11 Q32 17 27 19 Q33 21 33 29 Q33 40 21 40 H4 Z M12 7 V16 H19 Q24 16 24 11.5 T19 7 Z M12 23 V33 H20 Q25 33 25 28 T20 23 Z',
  C: 'M33 14 H24 Q24 7 18 7 Q12 7 12 14 V26 Q12 33 18 33 Q24 33 24 26 H33 Q32 40 18 40 Q3 40 3 26 V14 Q3 0 18 0 Q32 0 33 14 Z',
  D: 'M4 0 H18 Q33 0 33 15 V25 Q33 40 18 40 H4 Z M12 7 V33 H18 Q24 33 24 25 V15 Q24 7 18 7 Z',
  E: 'M5 0 H32 V7 H13 V16 H29 V23 H13 V33 H32 V40 H5 Z',
  F: 'M5 0 H32 V7 H14 V17 H29 V24 H14 V40 H5 Z',
  G: 'M33 13 H24 Q23 7 18 7 Q12 7 12 14 V26 Q12 33 18 33 Q25 33 25 26 V24 H18 V17 H33 V26 Q33 40 18 40 Q3 40 3 26 V14 Q3 0 18 0 Q32 0 33 13 Z',
  H: 'M3 0 H12 V16 H24 V0 H33 V40 H24 V24 H12 V40 H3 Z',
  I: 'M13.5 0 H22.5 V40 H13.5 Z',
  J: 'M23 0 H31 V27 Q31 40 17 40 Q4 40 3 28 H11 Q12 33 17 33 Q23 33 23 26 Z',
  K: 'M3 0 H12 V17 L24 0 H34 L21 17 L35 40 H25 L15 24 L12 28 V40 H3 Z',
  L: 'M5 0 H14 V32 H32 V40 H5 Z',
  M: 'M0 40 V0 H9 L18 21 L27 0 H36 V40 H28 V16 L21 33 H15 L8 16 V40 Z',
  N: 'M3 40 V0 H11 L25 24 V0 H33 V40 H25 L11 16 V40 Z',
  O: 'M3 14 Q3 0 18 0 T33 14 V26 Q33 40 18 40 T3 26 Z M12 14 V26 Q12 33 18 33 T24 26 V14 Q24 7 18 7 T12 14 Z',
  P: 'M4 40 V0 H20 Q33 0 33 13 T20 26 H13 V40 Z M13 7 V19 H19 Q25 19 25 13 T19 7 Z',
  Q: 'M3 14 Q3 0 18 0 T33 14 V25 Q33 31 30 34 L35 38 L30 43 L24 39 Q22 40 18 40 Q3 40 3 26 Z M12 14 V26 Q12 33 18 33 H19 L15 29 L20 24 L24 28 V14 Q24 7 18 7 T12 14 Z',
  R: 'M4 40 V0 H20 Q33 0 33 12 Q33 21 26 23 L35 40 H25 L17 25 H13 V40 Z M13 7 V18 H19 Q25 18 25 12.5 T19 7 Z',
  S: 'M2 34 L8 28 Q12 33 19 33 Q25 33 25 28 Q25 24 18 23 Q4 22 4 12 Q4 0 18 0 Q27 0 33 6 L27 12 Q23 7 18 7 Q12 7 12 11 Q12 15 19 16 Q33 17 33 28 Q33 40 18 40 Q7 40 2 34 Z',
  T: 'M2 0 H34 V8 H22.5 V40 H13.5 V8 H2 Z',
  U: 'M3 0 H12 V26 Q12 33 18 33 T24 26 V0 H33 V26 Q33 40 18 40 T3 26 Z',
  V: 'M1 0 H10 L18 29 L26 0 H35 L23 40 H13 Z',
  W: 'M-1 0 H7 L11 26 L15 0 H21 L25 26 L29 0 H37 L30 40 H21 L18 20 L15 40 H6 Z',
  X: 'M1 0 H11 L18 13 L25 0 H35 L23 20 L35 40 H25 L18 27 L11 40 H1 L13 20 Z',
  Y: 'M1 0 H11 L18 16 L25 0 H35 L22.5 24 V40 H13.5 V24 Z',
  Z: 'M4 0 H32 V7 L14 33 H32 V40 H3 V33 L21 7 H4 Z',
  0: 'M4 13 Q4 0 18 0 T32 13 V27 Q32 40 18 40 T4 27 Z M13 13 V27 Q13 33 18 33 T23 27 V13 Q23 7 18 7 T13 13 Z',
  1: 'M6 8 L17 0 H24 V40 H15 V10 L6 16 Z',
  2: 'M4 13 Q4 0 18 0 Q32 0 32 11 Q32 17 27 22 L15 33 H32 V40 H4 V33 L20 17 Q24 13 24 11 Q24 7 18 7 T12 13 Z',
  3: 'M4 11 Q4 0 18 0 T32 11 Q32 17 27 19 Q33 22 33 28 Q33 40 18 40 Q4 40 3 28 H12 Q12 33 18 33 Q24 33 24 28 T18 23 H14 V16 H18 Q24 16 24 11 Q24 7 18 7 T12 11 Z',
  4: 'M2 25 L15 0 H24 L11 25 H21 V15 H29 V25 H34 V32 H29 V40 H21 V32 H2 Z',
  5: 'M5 0 H31 V7 H13 V15 Q17 13 21 13 Q32 13 32 26 Q32 40 18 40 Q4 40 4 29 H12 Q13 33 18 33 Q24 33 24 26 Q24 20 18 20 Q14 20 12 23 H5 Z',
  6: 'M29 0 L19 14 Q33 13 33 27 Q33 40 18 40 Q4 40 4 27 Q4 20 10 12 L18 0 Z M12 27 Q12 33 18 33 T24 27 Q24 21 18 21 T12 27 Z',
  7: 'M4 0 H32 V7 L18 40 H8 L23 7 H4 Z',
  8: 'M4 11 Q4 0 18 0 T32 11 Q32 16 27 19 Q33 22 33 28 Q33 40 18 40 T3 28 Q3 22 9 19 Q4 16 4 11 Z M12 28 Q12 33 18 33 T24 28 Q24 23 18 23 T12 28 Z M13 11.5 Q13 16 18 16 T23 11.5 Q23 7 18 7 T13 11.5 Z',
  9: 'M7 40 L17 26 Q3 27 3 13 Q3 0 18 0 Q32 0 32 13 Q32 20 26 28 L18 40 Z M12 13 Q12 19 18 19 T24 13 Q24 7 18 7 T12 13 Z',
  ':': 'M10 7 H26 V15 H10 Z M10 25 H26 V33 H10 Z',
  '-': 'M5 16 H31 V24 H5 Z',
  '~': 'M0 19 Q7 10 17 16 Q24 21 29 15 L33 12 L37 19 Q28 30 17 24 Q10 19 4 26 Z',
  '.': 'M13 30 H23 V40 H13 Z',
  "'": 'M13 0 H23 V8 L18 16 H12 L15 8 H13 Z',
  '?': 'M4 12 Q4 0 18 0 T32 11 Q32 17 26 21 Q22 24 22 28 H14 Q14 21 20 16 Q24 13 24 11 Q24 7 18 7 T12 12 Z M14 32 H22 V40 H14 Z',
  '/': 'M2 40 L25 0 H34 L11 40 Z',
};

function gradient(name, colors, direction = 'x2="0" y2="1"') {
  const stops = colors.map(([offset, color]) =>
    `<stop offset="${offset}%" stop-color="#${color}"/>`).join('');
  return `<linearGradient id="${name}" ${direction}>${stops}</linearGradient>`;
}

function cabinet() {
  const screw = (x, y, a) => `
    <g transform="translate(${x} ${y})">
      <circle r="1.79" cy=".26" fill="#ffde92"/>
      <circle r="1.81" cy="-.1" fill="#472814"/>
      <circle r="1.51" fill="url(#bolt)"/>
      <g transform="rotate(${a})">
        <path d="M-1.45 .24 H1.45" stroke="#e7b968" stroke-width=".59"/>
        <path d="M-1.45 0 H1.45" stroke="#382315" stroke-width=".53"/>
      </g>
    </g>`;
  const slot = (x, y, w, h) => `
    <rect x="${x}" y="${y + .75}" width="${w}" height="${h}" rx="1.5" fill="#40494a"/>
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="1.5" fill="#05080a"/>`;
  return `
    <defs>
      ${gradient('brass', [[0,'935a25'],[10,'ffe29d'],[22,'c58b45'],[42,'905b2b'],
        [61,'f4d395'],[82,'c48b47'],[95,'f9db94'],[100,'985f2e']], 'x2=".94" y2=".45"')}
      ${gradient('bolt', [[0,'fff4cf'],[42,'ce9f4d'],[100,'935419']], 'x2=".6" y2="1"')}
      ${gradient('brim', [[0,'f8d88c'],[25,'af7a3c'],[84,'704223'],[100,'321b0f']])}
      ${gradient('pin', [[0,'886b3b'],[49,'dfb767'],[100,'785834']])}
      <pattern id="brush" width="2" height="1.35" patternUnits="userSpaceOnUse">
        <rect width="2" height=".39" fill="#fff5dc" opacity=".15"/>
        <rect width="2" height=".34" y=".84" fill="#512908" opacity=".14"/>
      </pattern>
    </defs>
    <rect width="244" height="76" rx="5.8" fill="#23160c"/>
    <rect x=".35" y=".25" width="243.3" height="75.1" rx="5.55" fill="url(#brim)"/>
    <rect x=".72" y=".55" width="242.56" height="73.1" rx="5.2" fill="url(#brass)"/>
    <rect x=".72" y=".55" width="242.56" height="73.1" rx="5.2" fill="url(#brush)"/>
    <path d="M1 6 Q1 .9 6 .9 H238 Q243 .9 243 6" fill="none" stroke="#ffe7a8" stroke-width=".72"/>
    <rect x="5.05" y="4.75" width="233.9" height="66.95" rx="3" fill="#ffd788"/>
    <rect x="5.05" y="4" width="233.9" height="66.95" rx="3" fill="#58361d"/>
    <rect x="5.75" y="4.75" width="232.5" height="66.2" rx="2.3" fill="#06090b"/>
    <rect x="6.5" y="5.6" width="231" height="64.6" rx="2" fill="#13181b"/>
    ${slot(9,8,226,32)}${slot(9,43,140,25)}${slot(155,43,80,25)}
    <rect x="151.3" y="47.2" width="1.4" height="16.6" rx=".67" fill="url(#pin)"/>
    ${screw(3.1,2.9,-40)}${screw(240.9,2.9,60)}
    ${screw(3.1,70.9,35)}${screw(240.9,70.9,-72)}`;
}

function atlas() {
  const defs = `<defs>
    ${gradient('plate', [[0,'62696c'],[3,'43494b'],[16,'343c3e'],[47,'292f31'],
      [50,'202628'],[52,'171c1e'],[68,'212829'],[95,'262e31'],[100,'0b0d10']])}
    ${gradient('print', [[0,'ffffff'],[47,'ffffff'],[51,'eeeef0'],[59,'fafafb'],[100,'ffffff']])}
  </defs>`;
  return defs + [...alphabet].map((letter, i) => {
    const x = (i % 8) * 64 + 2, y = Math.floor(i / 8) * 64 + 2;
    if (!(letter in glyph)) throw new Error('Missing glyph ' + letter);
    return `
      <g transform="translate(${x} ${y})">
        <rect width="60" height="60" rx="3.6" fill="url(#plate)"/>
        <path d="${glyph[letter]}" transform="translate(7.5 9.5) scale(1.25 1.025)"
              fill="url(#print)" fill-rule="evenodd"/>
        <rect y="29.1" width="60" height="1.8" fill="#06090b" opacity=".87"/>
        <path d="M0 31.1 H60" stroke="#ffffff" stroke-opacity=".08" stroke-width=".6"/>
        <path d="M0 27 H2.1 V33 H0 M60 27 H57.9 V33 H60" fill="#080c0f"/>
      </g>`;
  }).join('');
}

// The 32-bit uncompressed Truevision layout uses straight BGRA and a
// bottom-left origin. Row zero in the addon's UV table is the top.
async function save(name, width, height, viewBox, body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width*4}" height="${height*4}"
    viewBox="0 0 ${viewBox}" preserveAspectRatio="none">${body}</svg>`;
  const pixels = await sharp(Buffer.from(svg)).resize(width, height).ensureAlpha().raw().toBuffer();
  const tga = Buffer.alloc(18 + width*height*4);
  tga[2] = 2;
  tga.writeUInt16LE(width, 12);
  tga.writeUInt16LE(height, 14);
  tga[16] = 32;
  tga[17] = 8;
  for (let y=0; y<height; y++) {
    for (let x=0; x<width; x++) {
      const src = 4*(y*width+x);
      const dst = 18 + 4*((height-1-y)*width+x);
      tga[dst] = pixels[src+2];
      tga[dst+1] = pixels[src+1];
      tga[dst+2] = pixels[src];
      tga[dst+3] = pixels[src+3];
    }
  }
  fs.writeFileSync(path.join(media,name+'.tga'),tga);
}

fs.mkdirSync(media,{recursive:true});
Promise.all([
  save('Cabinet',512,256,'244 76',cabinet()),
  save('Flaps',512,512,'512 512',atlas()),
]).catch(error => { console.error(error); process.exitCode = 1; });

// Renders the SVG sources in branding/src into the files the image ships.
// Usage: npm i --no-save --prefix branding sharp && node branding/render.cjs
// (or point NODE_PATH at any node_modules that has sharp).
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');

const ROOT = path.resolve(__dirname, '..');
const SRC = path.join(__dirname, 'src');
const SYS = path.join(ROOT, 'system_files');

const WALL = path.join(SYS, 'usr/share/wallpapers/Vanguard');
const SIZES = [
  [3840, 2400],
  [3840, 2160],
  [2560, 1600],
  [1920, 1080],
];

function out(file) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  return file;
}

async function wallpaper(svgFile, dir) {
  const svg = fs.readFileSync(path.join(SRC, svgFile));
  // Render once at 4K 16:10, then crop or scale for the other sizes.
  const master = await sharp(svg, { density: 72 * 1.5 }).resize(3840, 2400).png().toBuffer();
  for (const [w, h] of SIZES) {
    await sharp(master)
      .resize(w, h, { fit: 'cover', position: 'centre' })
      .jpeg({ quality: 92, mozjpeg: true, chromaSubsampling: '4:4:4' })
      .toFile(out(path.join(WALL, 'contents', dir, `${w}x${h}.jpg`)));
  }
  return master;
}

(async () => {
  await wallpaper('wallpaper-light.svg', 'images');
  const dark = await wallpaper('wallpaper-dark.svg', 'images_dark');
  await sharp(dark).resize(400, 250).png().toFile(out(path.join(WALL, 'contents/screenshot.png')));

  const logo = fs.readFileSync(path.join(SRC, 'logo.svg'));
  fs.copyFileSync(path.join(SRC, 'logo.svg'), out(path.join(SYS, 'usr/share/icons/hicolor/scalable/apps/vanguard-os.svg')));
  fs.copyFileSync(
    path.join(SRC, 'logo-symbolic.svg'),
    out(path.join(SYS, 'usr/share/icons/hicolor/symbolic/apps/vanguard-os-symbolic.svg')),
  );
  for (const s of [48, 256]) {
    await sharp(logo, { density: 72 * (s / 128) * 2 })
      .resize(s, s)
      .png()
      .toFile(out(path.join(SYS, `usr/share/icons/hicolor/${s}x${s}/apps/vanguard-os.png`)));
  }
  // Boot splash mark, drawn on black by Plymouth.
  await sharp(logo, { density: 72 * 2 })
    .resize(112, 112)
    .png()
    .toFile(out(path.join(SYS, 'usr/share/plymouth/themes/vanguard/watermark.png')));
  console.log('rendered');
})();

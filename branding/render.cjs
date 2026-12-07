// Renders the logo sources in branding/src into the files the image ships (wallpapers: branding/wallpapers.py).
// Usage: npm i --no-save --prefix branding sharp && node branding/render.cjs
// (or point NODE_PATH at any node_modules that has sharp).
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');

const ROOT = path.resolve(__dirname, '..');
const SRC = path.join(__dirname, 'src');
const SYS = path.join(ROOT, 'system_files');

function out(file) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  return file;
}

(async () => {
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

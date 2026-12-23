// Writes the files the Godot project needs, taken from the browser game: node godot/tools/export/run.mjs
// Set GAME to another copy of the repository to take them from there.
import { mkdir, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { deflateSync } from 'node:zlib';
import { createServer } from 'vite';

const here = fileURLToPath(new URL('.', import.meta.url));
const out = fileURLToPath(new URL('../../assets/', import.meta.url));

const crcTable = Array.from({ length: 256 }, (_, n) => {
  for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
  return n >>> 0;
});
/** A PNG from bytes. Written by hand because canvas would lose colours where alpha is 0. */
function png(bytes, width, height, channels) {
  const row = width * channels;
  const lines = Buffer.alloc((row + 1) * height);
  for (let y = 0; y < height; y++) {
    lines[y * (row + 1)] = 1; // each byte as its difference from the pixel to its left
    for (let x = 0; x < row; x++) lines[y * (row + 1) + 1 + x] = bytes[y * row + x] - (x < channels ? 0 : bytes[y * row + x - channels]);
  }
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const size = Buffer.alloc(4);
    size.writeUInt32BE(data.length);
    const check = Buffer.alloc(4);
    check.writeUInt32BE((body.reduce((crc, b) => crcTable[(crc ^ b) & 255] ^ (crc >>> 8), 0xffffffff) ^ 0xffffffff) >>> 0);
    return Buffer.concat([size, body, check]);
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(width, 0);
  head.writeUInt32BE(height, 4);
  head.set([8, { 1: 0, 4: 6 }[channels], 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', deflateSync(lines)), chunk('IEND', Buffer.alloc(0))]);
}

const { chromium } = createRequire(import.meta.url)('playwright');
const server = await createServer({ configFile: `${here}vite.config.js` });
await server.listen();
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
const page = await browser.newPage();
page.on('pageerror', (e) => console.error(e));
page.on('console', (m) => ['error', 'info'].includes(m.type()) && console.log(m.text()));
await page.goto(server.resolvedUrls.local[0]);
await page.waitForFunction(() => window.run, null, { polling: 200 });
const { files, raw, lawn, street } = await page.evaluate(() => window.run());
await mkdir(`${out}surfaces`, { recursive: true });
for (const [name, text] of Object.entries(files)) await writeFile(out + name, Buffer.from(text, 'base64'));
for (const [name, { width, height, bytes }] of Object.entries(raw)) await writeFile(`${out}surfaces/${name}.png`, png(Buffer.from(bytes, 'base64'), width, height, 4));
await writeFile(`${out}lawn.png`, png(Buffer.from(lawn, 'base64'), street.lawn.pixels, street.lawn.pixels, 1));
await writeFile(`${out}street.json`, JSON.stringify(street));
await browser.close();
await server.close();

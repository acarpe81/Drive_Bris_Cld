import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
import { defineConfig } from 'vite';

const here = fileURLToPath(new URL('.', import.meta.url));
const game = resolve(process.env.GAME ?? resolve(here, '../../..'));

export default defineConfig({
  root: here,
  resolve: { alias: { '@game': resolve(game, 'src') }, dedupe: ['three'] },
  server: { fs: { allow: [game, here] }, port: 5199 },
  plugins: [
    {
      // The game draws repeated things, such as trees, through scatter.js. Here they are listed instead.
      name: 'record-scatter',
      enforce: 'pre',
      resolveId: (id) => (id.endsWith('/scatter.js') ? resolve(here, 'recordScatter.js') : null),
    },
  ],
});

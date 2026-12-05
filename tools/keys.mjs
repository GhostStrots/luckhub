import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

const args = process.argv.slice(2), command = args.shift();
function option(name, fallback) { const i = args.indexOf(`--${name}`); return i < 0 ? fallback : args[i + 1]; }
const base = process.env.LUCKHUB_API_URL;
if (!base || !base.startsWith('https://')) throw new Error('Set LUCKHUB_API_URL to your HTTPS Vercel /api endpoint');
let secret = process.env.LUCKHUB_ADMIN_SECRET;
if (!secret) secret = (await readFile(fileURLToPath(new URL('../.private/admin.secret', import.meta.url)), 'utf8')).trim();
let action, payload;
if (command === 'create') {
  action = 'create-key';
  const games = option('games', '*').split(',').map(s => s.trim());
  payload = { label: option('label', ''), days: Number(option('days', '30')), games };
} else if (command === 'revoke') {
  action = 'revoke-key'; payload = { id: args[0] };
} else throw new Error('Usage: npm run keys -- create --label Tester --days 7 --out .private/tester-key.json | revoke KEY_ID');
const url = new URL(base);url.searchParams.set('action', action);
const response = await fetch(url, { method: 'POST', headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
  body: JSON.stringify(payload), signal: AbortSignal.timeout(15000) });
let data;
try { data = await response.json(); } catch { throw new Error('Endpoint did not return JSON; check deployment access'); }
if (!response.ok) throw new Error(`Key operation failed: ${data.error || response.status}`);
const out = option('out');
if (out) {
  await writeFile(resolve(out), JSON.stringify(data, null, 2) + '\n', { flag: 'wx', mode: 0o600 });
  console.log(`Saved key ${data.id} to the requested local file. The raw key was not printed.`);
} else {
  console.log(JSON.stringify(data, null, 2)); // Explicit CLI use: a newly created key is displayed once.
}

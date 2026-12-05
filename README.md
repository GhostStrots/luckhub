# LuckHub

One hub, separate game modules. Currently supports **Guess and Slap** (`100975894126710`).

This repository contains a Vercel key API, the public Lua loader, and AES-256-GCM encrypted game files. Raw game source and secrets stay local. Keys and short-lived download sessions are stored in private Vercel Blob so separate Vercel instances share the same state.

Live API: **https://luckhub-one.vercel.app/api**. `luckhub.vercel.app` was already in use.

## Deploy

1. Import this repository into a **Hobby** Vercel project. Keep paid upgrades disabled. The requested project/domain is `luckhub` / `luckhub.vercel.app`, subject to availability.
2. Create a **private Vercel Blob store** on Hobby and connect it to the project. Its server token becomes an environment variable. Do not enable paid upgrades.
3. Add the following server-only environment variables, then deploy:

| Variable | Value |
| --- | --- |
| `BLOB_READ_WRITE_TOKEN` | Private Blob server token, set by the store connection |
| `LUCKHUB_SOURCE_KEY` | Contents of your local `.private/source.key` |
| `LUCKHUB_ADMIN_SECRET` | Contents of your local `.private/admin.secret` |
| `LUCKHUB_NAMESPACE` | `luckhub` for production; use a different namespace/database for previews |

4. Check `https://YOUR-DEPLOYMENT.vercel.app/api` and `?action=games`.
5. Set `API_URL` in `loader.lua` to that verified deployment's `/api` endpoint. The current loader uses the verified `luckhub-one.vercel.app` deployment.

The API route is a native Node.js Vercel function in `api/index.mjs`, using the official `@vercel/blob` SDK. No Luarmor account or separate database provider is required. Hobby has usage limits; the service may stop at those limits. Keep hosting and storage on free plans.

Deploy updates from this project with `npx --yes vercel@68.6.0 deploy --prod --scope luks-plato`. GitHub uploads are separate: automatic Vercel deployments are not connected because Vercel's GitHub integration lacks repository access.

## Manage keys

Use the local CLI with `LUCKHUB_API_URL` and `LUCKHUB_ADMIN_SECRET` in a private `.env`. These credentials never belong in the Lua loader or in Git.

```sh
npm run keys -- create --label Tester --days 7 --out .private/tester-key.json
npm run keys -- revoke KEY_ID
```

Creating a key returns its raw value once; private storage retains only its SHA-256 hash. The CLI's `--out` option saves it to a local private file rather than printing it. The default entitlement covers all supported games; use `--games guess-and-slap` to restrict one.

| Request | Purpose |
| --- | --- |
| `GET /api` | Service health |
| `GET /api?action=games` | Supported game IDs and PlaceIds |
| `POST /api?action=create-key` | Admin: body `{ "label": "Tester", "days": 7 }` |
| `POST /api?action=revoke-key` | Admin: body `{ "id": "KEY_ID" }` |
| `POST /api?action=check` | Player: body `{ "key": "PLAYER_KEY", "placeId": "100975894126710" }` |
| `GET /api?action=module&game=guess-and-slap&placeId=100975894126710` | Single-use bearer download token from `check` |

Admin requests require `Authorization: Bearer ADMIN_SECRET`. Successful player checks issue a game/place-bound token valid for up to 60 seconds. Downloads consume it atomically, recheck the key, and decrypt the matching artifact on the server. Wrong, expired, revoked, unsupported, and tampered requests fail closed. No admin route lists or exposes all keys.

## Use the loader

After `API_URL` is configured, execute `loader.lua` in the supported client runtime, enter a player key, and click **Unlock**. It looks up the current `game.PlaceId`, then fetches only the matching module after authorization. Unsupported games are shown clearly. There is no client-side master key or saved player key. The key window, game header, and restore button display the LuckHub clover. Compatible runtimes cache the public PNG using `writefile` and load it with `getcustomasset`/`getsynasset`; the L stays visible until the image loads.

When this file is on GitHub and configured, a launcher can fetch the public loader:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/GhostStrots/luckhub/main/loader.lua"))()
```

The loader uses the runtime's HTTP request/loadstring capabilities; it is not a normal server-side Roblox Script. The source game's own PlaceId guard remains intact.

## Edit or add games

1. Keep plaintext at `src/games/<game-id>.lua` locally. It is ignored by Git and Vercel uploads.
2. Reuse the LuckHub shared UI and game-adapter pattern. Start optional automation off. Preserve user-confirmed behavior, cleanup, and stop conditions.
3. Add the game's metadata and exact PlaceIds to `games.json`.
4. Encrypt and verify it with `npm run vault -- encrypt GAME_ID`, then commit the changed manifest and `release/*.enc.json`.
5. Redeploy. The loader reads the supported-games list from the API, so additional game mappings do not require rewriting its routing code.

The original renamed local script is `Opiumware/guess-and-slap.lua`. Its displayed brand remains LuckHub; the subtitle names the game. The removed rejoin feature stays removed.

## Encryption and recovery

`npm run vault -- init` generates the local source-encryption key and admin secret once; never overwrite them casually. Existing ciphertext requires its original source key. Keep an offline backup outside Git.

```sh
npm run vault -- encrypt
npm run vault -- decrypt guess-and-slap /absolute/local/path/guess-and-slap.lua
```

AES-GCM protects stored repository files and detects modification. The server delivers plaintext only after authorization over HTTPS. A client that is allowed to execute code can inspect/copy it; encryption is not a promise of uncopyable runtime code. Revoking a key blocks future checks/downloads, rather than erasing code already delivered.

## Checks

`npm test` exercises key creation, rejection, expiry, revocation, scopes, token replay/races, rate limiting, encrypted-payload tampering, and storage failures using isolated test adapters. Lua files are syntax checked separately. Live API and private storage checks are separate from these tests; gameplay still requires a Roblox session.

Platform references: [Vercel Node.js functions](https://vercel.com/docs/functions/runtimes/node-js), [Vercel private Blob](https://vercel.com/docs/vercel-blob/using-blob-sdk), [Node.js authenticated encryption](https://nodejs.org/api/crypto.html).

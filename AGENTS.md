# LuckHub project

This chat/project maintains one hub across multiple Roblox games. Brand: LuckHub. The first game is Guess and Slap, module `guess-and-slap`, PlaceId `100975894126710`; version 2.4 is a module version, not the hub's name.

- Follow the installed `script-setup` workflow for new games: observe authorized evidence, create bounded standalone tests, wait for user confirmation, then integrate confirmed versions.
- Use the `luckhub-ui` design and shared primitives. Keep game logic separate and optional automation off by default. Closing must stop jobs and disconnect listeners.
- Keep the rejoin feature removed from Guess and Slap.
- Vercel serves `api/index.mjs`; private Vercel Blob holds hashed keys and sessions. Use uncached reads and ETag conditional writes. Never use function memory or writable local files for production persistence.
- Plaintext game source stays in ignored `src/games/`. Commit only its authenticated encrypted artifact in `release/`, the manifest, and public service/loader code. Never commit `.private/`, `.env`, admin secrets, player keys, Blob tokens, or the source-decryption key.
- Keep deployment on explicitly free Hobby/database plans. Do not enable a trial, paid integration, subscription, or paid add-on. Requested domain: `luckhub.vercel.app`, subject to actually claiming it.
- The public loader's API URL stays blank until a verified deployment domain exists. Do not send player keys to an unverified desired hostname.
- Run `npm test` for API changes and Luau syntax checks for Lua changes. Distinguish local/mock checks from deployed API and live Roblox tests.
- Preserve the current encryption key when updating ciphertext. Do not replace existing repository changes or publish raw game source.

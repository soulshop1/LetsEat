# LetsEat

## What LetsEat is

LetsEat is an iOS app (Swift and SwiftUI) inspired by Osta. It is a personal recipe box that lives on the phone.

The iOS app in this repository includes:

- Tabs for Box, Search, Add, Grocery, and You
- Recipes stored on the device, with folders
- Recipe detail, an editor, and cook mode
- Import from a link, pasted text, or a blank form, with a review step before saving
- A Share extension that passes a link or text into the app
- Export and import of a library zip

Grocery, CloudKit sharing, and automatic Instagram or TikTok import are placeholders in this version.

To open it in Xcode, follow [ios/README.md](./ios/README.md). A Mac with Xcode is required.

## The earlier web library

This repository also contains the first LetsEat, a SvelteKit site you can run on your own computer or a home server. Its written spec is [SPEC.md](./SPEC.md).

```sh
docker compose up -d
```

Open `http://<your-server>:3000` and set a password on the first visit. The database and photos live in `./data`.

```sh
npm install
npm run dev        # http://localhost:5173
npm test
npm run check
```

The site is meant for a home network over plain HTTP. `GET /healthz` is the container health check.

# LetsEat

## What LetsEat is

LetsEat is an iOS app (Swift and SwiftUI). It is a personal recipe box that lives on the phone. The screens are white, the text is black, and the name on screen is LetsEat in blue.

The iOS app in this repository includes:

- A home screen with search, folders, and a recipe photo grid
- Folder and recipe pages, including Ingredients and Directions
- A bottom bar with Home, You, and Add. There is no grocery list and no meal plan
- Import from a link, pasted text, a saved video, or a blank form, with a review step before saving
- A Share extension that passes a link, text, or video into the app
- Sharing a recipe or folder with a Download LetsEat invitation
- Export and import of a library zip

How video transcription works, and what it cannot do, is written in [ios/README.md](./ios/README.md). A Mac with Xcode is required to build the app.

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

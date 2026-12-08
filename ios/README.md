# LetsEat — iOS app (SwiftUI)

Personal recipe box. The screens are white, the text is black, and the name LetsEat is blue. Recipes stay on the phone.

## Open in Xcode

1. On a Mac with **Xcode 15+** (iOS 17 SDK):
2. Open `ios/LetsEat.xcodeproj`
3. Select the **LetsEat** scheme → iPhone simulator or device
4. Update the **Team** signing for both `LetsEat` and `LetsEatShare` targets
5. App Group `group.com.soulshop.letseat` is declared for Share Extension handoff — enable it on your Team if prompted
6. Build & Run (`⌘R`)

> This repo was scaffolded on Linux. **Xcode was not run for this change.** Compilation needs a Mac.

A browser sketch of the screens is in `ios-preview/index.html`. It is not a simulator screenshot.

## What’s in the app

| Area | Status |
|---|---|
| Home: LetsEat wordmark, search, folder row, recipe photo grid | Real UI, sample recipes |
| Folder page: cover, count, Add recipes, Share, recipe list | Real |
| Recipe page: photo, share, prep/cook, Ingredients / Directions, servings | Real |
| Bottom bar: Home, You, and a separate Add button | Real. No grocery list and no meal plan |
| Import from a recipe website | Real flow. JSON-LD when the page has it, then review before save |
| Import from YouTube, Instagram, TikTok, and other posts | Real attempt. See limits below |
| Transcribe a video file you already saved | Real when an API key is saved in You → Video import |
| Share extension | Accepts a link, text, or a video and hands it to the app |
| Share a recipe or folder | Share sheet with the recipe text, a “Download LetsEat” note, and a `.letseat` file |
| Zip backup | Real |
| Grocery lists, meal planner, following people | Not in the app |

## Video import, in plain words

LetsEat can only read what the phone is actually given.

- **YouTube:** the phone asks for the public caption track and the description. It does not download the video. If there are no captions, say so on the review screen. A video you saved yourself can be transcribed after you add a key.
- **TikTok:** the public oEmbed caption is used. TikTok does not give the phone the video file, so the spoken audio is not transcribed.
- **Instagram and many other apps:** the site often shows a login wall. If the page includes a caption or a direct video file, LetsEat uses that. If it doesn’t, the review screen says the post could not be read.
- **A video file** (from Add → Choose a video, or the share sheet): with an API key, LetsEat uploads that file for transcription and then asks for a recipe. Files over 25 MB are refused. With no key, the file is not transcribed and the app does not invent a transcript.
- The key is typed in **You → Video import** and stored in the iPhone keychain. It is not in the project. The default service is OpenAI (`whisper-1` and `gpt-4o-mini`). Another service works if it speaks the same two requests: `/audio/transcriptions` and `/chat/completions`.
- Every import stops on a review screen. Nothing is saved until you tap Save.

## Sharing

The share text includes the recipe (or each recipe in a folder) and a **Download LetsEat** invitation. There is no App Store link yet. `AppConstants.appStoreURL` is empty on purpose. When a real store page exists, put that https link there.

The share also attaches a `.letseat` file. A phone that already has LetsEat can open that file and review the recipe before saving. There is no public website behind the file.

## Bundle IDs

- App: `com.soulshop.letseat`
- Share Extension: `com.soulshop.letseat.share`
- App Group: `group.com.soulshop.letseat`

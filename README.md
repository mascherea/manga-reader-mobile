# Manga Reader Mobile
Recomended Download APK Location:manga-reader-mobile\build\app\outputs\apk\release
Standalone Android/Flutter manga reader & downloader with a self-contained, user-accessible folder structure matching [manga-reader-desktop](https://github.com/Mascherea/manga-reader-desktop).

## Features

- **Library Shelf**: Card grid with auto-detected cover thumbnails, chapter counts, and quick read/chapter-list/delete actions.
- **Built-in Downloader**: Download manga series by URL (with optional chapter range) directly into organized folders.
- **Visible Android Folder Structure**: Stores chapters in `Internal Storage/MangaReader/library/` when storage access is granted so you can easily find, browse, or delete folders in your phone's File Manager:
  ```
  MangaReader/library/
    <Manga Name>/
      chapter 1/001.jpg
      chapter 2/001.jpg
  ```
- **In-App Folder & Chapter Deletion**: Delete an entire manga folder or individual chapter folders directly inside the app, or set a custom library folder path.
- **Page & Scroll Reader**:
  - **Page Mode**: Swipe horizontally or tap left/right edges, with pinch-to-zoom (`InteractiveViewer`).
  - **Scroll Mode**: Continuous vertical webtoon-style scrolling.
  - **Reading Progress**: Automatically remembers the last read chapter and page per series.

## Build & Run

```bash
flutter pub get
flutter run
```

To build an installable Android APK:

```bash
flutter build apk --release
```

The APK will be generated at `build/app/outputs/flutter-apk/app-release.apk`.

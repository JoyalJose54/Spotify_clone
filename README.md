<div align="center">

<img src="assets/images/logo.webp" alt="Spotify Clone Logo" width="120" />

# 🎵 Spotify Clone

### A music streaming app built with Flutter, Firebase and Python

<br/>

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore%20%7C%20Auth-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)](https://firebase.google.com)
[![Cloudinary](https://img.shields.io/badge/Cloudinary-Audio%20%26%20Art%20CDN-3448C5?style=for-the-badge&logo=cloudinary&logoColor=white)](https://cloudinary.com)
[![Python](https://img.shields.io/badge/Python-3.11%2B%20Flask-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://flask.palletsprojects.com)
[![Ngrok](https://img.shields.io/badge/Ngrok-Permanent%20Tunnel-1F1E24?style=for-the-badge&logo=ngrok&logoColor=white)](https://ngrok.com)
[![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android%20%7C%20iOS-lightgrey?style=for-the-badge&logo=windows&logoColor=white)](https://flutter.dev)

<br/>

> **256 kbps AAC Streaming** · **Real-Time Reactive Database** · **Dynamic Ambient Color UI** · **Automated Ingestion Pipeline**

<br/>

[Key Features](#-key-features) • [System Architecture](#-system-architecture) • [Tech Stack](#-tech-stack) • [Quick Start](#-quick-start) • [Database Schema](#-database-schema) • [Security](#-security--credentials) • [Project Structure](#-project-structure)

</div>

> [!NOTE]
> A learning project, not affiliated with Spotify. The newer version is a native Android app: **[Spotify_Native_Android](https://github.com/JoyalJose54/Spotify_Native_Android)**.

---

## ✨ Key Features

<table>
<tr>
<td width="50%" valign="top">

### 🎧 Seamless Music Playback
- **Streaming**: Cloudinary CDN audio delivery with persistent background playback via `just_audio` and `audio_session`.
- **Media Notification & Lock Screen**: Full system notification integration with scrubber, play/pause, skip, and metadata artwork.
- **Interactive Player Controls**: Seek bar with buffer indicator, shuffle, repeat modes, and queue management.
- **Persistent Mini-Player**: Bottom docked mini-player across all screens with fluid gesture expansion to full-screen Now Playing.
- **Accounts**: Email sign-up and login, or guest mode.
- **Library**: Liked songs, followed artists, albums, top songs and top artists.

</td>
<td width="50%" valign="top">

### 📂 Advanced Playlist Management
- **Smart Sorting System**:
  - 🕒 **Recently Added**: Real-time reverse chronological order of additions.
  - 🔤 **Alphabetical (A-Z)**: Title, Artist, and Album sorting with tie-breakers.
  - 🎛️ **Custom Order**: User-defined sequence with instantaneous Firestore sync.
- **Drag-and-Drop Reordering**: Interactive reordering via smooth drag listeners.
- **Multi-Select Batch Actions**: Long-press multi-track selection to batch move, copy, or delete songs between playlists.
- **CSV Import**: Add many songs to a playlist from a CSV file.
- **Live In-Playlist Search**: Instant filter inside playlists with search-rank weighting.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🎨 Pixel-Perfect Spotify UI/UX
- **Ambient Cover Extraction**: Dynamic background mesh gradients derived in real-time from album art using cached palette extractors.
- **Spotify Design System**: Custom Spotify typography, sleek dark mode palettes, rounded pills, and custom icon sets.
- **Animated Splash & Micro-Interactions**: Smooth Hero transitions, spring curves, and pulsing wave visualizers.
- **Flexible Views**: Switch effortlessly between compact grid and detailed list layouts across the library.

</td>
<td width="50%" valign="top">

### ⚡ High-Speed YouTube Ingestion Backend
- **High-Speed YouTube Engine**: Direct track retrieval via `yt-dlp` with anti-blocking client emulation .
- **Fast Audio Transcoder**: High-performance FFmpeg AAC 256kbps audio transcoding with `-faststart` streaming optimization.
- **Duplicate Check**: Finds songs that are already in the library before downloading.
- **Search & Preview**: Look up a song and listen before adding it.
- **Flexible Deployment**: Runs on a PC in the background or on an Android phone with Termux.

</td>
</tr>
</table>

### 🖥️ Windows Desktop App

The Windows app has its own desktop screens and the same features as the [Android app](https://github.com/JoyalJose54/Spotify_Native_Android). Both use the same account, library and song server, so likes, playlists, their order and the waiting list are always the same on both.

| Feature | How it works |
|---|---|
| **Liked Songs** | The heart saves a song to your account. Shared with the phone |
| **Play next & Add to queue** | Right-click any song. Queued songs play before the playlist goes on, also while shuffling |
| **Real shuffle** | Every song plays once. Turning it off goes back to the playlist's order |
| **Moving lyrics** | Lyrics from [LRCLIB](https://lrclib.net) follow the song. Click a line to jump to it |
| **Offline downloads** | Songs, covers and lyrics are saved on the PC and play without internet |
| **Movable library** | Drag any playlist, Liked Songs or Downloads to where you want it |
| **Duplicate finder** | In All Songs. Compares name, artist, film and length, so different songs with similar names are not mixed up. Playlists and likes move to the copy you keep |
| **"Already in your library"** | Search results you already have are marked before you add them again |
| **Waiting list** | When the song server is off, save a song or a YouTube link for later. It's added when the server is on |
| **Equalizer** | 5 bands, bass boost and 8 presets |
| **Sleep timer** | Stops the music after 5 to 60 minutes, or at the end of the song |
| **Your Wrapped** | Your top songs, top artists and minutes, with a picture to save |
| **Sharing** | Copies a song's YouTube link, or a playlist's song list |
| **Protected All Songs** | You choose the password on the PC. Only a hash of it is saved. "Forgot password?" uses Windows Hello |
| **Media keys** | The keyboard's media keys and Windows' own media panel control the music |

---

## 🏗 System Architecture

```mermaid
graph TD
    subgraph Client["📱 Flutter Mobile Application"]
        UI["UI Layer<br/>(Home, Search, Library, Playlist, Player)"]
        State["State Management<br/>(PlayerProvider, AuthProvider, IngestionProvider)"]
        Audio["Audio Engine<br/>(just_audio, audio_session)"]
        Palette["Ambient Engine<br/>(PaletteCache, Color Extraction)"]
        
        UI --> State
        State --> Audio
        UI --> Palette
    end

    subgraph FirebaseServices["🔥 Firebase Cloud Services"]
        Auth["Firebase Authentication<br/>(User Identity)"]
        Firestore["Cloud Firestore<br/>(Reactive Tracks, Playlists, Users)"]
    end

    subgraph MediaCDN["☁️ Media Infrastructure"]
        Cloudinary["Cloudinary CDN<br/>(Optimized M4A/MP3 & Cover Art)"]
    end

    subgraph IngestionEngine["⚙️ Python Ingestion Backend"]
        API["Flask API"]
        YTDLP["yt-dlp Engine + QuickJS Solver"]
        FFmpeg["ffmpeg Audio Transcoder"]
        
        API --> YTDLP
        YTDLP --> FFmpeg
    end

    State <==>|Reactive Streams| Firestore
    State <==>|Auth Tokens| Auth
    Audio <==>|Byte-Range Streaming| Cloudinary
    IngestionEngine ==>|Publish Metadata| Firestore
    IngestionEngine ==>|Upload Assets| Cloudinary
```

---

## 🛠 Tech Stack

| Domain | Technology | Purpose |
|---|---|---|
| **Frontend Framework** | **Flutter 3.x (Dart 3.x)** | Cross-platform client for Android, iOS, and Web |
| **State Management** | **Provider** | Reactive state handling across audio, auth, and playlists |
| **Audio Engine** | **just_audio** + **audio_session** | Low-latency audio streaming, buffering, lockscreen controls |
| **Audio Engine (Windows)** | **media_kit** (mpv) | Streaming, downloaded songs and the equalizer |
| **Lyrics** | **LRCLIB** | Free lyrics with times |
| **Backend API** | **Python 3.11+ / Flask** | Song search, download and upload server |
| **Ingestion Tunnel** | **Ngrok / Cloudflare** | Zero-config permanent public endpoint for 24/7 mobile access |
| **Database** | **Firebase Firestore** | Real-time reactive document store with offline caching |
| **Authentication** | **Firebase Auth** | Secure user credentials and session management |
| **Media CDN** | **Cloudinary** | Audio streaming distribution and CDN image optimization |
| **Audio Processing** | **ffmpeg** + **yt-dlp** | Stream extraction, format transcoding, and normalization |

---

## ⚡ Quick Start

### Prerequisites
- **Flutter SDK**: `^3.22.0` or higher
- **Dart SDK**: `^3.4.0` or higher
- **Python**: `3.10` or `3.11`
- **FFmpeg**

---

### 1️⃣ Clone and Install Dependencies

```bash
git clone https://github.com/JoyalJose54/Spotify_clone.git
cd Spotify_clone

# Install Flutter packages
flutter pub get
```

---

### 2️⃣ Configure Firebase (Client)

1. Navigate to the [Firebase Console](https://console.firebase.google.com/) and create a project.
2. Enable **Authentication** (Email/Password) and **Cloud Firestore**.
3. Download your Android `google-services.json` and place it in the application:
   ```bash
   cp google-services.json.example android/app/google-services.json
   ```
4. Update `android/app/google-services.json` with your real project IDs and API keys.

---

### 3️⃣ Configure Backend & Database Credentials

```bash
# 1. Setup Firebase Admin SDK credentials
cp database/firebase-key.json.example database/firebase-key.json

# 2. Setup environment variables for the Python backend
cp cloud_functions/.env.example cloud_functions/.env
```

Edit `cloud_functions/.env` with your provider keys:
```env
INGEST_API_KEY=your_secret_key
CLOUDINARY_CLOUD_NAME=your_cloud_name
CLOUDINARY_API_KEY=your_api_key
CLOUDINARY_API_SECRET=your_api_secret
FIREBASE_CREDENTIALS_JSON=../database/firebase-key.json
PORT=7860
```

---

### 4️⃣ Run the Application

#### Option A: Local Development (PC)
```bash
# Terminal 1: Launch the Ingestion Backend
cd cloud_functions
python -m venv venv
# Windows:
.\venv\Scripts\activate
# macOS/Linux:
source venv/bin/activate

pip install -r requirements.txt
python main.py

# Terminal 2: Launch Flutter App
flutter run
```

#### Windows Desktop App
The song server refuses requests without its secret key. You can enter the key in the app under *Backend Connection*, or build it into the app:
```powershell
# 1. Copy the template, then put the server's INGEST_API_KEY in it
copy server_config.json.example server_config.json

# 2. Build the app, or the installers (needs NSIS)
.\build_windows_release.bat
.\build_windows_installer.bat
```
The second script makes two installers in `dist`:

| File | For | Server key |
|---|---|---|
| `SpotifySetup.exe` | Sharing | Not included. The app plays music, but can't add songs unless a key is typed in |
| `SpotifySetup-Private.exe` | Your own computers | Included, so never share or upload it |

The server is the one in the [Android project](https://github.com/JoyalJose54/Spotify_Native_Android). The app looks for it on this PC first, then through the tunnel. `run_backend.bat` starts that one when both projects are in the same folder, and this project's own server otherwise.

#### Option B: Android 24/7 Hosting (Termux)
Run the backend directly on your Android phone with zero memory limits and no datacenter IP blocks:
```bash
# 1. Install prerequisites in Termux
pkg update && pkg upgrade -y
pkg install python ffmpeg nodejs-lts git clang python-cryptography -y

# 2. Clone repository & install dependencies
git clone https://github.com/JoyalJose54/Spotify_clone.git
cd Spotify_clone/cloud_functions
pip install -r requirements.txt --break-system-packages

# 3. Setup credentials
cp .env.example .env
# Fill in your Cloudinary keys & database/firebase-key.json

# 4. Prevent Android from sleeping and run backend
termux-wake-lock
python main.py
```
*Your Flutter app connects automatically via `http://127.0.0.1:8080` (or your phone's local Wi-Fi IP).*

#### Option C: Permanent Ngrok Tunnel & Windows Background Auto-Boot
Run the backend seamlessly on your PC and access it anywhere without changing links on reboot:
1. **Silent Background Execution**:
   - Double-click `run_backend_silent.vbs` (or place a shortcut in `shell:startup` for automatic boot execution).
2. **Visible Mode (with terminal logs)**:
   - Double-click `run_ngrok_backend.bat`.
3. **Stop Services**:
   - Double-click `stop_backend.bat`.
4. **App Connection**:
   - In the app's Ingestion screen, tap the status badge to switch between **Internet Tunnel** and **Local PC Backend** with a single tap.

---

## 🗂 Database Schema

<details>
<summary>📀 <strong>tracks</strong> collection</summary>

```json
{
  "id": "0MHtdGtxPhDGlfDnj957",
  "title": "Blinding Lights",
  "artist": "The Weeknd",
  "album": "After Hours",
  "secure_url": "https://res.cloudinary.com/.../audio/blinding-lights.m4a",
  "imageUrl": "https://res.cloudinary.com/.../covers/after-hours.jpg",
  "duration_ms": 200040,
  "trackNumber": 1,
  "isExplicit": false,
  "title_lc": "blinding lights",
  "artist_lc": "the weeknd",
  "alias_keys": ["blinding lights||the weeknd"],
  "video_id": "4NRXx6U8ABQ",
  "addedAt": "2026-05-17T17:53:51Z"
}
```
</details>

<details>
<summary>📋 <strong>playlists</strong> collection</summary>

```json
{
  "name": "Late Night Vibes",
  "description": "Chill beats and atmospheric melodies",
  "imageUrl": "https://res.cloudinary.com/.../covers/playlist.jpg",
  "owner": "Joyal Jose",
  "trackIds": [
    "0MHtdGtxPhDGlfDnj957",
    "0NmJlF16GQUcsfRZXDU3"
  ],
  "likes": 42,
  "isSpotifyOwned": false,
  "createdAt": "2026-06-01T12:00:00Z"
}
```
</details>

<details>
<summary>👤 <strong>users</strong> collection</summary>

| Path | Holds |
|---|---|
| `users/{uid}.playlistOrder` | The library's order, as playlist IDs (also `liked_songs` and `downloads`) |
| `users/{uid}/likedSongs/{songId}` | One liked song, with `likedAt` |
| `users/{uid}/playCounts/{songId}` | How often a song was played (after 30 seconds, or half of a shorter song) |
| `users/{uid}/recentlyPlayed/{songId}` | When a song was last played |
| `users/{uid}/songRequests/{id}` | The waiting list |

</details>

---

## 🔒 Security & Credentials

> [!IMPORTANT]
> **No secret keys, private credentials, or live certificates are ever checked into this repository.**

All configuration and secrets are maintained strictly via environment variables and ignored template patterns:

| Sensitive File | Purpose | Sample Template |
|---|---|---|
| `android/app/google-services.json` | Firebase Android configuration | `google-services.json.example` |
| `database/firebase-key.json` | Firebase Admin SDK credentials | `database/firebase-key.json.example` |
| `cloud_functions/.env` | Cloudinary and API keys | `cloud_functions/.env.example` |
| `server_config.json` | The song server's secret key and address | `server_config.json.example` |
| `assets/cookies/yt_cookies.txt` | YouTube session tokens (optional) | `assets/cookies/yt_cookies.txt.example` |

> [!WARNING]
> **The Python server needs a key.** Set `INGEST_API_KEY` in `cloud_functions/.env` and enter the same key in the app under *Backend Connection*. Without it, the server refuses to search, add or delete songs. Keep the key private.

Only download music you have the right to use. Ensure that your local `.env` and `*.json` keys remain strictly uncommitted. `.gitignore` is comprehensively configured to safeguard these assets automatically.

---

## 📁 Project Structure

```
Spotify_clone/
├── android/                               # Native Android configuration (Kotlin DSL)
│   ├── app/
│   │   ├── build.gradle.kts               # App-level build config
│   │   └── src/main/                      # AndroidManifest & application assets
│   ├── build.gradle.kts                   # Root Android gradle configuration
│   └── settings.gradle.kts                # Plugin and dependency resolution
│
├── cloud_functions/                       # Python Ingestion & Processing Microservice
│   ├── main.py                            # Flask server entrypoint & API endpoints
│   ├── requirements.txt                   # Microservice dependencies
│   ├── README_DEPLOY.md                   # Deployment notes
│   └── .env.example                       # Environment variables template
│
├── database/                              # Database maintenance & ingestion utilities
│   ├── edits/                             # Export, CSV import and cover upgrade scripts
│   └── firebase-key.json.example          # Service account key template
│
├── lib/                                   # Flutter Core Codebase
│   ├── main.dart                          # App entry, Firebase & AudioService setup
│   ├── models/
│   │   └── models.dart                    # Song, Playlist, Artist models & deserializers
│   ├── providers/
│   │   ├── app_provider.dart              # Audio playback & Authentication providers
│   │   └── ingestion_provider.dart        # Real-time ingestion state management
│   ├── config/
│   │   └── server_config.dart             # Server key and address, given at build time
│   ├── screens/
│   │   ├── desktop/                       # Windows screens; widgets/ has the menus, lyrics, queue, Wrapped
│   │   ├── home/                          # Home feed, recommendations, playlists
│   │   ├── library/                       # User library, liked songs, following artists
│   │   ├── search/                        # Universal search & category browse
│   │   ├── playlist/                      # Playlist detail, sorting, multi-select batch
│   │   └── player/                        # Now Playing screen and queue
│   ├── services/
│   │   ├── firebase_service.dart          # Reactive Firestore streams & batch operations
│   │   ├── ingestion_service.dart         # Backend communication layer
│   │   ├── downloads_service.dart         # Offline songs
│   │   ├── lyrics_service.dart            # Lyrics from LRCLIB
│   │   ├── waiting_list_service.dart      # Songs saved for when the server is on
│   │   ├── library_lock.dart              # All Songs password
│   │   └── desktop_audio_engine.dart      # Windows playback and equalizer
│   ├── theme/
│   │   ├── app_theme.dart                 # Spotify color tokens, theme configurations
│   │   └── spotify_fonts.dart             # Typography definitions (Spotify Mix UI)
│   ├── utils/                             # Duplicate matching, play queue, playlist order
│   └── widgets/                           # Reusable UI widgets & mini-player
│
└── assets/                                # Static application assets
    ├── fonts/                             # Custom typography font files
    ├── icons/                             # SVG & WebP vector assets
    └── images/                            # Branding logos & graphics
```

---

## 🤝 Contributing

Contributions, feedback, and suggestions are welcome!

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feat/AmazingFeature`)
3. Commit your Changes (`git commit -m 'feat: add amazing feature'`)
4. Push to the Branch (`git push origin feat/AmazingFeature`)
5. Open a Pull Request

---

<div align="center">

Crafted  by [Joyal Jose](https://github.com/JoyalJose54)

⭐ **Star this repository if you enjoyed building or exploring this project!**

</div>

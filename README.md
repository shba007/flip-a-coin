<p align="center">
  <img src="./icon.svg" alt="Flip a Coin Logo" width="96" />
</p>

<h1 align="center">Flip a Coin</h1>

<p align="center">
  <strong>A minimalist 3D coin toss experience featuring 8 collectible bullion coins for Web, Desktop, and Mobile — built in pure Godot 4.8.</strong>
</p>

<p align="center">
  <img src="./public/preview.gif" alt="Flip a Coin Preview" width="100%" />
</p>

---

### Features

- **8 Procedural 3D Bullion Coins** — Generated at runtime (`ArrayMesh`) with a 160-reed milled rim, rounded bevel, 45° diamond knurling, and custom Heads/Tails SDF emblems (**Swyftx**, **Bitcoin**, **Ethereum**, **Solana**, **XRP**, **Tether**, **Cardano**, and **Tron**).
- **Cinematic Camera & 4-Point Rim Glint** — Starts top-down over a radial spotlight table, sweeps to a 3/4 side hero angle at the apex with a custom additive star-glint shader, and returns top-down as the coin settles.
- **Device-Adaptive Hold & Release** — Touch & swipe-up hold/release on mobile/mobile-web; Left-Click or `Space` hold/release on desktop/desktop-web (with quick-tap fallback and mobile haptics).
- **Zero-Asset Procedural Audio** — Synthesizes metallic coin-flick harmonics and 3-tap table bounce clinks via `AudioStreamGenerator`.
- **Lightweight & Containerized** — No heavy 3D `.glb` or `.wav` bloat; ships cleanly as a PWA or Nginx Docker image.

---

### Controls

| Platform | Action |
| :--- | :--- |
| **Desktop / Web (Desktop)** | Hold **Left-Click** or **`Space`** to charge, release to flip · **Drag Left/Right** or **`←` / `→`** to switch coins |
| **Mobile / Web (Mobile)** | **Touch & Hold** (optionally swipe up for extra power), release to flip · **Swipe Left/Right** to switch coins |

---

### Development & Deployment

#### Run Locally in Godot
1. Open **Godot 4.8** and import `project.godot`.
2. Press **`F5`** to run on Desktop, or use **Web Remote Debug** to preview in browser.

#### Build & Serve with Docker
```bash
docker compose up --build
```
The Web export is served via Nginx on **`http://localhost:3600`**.

---

### License

Published under the [GNU GPLv3](LICENSE) license.

<br>

<a href="https://github.com/Modest-Human-Brands/modest-human-brands/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Modest-Human-Brands/modest-human-brands" alt="Contributors" />
</a>

# STRIKEZONE v3 (Final Release) — Publish & Play With Friends

## 1. Open & Publish in Roblox Studio (~2 min)
1. Extract **`STRIKEZONE_Complete-v3.zip`**.
2. Double-click **`STRIKEZONE-v3.rbxlx`** to open it in **Roblox Studio**.
   - You will immediately see the **pre-baked 3D Lobby Sky-Hub** (holo ring, 4 corner light pylons, glass rails, dual-sided `STRIKEZONE` arch monolith) with **Unified Lighting** (`Realistic`) already enabled.
3. Click **File → Publish** → name it **STRIKEZONE** → choose Genre & Description → **Save**.
4. Open **File → Publish** again → click **Continue** → complete the Content Ratings Questionnaire → **Publish**.
5. Open **Creator Dashboard → STRIKEZONE → Publish settings → Manage Audience → Manage access**:
   - Under **Public**, toggle **Friends** ON for private play with friends, or leave OFF for everyone.
6. In Studio, open **File → Experience Settings → Security** → enable **Enable Studio Access to API Services** → **Save** (enables persistent `DataStoreService` profiles with Session Locking).
7. Share the game URL with your friends and jump in!

## 2. Optional Polish (Audio & Robux Passes)
- **Audio:** Follow `audio/AUDIO_UPLOAD_GUIDE.md` to upload all 20 included `.wav` SFX files and paste their `rbxassetid://` IDs into `SoundController`.
- **Robux GamePasses & Coin Packs:** Replace `0` IDs in `ReplicatedStorage/Shared/Config/ShopConfig` after creating them on Creator Dashboard. (In-game **Strike Coins** purchases for skins, charms, kill effects, and the Season 1 Battle Pass work immediately out of the box!)
- **Automated CLI / GitHub Actions Publishing:** Run `bash publish_open_cloud.sh STRIKEZONE-v3.rbxlx` with a **user-owned** `ROBLOX_API_KEY` (`universe:publish`) and `ROBLOX_PLACE_ID`, or push to GitHub using `.github/workflows/publish-roblox.yml`.

## 3. Complete Feature Set Included
- **10-Tab Modern FPS Sidebar UI:** `PLAY`, `LOADOUT`, `WEAPONS`, `SKINS`, `BATTLE PASS`, `SHOP`, `MISSIONS`, `LEADERBOARD`, `PROFILE`, `SETTINGS`.
- **6 Modes:** 1v1 Duel (Public or Private 4-char Room Code), 2v2 Strike, 3v3 Tactical, 4v4 Arena (with **Center Control Zone Objective**!), Free For All, Practice Range.
- **5 Original Arena Maps + Lobby Sky-Hub:** Cyber Arena, Neon District, Desert Outpost, Arctic Base, Industrial Zone.
- **8 Sculpted 3D Weapons + Live Rotating 3D `ViewportFrame` Previews + Inspect `[F]` + Gloved Arms + R6/R15 3P props.**
- **Weapon-Specific Crosshairs** (`Cross`, Shotgun `Brackets`, Sniper/Revolver `Hairline`, Knife `Dot`), **Sniper Scope Overlay**, **Directional Damage Indicator**, **Object-Pooled FX** (`FXPool`).
- **Cosmetics (Zero Pay-to-Win):** 7 Skins (incl. animated `Neon`, `Inferno`, `Solaris`), 5 Weapon Charms, 5 Kill Effects, 10-Tier Free + Premium Season 1 Battle Pass.
- **Multiplayer & Security:** Server-authoritative hit/damage/ammo/fire-rate checks, 20 Hz head rewind, accessory hitbox sanitization, Session-Locked `DataStoreService` (`UpdateAsync`), Elo Ranks (`Bronze` → `Elite`), Party Invites, Online Friends List, Matchmaking Queue, Mobile Touch Controls (repositionable, resizable, DataStore-persistent).

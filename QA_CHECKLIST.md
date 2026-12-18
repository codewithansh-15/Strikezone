# STRIKEZONE v3 — Studio QA Playtest Checklist

1. **Automated Unit Tests:** Temporarily enable `ServerScriptService/Server/QA_SelfTest` → press **Play** → confirm Output prints `[STRIKEZONE QA] PASSED ... automated self-tests!` → disable it again before publishing.
2. **Startup Logs:** Confirm `[STRIKEZONE v2] All server services initialized cleanly.` and `[STRIKEZONE v2] All client controllers initialized cleanly.` with zero red errors.
3. **10-Tab Sidebar UI:** Open each tab (`PLAY`, `LOADOUT`, `WEAPONS`, `SKINS`, `BATTLE PASS`, `SHOP`, `MISSIONS`, `LEADERBOARD`, `PROFILE`, `SETTINGS`); confirm live spinning 3D weapon previews in `LOADOUT` and `SKINS`.
4. **Private 1v1 Room Code:** Toggle `PRIVATE: ON` → `HOST MATCH` → note the 4-char code → join from a 2nd Studio Local Server client via `JOIN PRIVATE CODE` → click `START NOW`.
5. **4v4 Objective Zone:** Host `4v4 Arena` → stand on the glowing center cylinder to verify the `ZONE` capture bar shifts color and awards team score ticks.
6. **Crosshairs & Inspect:** Swap between `VX-4 Carbine` (Cross), `Breacher-12` (Brackets ring), `Longbow .338` (Hairline + full-screen scope overlay), and `Strike Blade` (Dot). Press `F` to inspect your weapon and charm.
7. **Practice Range:** Verify stationary & moving armored bots flash white when hit, drop HP bars, burst into your equipped Kill Effect on elimination, and respawn after 1.8s. Slide under the 5.3-stud gate.
8. **Mobile Controls:** Enable `MOBILE HUD: ON` in `SETTINGS` → adjust `Mobile Button Scale` → turn `DRAG BUTTONS: ON` → move a button → stop/restart Play to confirm the layout persisted.
9. **Persistence:** Verify Strike Coins, skins, charms, kill effects, Battle Pass claims, and settings persist after enabling *Studio Access to API Services*.

Вот актуальная английская версия лендинга под **v1.1**:

```markdown
<div align="center">

# 🎯 SmoothESP v1.1

**Next-Generation Server-Side Through-Wall BOX ESP for Counter-Strike 1.6**

`Counter-Strike 1.6` • `ReHLDS + ReGameDLL` • `AMX Mod X 1.9.0+` • `Version 1.1`

*No choppy 10 Hz beams. No manual client-side install. Client-side interpolation between server snapshots.*

[GitHub](https://github.com/Suprik777/SmoothESP) • [Releases](https://github.com/Suprik777/SmoothESP/releases) • [YouTube Demo](https://youtu.be/-F78N9czM-k)

[English](README.md) | [Русский](README.ru.md)

</div>

---

## 🎥 Gameplay & Spectator Demo

https://github.com/user-attachments/assets/774138bc-f82d-42c7-bf28-b5622c01704d

**▶️ [Watch on YouTube](https://youtu.be/-F78N9czM-k)**

---

## ⚡ Why SmoothESP?

Many classic admin ESP plugins rely on timer-based `TE_BEAMPOINTS` temporary entities, which stutter at 10 Hz, lag behind moving targets, and distort across long distances. **SmoothESP** takes a different approach:

| Feature | Typical Classic Admin ESP (`TE_BEAMPOINTS`) | **SmoothESP v1.1** |
| :--- | :---: | :---: |
| **Rendering Method** | Temporary beams (10 Hz timers) | **Long-lived, reused `info_null` sprite markers (hidden with `EF_NODRAW`)** |
| **Visual Smoothness** | Choppy / Flickering | **Client-side interpolation between server snapshots; no 10 Hz temp-entity respawn** (depends on tickrate, `cl_updaterate`, client FPS) |
| **Update Throttling** | Fixed 10 Hz timer | **✅ `amx_wh_update_rate` default 200 Hz (range 20..500), twice `cl_updaterate 100`; rate-compensated EMA and time-based lead** |
| **Ping & `ex_interp` Compensation** | ❌ None (boxes lag behind strafes) | **✅ Alive-viewer camera lead from periodic `ex_interp` query + live `ping/2`; spectator camera follows the actual observed eye** |
| **Wall Depth Projection** | ❌ Distorted perspective | **✅ Smart `wall_margin` parking & distance-based thickness scaling** |
| **Stance Adaptation** | Static size | **✅ Dynamic Standing & Crouching (`FL_DUCKING`) boxes** |
| **Spectator Modes** | Basic | **✅ 1st Person, 3rd Person & Free Roam (`OBS_ROAMING`)** |
| **32-Slot Stability** | High network/tempentity spam | **✅ On-demand allocation, 256-marker cap, validated edicts & anti-flood** |

---

## ✨ Key Features

* **Long-Lived Sprite Markers:** `info_null` entities with custom BOX sprites are reused and hidden with `EF_NODRAW` instead of being respawned every 100 ms; the GoldSrc engine interpolates their positions between server snapshots.
* **Client-Side Interpolation:** marker position and scale are interpolated between server snapshots; actual smoothness depends on server tickrate, `cl_updaterate` and client FPS.
* **Throttled Updates (`amx_wh_update_rate`):** `FM_StartFrame` updates positions at `200.0` Hz by default (range `20.0..500.0`), twice `cl_updaterate 100`, so network snapshots are not skipped. EMA smoothing is compensated for the selected rate and camera lead is expressed in seconds, independent of skipped server frames.
* **Alive-Viewer Camera Lead (`camera_lead`):** a periodic `ex_interp` query plus live `ping/2` extrapolates the camera eye for an alive viewer; in spectator modes the camera follows the actual observed eye.
* **Smart Wall Projection (`wall_margin`):** parks markers cleanly in front of the first wall hit while scaling outline thickness with distance.
* **Near-Wall Anti-Jitter:** hysteresis at roughly 55 / 62 units hides markers while the camera is moving directly against a wall and restores them when it stops, steps back or pulls away.
* **Admin Quality-of-Life:** auto-enables ESP for eligible admins on death or when joining spectators (`amx_wh_auto_spec 1`); `R` / `+reload` (`IN_RELOAD`) toggles BOX for dead/spectating players; loads the included `smooth_esp.cfg` and creates it if missing.
* **Cached Cvars & Live Updates:** all `amx_wh_*` values are cached on load and refreshed through `hook_cvar_change`; hot paths such as `FM_StartFrame` do not read cvars directly, and `read_flags()` runs only on load or flag change.
* **Instant Disable Cleanup:** `amx_wh_enable 0` clears active modes and removes markers immediately in the cvar-change callback.
* **Production Hardened:** on-demand marker allocation with a global 256-marker cap, edict-reuse protection, strict index validation, cvar clamping, and command anti-flood cooldowns for 32-slot servers.

---

## 📦 Installation

1. Download the latest **`SmoothESP_v1.1.zip`** from the **[Releases](https://github.com/Suprik777/SmoothESP/releases)** page.
2. Enable `fakemeta` and `cstrike` in `addons/amxmodx/configs/modules.ini`. HamSandwich, CSX and ReAPI are not required.
3. Extract the `cstrike/` folder into your server root directory (merge folders). Sprites are server-precached, so no manual client-side install is needed.
4. *(Optional)* If you run **AMX Mod X 1.9.0**, recompile `smooth_esp.sma` using your local compiler and replace `smooth_esp.amxx` in `addons/amxmodx/plugins/`.
5. Add `smooth_esp.amxx` to `addons/amxmodx/configs/plugins.ini`.
6. Restart the server or change the map. The plugin loads the included `addons/amxmodx/configs/plugins/smooth_esp.cfg` and creates it if missing. Remove duplicate `amx_wh_*` entries from `amxx.cfg` and `server.cfg` so they cannot override the plugin config (`amxx.cfg` may execute after the plugin config).

---

## 🎮 Commands

| Command | Context | Description |
| :--- | :--- | :--- |
| `wh` | Console | Toggle BOX ESP on / off |
| `/wh` or `.wh` | Chat (`say` / `say_team`) | Toggle BOX ESP on / off |
| `R` / `+reload` (`IN_RELOAD`) | Dead / Spectator | Toggle BOX ESP ON / OFF when `amx_wh_spec_reload_toggle` is enabled |
| `wh_info` | Console | Print diagnostics (`ping`, `ex_interp`, config path, nearest target) |

---

## ⚙️ Configuration (`smooth_esp.cfg`)

The plugin loads the included `addons/amxmodx/configs/plugins/smooth_esp.cfg` and creates it if missing:

```cfg
amx_wh_enable "1"              // Master switch (1 = enabled, 0 = disabled)
amx_wh_admin_only "1"          // 1 = admins only, 0 = all non-bot players
amx_wh_admin_flag "d"          // Required admin flag (default: 'd' = ADMIN_BAN)
amx_wh_spec_only "0"           // 1 = dead/spectators only, 0 = allow alive players
amx_wh_auto_spec "1"           // 1 = auto-enable admins with amx_wh_admin_flag on death / spectate
amx_wh_spec_reload_toggle "1"  // 1 = toggle ON/OFF with R / +reload (IN_RELOAD) while spectating
amx_wh_only_enemies "1"        // 1 = mark enemies only (alive viewer), 0 = all other players and bots
amx_wh_only_hidden "0"         // 1 = mark only targets behind walls, 0 = always
amx_wh_max_users "8"           // Max concurrent ESP users; 256-marker cap is separate
amx_wh_brightness "255"        // Outline brightness (1..255)
amx_wh_thickness "7.0"         // Outline thickness per 1000 units (1.0..1000.0)
amx_wh_max_border "19"         // Maximum outline thickness (2..19)
amx_wh_wall_margin "14.0"      // Distance in front of wall hit to park marker (0..64)
amx_wh_camera_lead "1"         // 1 = alive-viewer camera lead (ex_interp + ping/2), 0 = off
amx_wh_client_interp "0.01"    // Fallback ex_interp if the client does not answer the cvar query
amx_wh_camera_lead_extra "0.0" // Extra lead tuning in seconds (total clamped to 0..0.5 s)
amx_wh_fov_dot "-1.0"          // FOV culling cosine (-1.0 = off, 0.2 = ~157 deg cone; >1 clamped to 1)
amx_wh_update_rate "200.0"     // ESP update frequency in Hz; default 200 Hz = 2× cl_updaterate 100 (20..500)
```

---

<div align="center">

**Created by vAKTOR**

</div>
```

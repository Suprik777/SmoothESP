<div align="center">

# 🎯 SmoothESP v1.0

**Next-Generation Server-Side Through-Wall BOX ESP for Counter-Strike 1.6**

`Counter-Strike 1.6` • `ReHLDS + ReGameDLL` • `AMX Mod X 1.9.0+` • `Version 1.0`

*No choppy 10 FPS beams. No client-side files. Pure client-interpolated smoothness.*

</div>

---

## 🎥 Gameplay & Spectator Demo



https://github.com/user-attachments/assets/86dca976-50af-45e1-a960-a7b607367fd6



---

## ⚡ Why SmoothESP?

Classic Admin Spectator ESP plugins rely on timer-based `TE_BEAMPOINTS` temporary entities, which stutter at 10 FPS, lag behind moving targets, and distort across long distances. **SmoothESP** reimagines server-side ESP from the ground up:

| Feature | Classic Admin ESP (`TE_BEAMPOINTS`) | **SmoothESP v1.0** |
| :--- | :---: | :---: |
| **Rendering Method** | Temporary beams (10 Hz timers) | **Persistent `info_null` sprites (Client-Interpolated)** |
| **Visual Smoothness** | Choppy / Flickering | **60–100+ FPS Native Client Interpolation** |
| **Ping & `ex_interp` Compensation** | ❌ None (boxes lag behind strafes) | **✅ Real-time `ex_interp + ping/2` camera lead** |
| **Wall Depth Projection** | ❌ Distorted perspective | **✅ Smart `wall_margin` parking & thickness scaling** |
| **Stance Adaptation** | Static size | **✅ Dynamic Standing & Crouching (`FL_DUCKING`) boxes** |
| **Spectator Modes** | Basic | **✅ 1st Person, 3rd Person & Free Roam (`OBS_ROAMING`)** |
| **32-Slot Stability** | High network/tempentity spam | **✅ Lazy allocation, 256 marker cap & anti-flood** |

---

## ✨ Key Features

* **Ultra-Smooth Client Interpolation:** Persistent `info_null` entities with custom box sprites allow the GoldSrc engine to interpolate positions natively between server snapshots.
* **Latency & `ex_interp` Compensation (`camera_lead`):** Queries client `ex_interp` and accounts for one-way ping so outlines stay locked onto moving targets during fast strafes and mouse flicks.
* **Smart Wall Projection (`wall_margin`):** Parks markers cleanly in front of obstacles while scaling outline thickness based on distance.
* **Near-Wall Anti-Jitter:** Automatically hides markers while moving directly against a wall (`< 55` units) to eliminate near-plane projection distortion, restoring them the instant you stop or step back.
* **Admin Quality-of-Life:** Auto-enables upon death or joining spectators (`amx_wh_auto_spec 1`), supports instant **Reload (`R`)** toggling, and auto-generates `smooth_esp.cfg`.
* **Production Hardened:** Edict-reuse protection, strict index validation, cvar clamping, and command anti-flood cooldowns for 32-slot servers.

---

## 📦 Installation

1. Download the latest **`SmoothESP_v1.0.zip`** from the **[Releases](../../releases)** page.
2. Enable `fakemeta` and `cstrike` in `addons/amxmodx/configs/modules.ini`.
3. Extract the `cstrike/` folder into your server root directory (merge folders).
4. *(Optional)* If you run **AMX Mod X 1.9.0**, recompile `smooth_esp.sma` using your local compiler and replace `smooth_esp.amxx` in `addons/amxmodx/plugins/`.
5. Add `smooth_esp.amxx` to `addons/amxmodx/configs/plugins.ini`.
6. Restart the server or change the map. Configure your settings in the auto-generated `addons/amxmodx/configs/plugins/smooth_esp.cfg`.

---

## 🎮 Commands

| Command | Context | Description |
| :--- | :--- | :--- |
| `wh` | Console | Toggle BOX ESP on / off |
| `/wh` or `.wh` | Chat (`say` / `say_team`) | Toggle BOX ESP on / off |
| `R` (`+reload`) | Dead / Spectator | Quick toggle BOX ESP ON / OFF |
| `wh_info` | Console | Print diagnostics (`ping`, `ex_interp`, config path) |

---

## ⚙️ Configuration (`smooth_esp.cfg`)

The plugin automatically generates and executes `addons/amxmodx/configs/plugins/smooth_esp.cfg` on first launch:

```cfg
amx_wh_enable "1"              // Master switch (1 = enabled, 0 = disabled)
amx_wh_admin_only "1"          // 1 = admins only, 0 = all players
amx_wh_admin_flag "d"          // Required admin flag (default: 'd' = ADMIN_BAN)
amx_wh_spec_only "0"           // 1 = dead/spectators only, 0 = allow alive players
amx_wh_auto_spec "1"           // 1 = auto-enable for admins on death / spectate
amx_wh_spec_reload_toggle "1"  // 1 = toggle ON/OFF with Reload (R) while spectating
amx_wh_only_enemies "1"        // 1 = mark enemies only, 0 = all players
amx_wh_only_hidden "0"         // 1 = mark only targets behind walls, 0 = always
amx_wh_max_users "8"           // Max concurrent ESP users (edict protection)
amx_wh_brightness "255"        // Outline brightness (1..255)
amx_wh_thickness "7.0"         // Outline thickness per 1000 units
amx_wh_max_border "19"         // Maximum outline thickness
amx_wh_wall_margin "14.0"      // Distance in front of wall hit to park marker
amx_wh_camera_lead "1"         // 1 = compensate ping & ex_interp, 0 = off
amx_wh_client_interp "0.01"    // Fallback ex_interp if client blocks query
amx_wh_camera_lead_extra "0.0" // Extra lead tuning in seconds
amx_wh_fov_dot "-1.0"          // FOV culling cosine (-1.0 = off, 0.2 = ~157 deg cone)
```

---

<div align="center">

**Created by vAKTOR**

</div>

/*
    SmoothESP 1.1 by vAKTOR
    Server-side through-wall BOX ESP for CS 1.6 (ReHLDS / ReGameDLL, AMXX 1.9+).

    Commands (client console or chat):
      wh                    - toggle BOX ESP
      wh_info               - print settings, config path and nearest target state
      /wh, .wh (in chat)    - same as wh

    Cvars are stored in addons/amxmodx/configs/plugins/smooth_esp.cfg:
      amx_wh_enable               1     master switch (1 = enabled, 0 = disabled)
      amx_wh_admin_only           1     1 = only admins with amx_wh_admin_flag
      amx_wh_admin_flag           d     required admin flag(s), parsed by read_flags()
      amx_wh_only_enemies         1     1 = only enemies, 0 = all other players/bots
      amx_wh_only_hidden          0     1 = draw only through walls, 0 = always
      amx_wh_brightness           255   marker brightness (1..255)
      amx_wh_thickness            7.0   BOX outline world units per 1000 units
      amx_wh_max_border           19    maximum BOX outline thickness (2..19)
      amx_wh_wall_margin          14.0  world units in front of a wall for parking
      amx_wh_camera_lead          1     1 = compensate ex_interp + ping/2
      amx_wh_client_interp        0.01  fallback client ex_interp in seconds
      amx_wh_camera_lead_extra    0.0   extra camera lead in seconds
      amx_wh_max_users            8     max simultaneous ESP users (1..32)
      amx_wh_spec_only            0     1 = only dead/spectating players, 0 = alive too
      amx_wh_fov_dot              -1.0  FOV culling cosine; -1 = off
      amx_wh_auto_spec            1     1 = auto-enable for admins when dead/spectator
      amx_wh_spec_reload_toggle   1     1 = R toggles ESP while dead/spectating
      amx_wh_update_rate          200.0 ESP update frequency in Hz (20..500)

    Installation:
      1. Copy addons/ and sprites/ into the cstrike folder.
      2. Add "smooth_esp.amxx" to addons/amxmodx/configs/plugins.ini.
      3. The plugin creates and executes
         addons/amxmodx/configs/plugins/smooth_esp.cfg automatically.
      4. Edit settings there; remove duplicate amx_wh_* lines from
         amxx.cfg / server.cfg so they cannot override the plugin config.

    Sprites: sprites/wh_box10.spr, sprites/wh_box10_c.spr.
*/

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <hlsdk_const>

#define PLUGIN      "SmoothESP"
#define VERSION     "1.1"
#define AUTHOR      "vAKTOR"
#define CONFIG_PATH "addons/amxmodx/configs/plugins/smooth_esp.cfg"

#define ESP_MAX_ENT      4096
#define ESP_MAX_MARKERS  256
#define WH_ENTITY_MAGIC  0x53455350

#define WH_BORDER_MIN    2
#define WH_BORDER_MAX    19

#define MODE_NONE        0
#define MODE_BOX         1

#define MODEL_STAND      0
#define MODEL_CROUCH     1

#define OBS_IN_EYE       4

#define WH_BOX_SCALE_STAND   0.83
#define WH_BOX_Z_STAND      -2.5
#define WH_BOX_SCALE_CROUCH  1.09
#define WH_BOX_Z_CROUCH      10.5

#define WH_RENDERFX      14
#define WH_RENDERMODE    kRenderGlow
#define WH_EF_FORCEVIS   2048

#define WH_NEAR_CLIP         4.0
#define WH_BEHIND_HIT        5.0
#define WH_MIN_PLACE_RATIO   0.28

#define WH_WALL_MOVE_HIDE_DIST  55.0
#define WH_WALL_MOVE_SHOW_DIST  62.0
#define WH_WALL_MOVE_SPEED       5.0

#define WH_EMA_FULL_DIST       200.0
#define WH_EMA_MIN_DIST         75.0
#define WH_EMA_MIN_ALPHA        0.45
#define WH_EMA_RESET_JUMP      128.0
#define WH_EMA_REF_RATE        100.0

#define WH_UPDATE_RATE_MIN      20.0
#define WH_UPDATE_RATE_MAX     500.0
#define WH_UPDATE_RATE_DEF     200.0

#define WH_CHASE_BACK           80.0
#define WH_CHASE_BACK_MARGIN     4.0

#define WH_LEAD_MAX          0.5
#define WH_INTERP_RETRY      2.0
#define WH_INTERP_REFRESH    5.0
#define WH_INTERP_TRIES      4

#define WH_CMD_COOLDOWN      0.8
#define WH_INFO_COOLDOWN     2.0
#define WH_RELOAD_COOLDOWN   0.4
#define WH_LOG_COOLDOWN      1.0

new const SPR_STAND[]  = "sprites/wh_box10.spr"
new const SPR_CROUCH[] = "sprites/wh_box10_c.spr"

new g_iMode[MAX_PLAYERS + 1]
new g_iEspEnt[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new g_iEspModel[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new g_iEspFrame[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new bool:g_bEspShown[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new g_iEspOwner[ESP_MAX_ENT]
new g_iEspMarkers = 0

new Float:g_fClientInterpVal[MAX_PLAYERS + 1]
new g_iInterpAnswered[MAX_PLAYERS + 1]
new g_iInterpCalls[MAX_PLAYERS + 1]
new Float:g_fNextInterpQuery[MAX_PLAYERS + 1]
new bool:g_bAutoSpecOff[MAX_PLAYERS + 1]
new bool:g_bAutoOn[MAX_PLAYERS + 1]
new bool:g_bWasAlive[MAX_PLAYERS + 1]
new bool:g_bReloadHeld[MAX_PLAYERS + 1]
new Float:g_fNextWhCmd[MAX_PLAYERS + 1]
new Float:g_fNextWhInfo[MAX_PLAYERS + 1]
new Float:g_fNextReloadCmd[MAX_PLAYERS + 1]
new Float:g_fNextLog[MAX_PLAYERS + 1]

new Float:g_fEmaPos[MAX_PLAYERS + 1][MAX_PLAYERS + 1][3]
new bool:g_bEmaInit[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new Float:g_fEmaRatio[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new bool:g_bEmaRatioInit[MAX_PLAYERS + 1][MAX_PLAYERS + 1]
new g_iLastViewMode[MAX_PLAYERS + 1]
new bool:g_bWallMoveHide[MAX_PLAYERS + 1][MAX_PLAYERS + 1]

new pEnabled, pAdminOnly, pAdminFlag, pOnlyEnemies, pOnlyHidden, pBrightness
new pThickness, pMaxBorder, pWallMargin
new pCamLead, pClientInterp, pLeadExtra, pMaxUsers, pSpecOnly
new pFovDot, pAutoSpec, pSpecReloadToggle, pUpdateRate

// Cached and clamped cvar values (updated on init and via hook_cvar_change).
new bool:g_bEnabled
new bool:g_bAdminOnly
new g_iAdminFlags
new bool:g_bOnlyEnemies
new bool:g_bOnlyHidden
new g_iBrightness
new Float:g_fThickness
new g_iMaxBorder
new Float:g_fWallMargin
new bool:g_bCamLead
new Float:g_fClientInterp
new Float:g_fLeadExtra
new g_iMaxUsers
new bool:g_bSpecOnly
new Float:g_fFovDot
new bool:g_bAutoSpec
new bool:g_bSpecReloadToggle
new Float:g_fUpdateRate = WH_UPDATE_RATE_DEF
new Float:g_fNextUpdate = 0.0
new g_szAdminFlag[32]

new g_bAdminFlagWarned = 0

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR)

	register_clcmd("wh", "cmdWh")
	register_clcmd("wh_info", "cmdWhInfo")
	register_clcmd("say /wh", "cmdWhChat")
	register_clcmd("say_team /wh", "cmdWhChat")
	register_clcmd("say .wh", "cmdWhChat")
	register_clcmd("say_team .wh", "cmdWhChat")

	pEnabled = create_cvar("amx_wh_enable", "1",
		.description = "Master switch: 1 = SmoothESP enabled, 0 = disabled and all markers removed.")
	pAdminOnly = create_cvar("amx_wh_admin_only", "1",
		.description = "1 = only admins holding the flag(s) from amx_wh_admin_flag may use ESP, 0 = everyone.")
	pAdminFlag = create_cvar("amx_wh_admin_flag", "d",
		.description = "Required admin access flag(s) parsed with read_flags(); default d = ADMIN_BAN. Empty/invalid denies admin access.")
	pOnlyEnemies = create_cvar("amx_wh_only_enemies", "1",
		.description = "1 = mark only enemies of the viewer, 0 = mark all other players/bots.")
	pOnlyHidden = create_cvar("amx_wh_only_hidden", "0",
		.description = "1 = mark targets only when behind a wall, 0 = always.")
	pBrightness = create_cvar("amx_wh_brightness", "255",
		.description = "Marker colour/brightness, clamped to 1..255.")
	pThickness = create_cvar("amx_wh_thickness", "7.0",
		.description = "BOX outline thickness in world units per 1000 units of distance.")
	pMaxBorder = create_cvar("amx_wh_max_border", "19",
		.description = "Maximum BOX outline thickness in world units, clamped to 2..19.")
	pWallMargin = create_cvar("amx_wh_wall_margin", "14.0",
		.description = "World units in front of the first wall hit where a through-wall marker is parked, clamped to 0..64.")
	pCamLead = create_cvar("amx_wh_camera_lead", "1",
		.description = "1 = extrapolate predicted camera eye by ex_interp + ping/2, 0 = off.")
	pClientInterp = create_cvar("amx_wh_client_interp", "0.01",
		.description = "Fallback ex_interp in seconds for clients that do not answer the cvar query.")
	pLeadExtra = create_cvar("amx_wh_camera_lead_extra", "0.0",
		.description = "Extra seconds added to the camera lead (tuning, e.g. 0.01-0.03).")
	pMaxUsers = create_cvar("amx_wh_max_users", "8",
		.description = "Maximum number of players with ESP active at once, clamped to 1..32.")
	pSpecOnly = create_cvar("amx_wh_spec_only", "0",
		.description = "1 = only dead/spectating players may use ESP, 0 = alive players may also use it (default).")
	pFovDot = create_cvar("amx_wh_fov_dot", "-1.0",
		.description = "FOV culling cosine; -1 = off, 0.2 = ~157 degree cone.")
	pAutoSpec = create_cvar("amx_wh_auto_spec", "1",
		.description = "1 = auto-enable BOX for eligible admins when they die or join spectators, 0 = off.")
	pSpecReloadToggle = create_cvar("amx_wh_spec_reload_toggle", "1",
		.description = "1 = R (IN_RELOAD) toggles BOX ON/OFF while dead or spectating, 0 = off.")
	pUpdateRate = create_cvar("amx_wh_update_rate", "200.0",
		.description = "ESP position update frequency in Hz; default 200 Hz is twice cl_updaterate 100 and avoids skipped network snapshots.",
		.has_min = true, .min_val = WH_UPDATE_RATE_MIN,
		.has_max = true, .max_val = WH_UPDATE_RATE_MAX)

	hook_cvar_change(pEnabled, "OnCvarChanged")
	hook_cvar_change(pAdminOnly, "OnCvarChanged")
	hook_cvar_change(pAdminFlag, "OnCvarChanged")
	hook_cvar_change(pOnlyEnemies, "OnCvarChanged")
	hook_cvar_change(pOnlyHidden, "OnCvarChanged")
	hook_cvar_change(pBrightness, "OnCvarChanged")
	hook_cvar_change(pThickness, "OnCvarChanged")
	hook_cvar_change(pMaxBorder, "OnCvarChanged")
	hook_cvar_change(pWallMargin, "OnCvarChanged")
	hook_cvar_change(pCamLead, "OnCvarChanged")
	hook_cvar_change(pClientInterp, "OnCvarChanged")
	hook_cvar_change(pLeadExtra, "OnCvarChanged")
	hook_cvar_change(pMaxUsers, "OnCvarChanged")
	hook_cvar_change(pSpecOnly, "OnCvarChanged")
	hook_cvar_change(pFovDot, "OnCvarChanged")
	hook_cvar_change(pAutoSpec, "OnCvarChanged")
	hook_cvar_change(pSpecReloadToggle, "OnCvarChanged")
	hook_cvar_change(pUpdateRate, "OnCvarChanged")

	register_forward(FM_AddToFullPack, "fw_AddToFullPack")
	register_forward(FM_StartFrame, "fw_StartFrame")
	register_forward(FM_CmdStart, "fw_CmdStart")

	// Initialise cache before configs run, in case cvars are queried early.
	refreshCvarCache()
}

public plugin_cfg()
{
	AutoExecConfig(true, "smooth_esp")
	// Re-sync cache after the config file has set the cvars.
	refreshCvarCache()
	g_fNextUpdate = 0.0
}

public plugin_precache()
{
	precache_model(SPR_STAND)
	precache_model(SPR_CROUCH)
}

public plugin_end()
{
	for (new v = 1; v <= MAX_PLAYERS; v++)
		removeViewerEntities(v)
}

public client_putinserver(id)
{
	if (!(1 <= id <= MAX_PLAYERS))
		return

	removeViewerEntities(id)
	for (new v = 1; v <= MAX_PLAYERS; v++)
	{
		if (v != id)
			removeTargetEntity(v, id)
	}

	g_iMode[id] = MODE_NONE
	g_bAutoSpecOff[id] = false
	g_bAutoOn[id] = false
	g_bWasAlive[id] = false
	g_bReloadHeld[id] = false
	g_iLastViewMode[id] = -1
	g_fNextWhCmd[id] = 0.0
	g_fNextWhInfo[id] = 0.0
	g_fNextReloadCmd[id] = 0.0
	g_fNextLog[id] = 0.0
	g_fNextUpdate = 0.0
	resetViewerEma(id)
	resetInterpState(id)
}

// Hide marker entities from every client except their owner.
public fw_AddToFullPack(es_handle, e, ent, host, hostflags, player, pSet)
{
	if (1 <= ent < ESP_MAX_ENT && g_iEspOwner[ent] != 0)
	{
		if (!pev_valid(ent) || pev(ent, pev_iuser4) != WH_ENTITY_MAGIC)
		{
			g_iEspOwner[ent] = 0
			return FMRES_IGNORED
		}
		if (g_iEspOwner[ent] != host)
			return FMRES_SUPERCEDE
	}

	return FMRES_IGNORED
}

public client_disconnected(id, bool:drop, message[], maxlen)
{
	handleClientLeave(id)
}

stock handleClientLeave(id)
{
	if (!(1 <= id <= MAX_PLAYERS))
		return

	g_iMode[id] = MODE_NONE
	g_bAutoSpecOff[id] = false
	g_bAutoOn[id] = false
	g_bWasAlive[id] = false
	g_bReloadHeld[id] = false
	g_iLastViewMode[id] = -1
	resetViewerEma(id)
	resetInterpState(id)

	removeViewerEntities(id)

	for (new v = 1; v <= MAX_PLAYERS; v++)
	{
		if (v != id)
			removeTargetEntity(v, id)
	}
}

stock cacheAdminFlagString(const flagStr[])
{
	copy(g_szAdminFlag, charsmax(g_szAdminFlag), flagStr)
	g_iAdminFlags = read_flags(g_szAdminFlag)
	if (!g_iAdminFlags && !g_bAdminFlagWarned)
	{
		g_bAdminFlagWarned = 1
		log_amx("[SmoothESP] v%s: amx_wh_admin_flag is empty or invalid; admin access denied.", VERSION)
	}
}

stock Float:clampCvarFloat(Float:value, Float:minVal, Float:maxVal)
{
	if (!(value >= minVal))
		return minVal
	if (value > maxVal)
		return maxVal
	return value
}

stock clampCvarInt(value, minVal, maxVal)
{
	if (value < minVal)
		return minVal
	if (value > maxVal)
		return maxVal
	return value
}

stock refreshCvarCache()
{
	new flagStr[32]
	get_pcvar_string(pAdminFlag, flagStr, charsmax(flagStr))
	cacheAdminFlagString(flagStr)

	g_bEnabled = (get_pcvar_num(pEnabled) != 0)
	g_bAdminOnly = (get_pcvar_num(pAdminOnly) != 0)
	g_bOnlyEnemies = (get_pcvar_num(pOnlyEnemies) != 0)
	g_bOnlyHidden = (get_pcvar_num(pOnlyHidden) != 0)
	g_iBrightness = clampCvarInt(get_pcvar_num(pBrightness), 1, 255)
	g_fThickness = clampCvarFloat(get_pcvar_float(pThickness), 1.0, 1000.0)
	g_iMaxBorder = clampCvarInt(get_pcvar_num(pMaxBorder), WH_BORDER_MIN, WH_BORDER_MAX)
	g_fWallMargin = clampCvarFloat(get_pcvar_float(pWallMargin), 0.0, 64.0)
	g_bCamLead = (get_pcvar_num(pCamLead) != 0)
	g_fClientInterp = clampCvarFloat(get_pcvar_float(pClientInterp), 0.0, WH_LEAD_MAX)
	g_fLeadExtra = clampCvarFloat(get_pcvar_float(pLeadExtra), 0.0, WH_LEAD_MAX)
	g_iMaxUsers = clampCvarInt(get_pcvar_num(pMaxUsers), 1, MAX_PLAYERS)
	g_bSpecOnly = (get_pcvar_num(pSpecOnly) != 0)
	g_fFovDot = clampCvarFloat(get_pcvar_float(pFovDot), -1.0, 1.0)
	g_bAutoSpec = (get_pcvar_num(pAutoSpec) != 0)
	g_bSpecReloadToggle = (get_pcvar_num(pSpecReloadToggle) != 0)
	g_fUpdateRate = clampCvarFloat(get_pcvar_float(pUpdateRate), WH_UPDATE_RATE_MIN, WH_UPDATE_RATE_MAX)
}

public OnCvarChanged(pcvar, const old_value[], const new_value[])
{
	if (pcvar == pEnabled)
	{
		g_bEnabled = (str_to_num(new_value) != 0)
		if (!g_bEnabled)
			disableAllViewers()
	}
	else if (pcvar == pAdminOnly)
		g_bAdminOnly = (str_to_num(new_value) != 0)
	else if (pcvar == pAdminFlag)
		cacheAdminFlagString(new_value)
	else if (pcvar == pOnlyEnemies)
		g_bOnlyEnemies = (str_to_num(new_value) != 0)
	else if (pcvar == pOnlyHidden)
		g_bOnlyHidden = (str_to_num(new_value) != 0)
	else if (pcvar == pBrightness)
		g_iBrightness = clampCvarInt(str_to_num(new_value), 1, 255)
	else if (pcvar == pThickness)
		g_fThickness = clampCvarFloat(str_to_float(new_value), 1.0, 1000.0)
	else if (pcvar == pMaxBorder)
		g_iMaxBorder = clampCvarInt(str_to_num(new_value), WH_BORDER_MIN, WH_BORDER_MAX)
	else if (pcvar == pWallMargin)
		g_fWallMargin = clampCvarFloat(str_to_float(new_value), 0.0, 64.0)
	else if (pcvar == pCamLead)
		g_bCamLead = (str_to_num(new_value) != 0)
	else if (pcvar == pClientInterp)
		g_fClientInterp = clampCvarFloat(str_to_float(new_value), 0.0, WH_LEAD_MAX)
	else if (pcvar == pLeadExtra)
		g_fLeadExtra = clampCvarFloat(str_to_float(new_value), 0.0, WH_LEAD_MAX)
	else if (pcvar == pMaxUsers)
		g_iMaxUsers = clampCvarInt(str_to_num(new_value), 1, MAX_PLAYERS)
	else if (pcvar == pSpecOnly)
		g_bSpecOnly = (str_to_num(new_value) != 0)
	else if (pcvar == pFovDot)
		g_fFovDot = clampCvarFloat(str_to_float(new_value), -1.0, 1.0)
	else if (pcvar == pAutoSpec)
		g_bAutoSpec = (str_to_num(new_value) != 0)
	else if (pcvar == pSpecReloadToggle)
		g_bSpecReloadToggle = (str_to_num(new_value) != 0)
	else if (pcvar == pUpdateRate)
		g_fUpdateRate = clampCvarFloat(str_to_float(new_value), WH_UPDATE_RATE_MIN, WH_UPDATE_RATE_MAX)
}

stock disableAllViewers()
{
	for (new v = 1; v <= MAX_PLAYERS; v++)
	{
		if (g_iMode[v])
		{
			g_iMode[v] = MODE_NONE
			g_bAutoOn[v] = false
			removeViewerEntities(v)
			resetInterpState(v)
		}
	}
}

stock bool:canUseWh(id, bool:notify = true)
{
	if (!(1 <= id <= MAX_PLAYERS) || !is_user_connected(id) || is_user_bot(id))
		return false

	if (!g_bEnabled)
	{
		if (notify)
			client_print(id, print_chat, "[SmoothESP] Disabled by server.")
		return false
	}

	if (g_bAdminOnly)
	{
		if (!g_iAdminFlags || !(get_user_flags(id) & g_iAdminFlags))
		{
			if (notify)
				client_print(id, print_chat, "[SmoothESP] Admins only.")
			return false
		}
	}

	if (g_bSpecOnly && is_user_alive(id))
	{
		if (notify)
			client_print(id, print_chat, "[SmoothESP] Spectators only.")
		return false
	}

	return true
}

stock bool:hasEspSlot(id, bool:notify)
{
	new maxUsers = g_iMaxUsers
	new active = 0
	for (new i = 1; i <= MAX_PLAYERS; i++)
	{
		if (i != id && g_iMode[i] && is_user_connected(i) && !is_user_bot(i))
			active++
	}

	if (active >= maxUsers)
	{
		if (notify)
			client_print(id, print_chat, "[SmoothESP] Server ESP limit reached (%d active users).", maxUsers)
		return false
	}
	return true
}

stock resetInterpState(v)
{
	g_fClientInterpVal[v] = 0.0
	g_iInterpAnswered[v] = 0
	g_iInterpCalls[v] = 0
	g_fNextInterpQuery[v] = 0.0
}

stock Float:clampLead(Float:val)
{
	if (!(val > 0.0))
		return 0.0
	if (val > WH_LEAD_MAX)
		return WH_LEAD_MAX
	return val
}

stock Float:getClientInterp(v)
{
	if (g_iInterpAnswered[v])
		return g_fClientInterpVal[v]
	return g_fClientInterp
}

stock Float:calcViewerLead(v)
{
	if (!g_bCamLead)
		return 0.0

	new Float:lead = getClientInterp(v)
	if (g_fLeadExtra > 0.0)
		lead += g_fLeadExtra

	new ping, loss
	get_user_ping(v, ping, loss)
	if (ping > 0)
		lead += float(ping) * 0.0005

	// Lead is in seconds (ex_interp + ping/2 + extra) and applied to current
	// velocity, so it does not depend on the update throttle or skipped frames.
	return clampLead(lead)
}

stock getViewerCamera(v, Float:cam[3], &obsMode, &camEnt)
{
	cam[0] = 0.0
	cam[1] = 0.0
	cam[2] = 0.0
	obsMode = 0
	camEnt = 0
	if (!(1 <= v <= MAX_PLAYERS))
		return

	new Float:ofs[3]
	pev(v, pev_origin, cam)
	pev(v, pev_view_ofs, ofs)
	cam[0] += ofs[0]
	cam[1] += ofs[1]
	cam[2] += ofs[2]

	if (is_user_alive(v))
		return

	obsMode = pev(v, pev_iuser1)
	if (obsMode == OBS_ROAMING)
	{
		pev(v, pev_origin, cam)
		return
	}
	if (obsMode != OBS_IN_EYE && obsMode != OBS_CHASE_LOCKED
		&& obsMode != OBS_CHASE_FREE && obsMode != OBS_MAP_CHASE)
		return

	new observed = pev(v, pev_iuser2)
	if (!(1 <= observed <= MAX_PLAYERS) || observed == v
		|| !is_user_connected(observed) || !is_user_alive(observed))
		return

	pev(observed, pev_origin, cam)
	pev(observed, pev_view_ofs, ofs)
	cam[0] += ofs[0]
	cam[1] += ofs[1]
	cam[2] += ofs[2]
	camEnt = observed

	if (obsMode == OBS_CHASE_LOCKED || obsMode == OBS_CHASE_FREE
		|| obsMode == OBS_MAP_CHASE)
	{
		new Float:vang[3], Float:fwd[3], Float:back[3]
		pev(observed, pev_v_angle, vang)
		angle_vector(vang, ANGLEVECTOR_FORWARD, fwd)
		back[0] = cam[0] - fwd[0] * WH_CHASE_BACK
		back[1] = cam[1] - fwd[1] * WH_CHASE_BACK
		back[2] = cam[2] - fwd[2] * WH_CHASE_BACK

		new tr, Float:f
		engfunc(EngFunc_TraceLine, cam, back, IGNORE_MONSTERS, observed, tr)
		get_tr2(tr, TR_flFraction, f)

		new Float:len = WH_CHASE_BACK * f
		if (f < 1.0)
		{
			len -= WH_CHASE_BACK_MARGIN
			if (len < 0.0)
				len = 0.0
		}
		cam[0] -= fwd[0] * len
		cam[1] -= fwd[1] * len
		cam[2] -= fwd[2] * len
	}
}

stock Float:getCameraSpeed(v, camEnt)
{
	new ent = camEnt
	if (!ent || !pev_valid(ent))
		ent = v
	if (!(1 <= ent <= MAX_PLAYERS) || !pev_valid(ent))
		return 0.0

	new Float:vel[3]
	pev(ent, pev_velocity, vel)
	return floatsqroot(vel[0] * vel[0] + vel[1] * vel[1] + vel[2] * vel[2])
}

stock resetViewerEma(v)
{
	if (!(1 <= v <= MAX_PLAYERS))
		return

	for (new t = 1; t <= MAX_PLAYERS; t++)
	{
		g_bEmaInit[v][t] = false
		g_bEmaRatioInit[v][t] = false
		g_bWallMoveHide[v][t] = false
	}
}

stock maybeQueryInterp(v)
{
	if (!(1 <= v <= MAX_PLAYERS) || !is_user_connected(v) || is_user_bot(v))
		return

	new Float:now = get_gametime()
	if (now < g_fNextInterpQuery[v])
		return
	if (!g_iInterpAnswered[v] && g_iInterpCalls[v] >= WH_INTERP_TRIES)
		return

	g_iInterpCalls[v]++
	query_client_cvar(v, "ex_interp", "WhCvarQueryResult")
	g_fNextInterpQuery[v] = now + (g_iInterpAnswered[v] ? WH_INTERP_REFRESH : WH_INTERP_RETRY)
}

public WhCvarQueryResult(id, const cvar[], const value[], const params[])
{
	if (!(1 <= id <= MAX_PLAYERS) || !is_user_connected(id))
		return
	if (!equali(cvar, "ex_interp"))
		return

	new Float:val = str_to_float(value)
	if (!(val >= 0.0) || val > WH_LEAD_MAX)
	{
		client_print(id, print_console, "[SmoothESP] client ex_interp query returned '%s' (unusable), keeping %.3f", value, getClientInterp(id))
		return
	}

	g_fClientInterpVal[id] = val
	if (!g_iInterpAnswered[id])
	{
		g_iInterpAnswered[id] = 1
		client_print(id, print_console, "[SmoothESP] client ex_interp = %.3f, camera lead = %.3fs", val, calcViewerLead(id))
	}
	g_fNextInterpQuery[id] = get_gametime() + WH_INTERP_REFRESH
}

stock bool:shouldLog(id)
{
	new Float:now = get_gametime()
	if (now < g_fNextLog[id])
		return false
	g_fNextLog[id] = now + WH_LOG_COOLDOWN
	return true
}

public cmdWh(id)
{
	if (!(1 <= id <= MAX_PLAYERS))
		return PLUGIN_HANDLED

	new Float:now = get_gametime()
	if (now < g_fNextWhCmd[id])
		return PLUGIN_HANDLED
	g_fNextWhCmd[id] = now + WH_CMD_COOLDOWN

	if (!canUseWh(id))
		return PLUGIN_HANDLED

	if (g_iMode[id] == MODE_BOX)
	{
		g_iMode[id] = MODE_NONE
		g_bAutoOn[id] = false
		removeViewerEntities(id)
		g_bAutoSpecOff[id] = true
		client_print(id, print_chat, "[SmoothESP] BOX mode: OFF")
		if (shouldLog(id))
			log_amx("[SmoothESP] v%s: %n (%d) BOX OFF", VERSION, id, id)
	}
	else
	{
		if (!hasEspSlot(id, true))
			return PLUGIN_HANDLED
		g_iMode[id] = MODE_BOX
		g_bAutoOn[id] = false
		g_bAutoSpecOff[id] = false
		resetInterpState(id)
		client_print(id, print_chat, "[SmoothESP] BOX mode: ON")
		if (shouldLog(id))
			log_amx("[SmoothESP] v%s: %n (%d) BOX ON (thickness %.2f, max_border %d)", VERSION, id, id, g_fThickness, g_iMaxBorder)
	}

	return PLUGIN_HANDLED
}

public cmdWhChat(id)
{
	return cmdWh(id)
}

public cmdWhInfo(id)
{
	if (!(1 <= id <= MAX_PLAYERS) || !is_user_connected(id))
		return PLUGIN_HANDLED

	new Float:now = get_gametime()
	if (now < g_fNextWhInfo[id])
		return PLUGIN_HANDLED
	g_fNextWhInfo[id] = now + WH_INFO_COOLDOWN

	client_print(id, print_console, "[SmoothESP] %s v%s by %s mode=%s enabled=%d admin_only=%d admin_flag=%s spec_only=%d only_enemies=%d only_hidden=%d brightness=%d thickness=%.2f max_border=%d",
		PLUGIN, VERSION, AUTHOR,
		g_iMode[id] == MODE_BOX ? "BOX" : "OFF",
		g_bEnabled ? 1 : 0,
		g_bAdminOnly ? 1 : 0,
		g_szAdminFlag,
		g_bSpecOnly ? 1 : 0,
		g_bOnlyEnemies ? 1 : 0,
		g_bOnlyHidden ? 1 : 0,
		g_iBrightness,
		g_fThickness,
		g_iMaxBorder)
	client_print(id, print_console, "[SmoothESP] config=%s wall_margin=%.1f camera_lead=%d client_interp=%.3f lead_extra=%.3f max_users=%d markers=%d fov_dot=%.2f auto_spec=%d reload_toggle=%d update_rate=%.1f",
		CONFIG_PATH,
		g_fWallMargin,
		g_bCamLead ? 1 : 0,
		getClientInterp(id),
		g_fLeadExtra,
		g_iMaxUsers,
		g_iEspMarkers,
		g_fFovDot,
		g_bAutoSpec ? 1 : 0,
		g_bSpecReloadToggle ? 1 : 0,
		g_fUpdateRate)

	new Float:cam[3]
	new obsMode, camEnt
	getViewerCamera(id, cam, obsMode, camEnt)
	new bool:inEye = (obsMode == OBS_IN_EYE)
	new bool:inChase = (obsMode == OBS_CHASE_LOCKED || obsMode == OBS_CHASE_FREE
		|| obsMode == OBS_MAP_CHASE)
	new bool:inRoam = (obsMode == OBS_ROAMING)
	new bool:canPark = (is_user_alive(id) || inRoam || ((inEye || inChase) && camEnt != 0))

	new Float:bestDist = 999999.0
	new bestT = 0
	for (new t = 1; t <= MAX_PLAYERS; t++)
	{
		if (t == id || (inEye && t == camEnt) || !is_user_connected(t) || !is_user_alive(t))
			continue

		new Float:o[3]
		pev(t, pev_origin, o)
		new Float:dx = o[0] - cam[0]
		new Float:dy = o[1] - cam[1]
		new Float:dz = o[2] - cam[2]
		new Float:d = floatsqroot(dx * dx + dy * dy + dz * dz)
		if (d < bestDist)
		{
			bestDist = d
			bestT = t
		}
	}

	client_print(id, print_console, "[SmoothESP] viewer alive=%d view_mode=%d in_eye=%d in_chase=%d roaming=%d cam_ent=%d cam_eye=(%.0f,%.0f,%.0f)",
		is_user_alive(id) ? 1 : 0, obsMode, inEye ? 1 : 0, inChase ? 1 : 0,
		inRoam ? 1 : 0, camEnt, cam[0], cam[1], cam[2])

	if (!bestT)
	{
		client_print(id, print_console, "[SmoothESP] no alive targets")
		return PLUGIN_HANDLED
	}

	new duck = (pev(bestT, pev_flags) & FL_DUCKING) ? 1 : 0
	new Float:tv[3], Float:tofs[3], Float:boxZ
	pev(bestT, pev_origin, tv)
	pev(bestT, pev_view_ofs, tofs)
	boxZ = duck ? WH_BOX_Z_CROUCH : WH_BOX_Z_STAND
	new Float:boxScale = duck ? WH_BOX_SCALE_CROUCH : WH_BOX_SCALE_STAND

	new Float:anchor[3]
	anchor[0] = tv[0]
	anchor[1] = tv[1]
	anchor[2] = tv[2] + boxZ
	new Float:adx = anchor[0] - cam[0]
	new Float:ady = anchor[1] - cam[1]
	new Float:adz = anchor[2] - cam[2]
	new Float:adist = floatsqroot(adx * adx + ady * ady + adz * adz)
	if (adist < 1.0)
		adist = 1.0

	new frame = chooseBorderFrame(adist)
	new markEnt = g_iEspEnt[id][bestT]
	new Float:mscale = 0.0
	new Float:mramt = 0.0
	new Float:mfx = 0.0
	new Float:mframe = 0.0
	if (markEnt && pev_valid(markEnt))
	{
		pev(markEnt, pev_scale, mscale)
		pev(markEnt, pev_renderamt, mramt)
		pev(markEnt, pev_renderfx, mfx)
		pev(markEnt, pev_frame, mframe)
	}
	client_print(id, print_console, "[SmoothESP] nearest target #%d: dist=%.0f tgt_origin=(%.0f,%.0f,%.0f) tgt_view_ofs=(%.0f,%.0f,%.0f) box_scale=%.2f box_z=%.2f box_frame=%d border=%d duck=%d marker_ent=%d shown=%d model=%d m_scale=%.3f m_ramt=%.0f m_fx=%.0f m_frame=%.0f",
		bestT, adist, tv[0], tv[1], tv[2], tofs[0], tofs[1], tofs[2],
		boxScale, boxZ, frame, frame + WH_BORDER_MIN, duck,
		markEnt, (markEnt && g_bEspShown[id][bestT]) ? 1 : 0,
		markEnt ? g_iEspModel[id][bestT] : -1,
		mscale, mramt, mfx, mframe)

	new Float:rawLead = is_user_alive(id) ? calcViewerLead(id) : 0.0
	new Float:camLead[3]
	camLead[0] = cam[0]
	camLead[1] = cam[1]
	camLead[2] = cam[2]
	new Float:vvel[3]
	new moveEnt = is_user_alive(id) ? id : camEnt
	if (moveEnt && rawLead > 0.0)
	{
		pev(moveEnt, pev_velocity, vvel)
		camLead[0] += vvel[0] * rawLead
		camLead[1] += vvel[1] * rawLead
		camLead[2] += vvel[2] * rawLead
	}
	new vping, vloss
	get_user_ping(id, vping, vloss)
	new Float:camSpeed = getCameraSpeed(id, camEnt)
	client_print(id, print_console, "[SmoothESP] camera lead: interp=%.3f (%s) ping=%dms raw_lead=%.3fs velocity=(%.0f,%.0f,%.0f) cam_eye=(%.0f,%.0f,%.0f) cam_speed=%.1f",
		getClientInterp(id), g_iInterpAnswered[id] ? "client" : "fallback", vping, rawLead,
		vvel[0], vvel[1], vvel[2], camLead[0], camLead[1], camLead[2], camSpeed)

	if (markEnt && pev_valid(markEnt))
	{
		new mrendermode = pev(markEnt, pev_rendermode)
		new meffects = pev(markEnt, pev_effects)
		new mowner = g_iEspOwner[markEnt]
		client_print(id, print_console, "[SmoothESP] marker state: ent=%d owner=%d rendermode=%d renderfx=%.0f renderamt=%.0f scale=%.4f frame=%.0f effects=%d",
			markEnt, mowner, mrendermode, mfx, mramt, mscale, mframe, meffects)
	}

	new Float:ipd, Float:ifrac = 1.0, Float:ihit = 0.0
	new Float:ipos[3]
	new bool:istart = false
	new traceIgnore = (camEnt && !is_user_alive(id)) ? camEnt : id
	if (canPark)
	{
		new Float:idist = computeParkedMarker(cam, camLead, rawLead, anchor, traceIgnore,
			ipos, ipd, ifrac, istart, ihit)
		new Float:iratio = ipd / idist
		if (iratio > 1.0)
			iratio = 1.0
		if (iratio < 0.0001)
			iratio = 0.0001
		client_print(id, print_console, "[SmoothESP] placement: anchor_dist=%.1f trace_frac=%.4f start_solid=%d hit_dist=%.1f place_dist=%.1f wall_move=%d cam_speed=%.1f ema_alpha=%.2f scale_ratio=%.4f expected_scale=%.4f",
			idist, ifrac, istart ? 1 : 0, ihit, ipd,
			g_bWallMoveHide[id][bestT] ? 1 : 0, camSpeed,
			markerEmaAlpha(ipd, idist), iratio, iratio * boxScale)
	}
	else
	{
		ipd = adist
		client_print(id, print_console, "[SmoothESP] placement: plain anchor (no parking), scale_ratio=1.0000 expected_scale=%.4f", boxScale)
	}

	return PLUGIN_HANDLED
}

public fw_CmdStart(id, uc_handle, seed)
{
	if (!(1 <= id <= MAX_PLAYERS) || !is_user_connected(id) || is_user_bot(id))
		return FMRES_IGNORED

	new buttons = get_uc(uc_handle, UC_Buttons)
	new bool:held = ((buttons & IN_RELOAD) != 0)

	if (held && !g_bReloadHeld[id])
	{
		new Float:now = get_gametime()
		if (now >= g_fNextReloadCmd[id])
		{
			g_fNextReloadCmd[id] = now + WH_RELOAD_COOLDOWN
			if (!is_user_alive(id) && g_bSpecReloadToggle)
				cycleSpecMode(id)
		}
	}
	g_bReloadHeld[id] = held

	return FMRES_IGNORED
}

stock cycleSpecMode(id)
{
	if (!(1 <= id <= MAX_PLAYERS) || !is_user_connected(id)
		|| is_user_bot(id) || is_user_alive(id))
		return

	if (!canUseWh(id, false))
		return

	if (g_iMode[id] == MODE_NONE)
	{
		if (!hasEspSlot(id, true))
			return
		g_iMode[id] = MODE_BOX
		g_bAutoOn[id] = false
		g_bAutoSpecOff[id] = false
		resetInterpState(id)
		client_print(id, print_center, "[SmoothESP] BOX ON")
		if (shouldLog(id))
			log_amx("[SmoothESP] v%s: %n (%d) BOX ON (reload, spectator)", VERSION, id, id)
	}
	else
	{
		g_iMode[id] = MODE_NONE
		g_bAutoOn[id] = false
		removeViewerEntities(id)
		g_bAutoSpecOff[id] = true
		client_print(id, print_center, "[SmoothESP] BOX OFF")
		if (shouldLog(id))
			log_amx("[SmoothESP] v%s: %n (%d) BOX OFF (reload, spectator)", VERSION, id, id)
	}
}

public fw_StartFrame()
{
	if (!g_bEnabled)
		return FMRES_IGNORED

	new Float:now = get_gametime()
	if (now < g_fNextUpdate)
		return FMRES_IGNORED
	g_fNextUpdate = now + (1.0 / g_fUpdateRate)

	new adminOnly = g_bAdminOnly ? 1 : 0
	new adminFlags = g_iAdminFlags
	new specOnly = g_bSpecOnly ? 1 : 0
	new autoSpec = g_bAutoSpec ? 1 : 0

	for (new v = 1; v <= MAX_PLAYERS; v++)
	{
		if (!is_user_connected(v) || is_user_bot(v))
			continue

		new bool:alive = (is_user_alive(v) != 0)
		new CsTeams:vTeam = cs_get_user_team(v)
		new bool:specEligible = (vTeam == CS_TEAM_T || vTeam == CS_TEAM_CT
			|| vTeam == CS_TEAM_SPECTATOR)

		// Automatic spectator ESP never survives a respawn.
		if (alive && !g_bWasAlive[v] && g_bAutoOn[v])
		{
			g_iMode[v] = MODE_NONE
			g_bAutoOn[v] = false
			removeViewerEntities(v)
			resetInterpState(v)
		}
		g_bWasAlive[v] = alive

		if (!g_iMode[v])
		{
			if (autoSpec && !g_bAutoSpecOff[v] && !alive && specEligible
				&& adminFlags && (get_user_flags(v) & adminFlags)
				&& hasEspSlot(v, false))
			{
				g_iMode[v] = MODE_BOX
				g_bAutoOn[v] = true
				resetInterpState(v)
				client_print(v, print_chat, "[SmoothESP] Auto ESP enabled in spectator mode (BOX).")
				if (shouldLog(v))
					log_amx("[SmoothESP] v%s: %n (%d) auto BOX ON (spectator)", VERSION, v, v)
			}
			else
			{
				continue
			}
		}

		if (specOnly && alive)
		{
			g_iMode[v] = MODE_NONE
			g_bAutoOn[v] = false
			removeViewerEntities(v)
			resetInterpState(v)
			client_print(v, print_chat, "[SmoothESP] Spectators only.")
			if (shouldLog(v))
				log_amx("[SmoothESP] v%s: %n (%d) mode disabled (spec_only, alive)", VERSION, v, v)
			continue
		}
		if (adminOnly && (!adminFlags || !(get_user_flags(v) & adminFlags)))
		{
			g_iMode[v] = MODE_NONE
			g_bAutoOn[v] = false
			removeViewerEntities(v)
			resetInterpState(v)
			client_print(v, print_chat, "[SmoothESP] Admins only.")
			if (shouldLog(v))
				log_amx("[SmoothESP] v%s: %n (%d) mode disabled (admin_only)", VERSION, v, v)
			continue
		}

		maybeQueryInterp(v)
		updateViewer(v)
	}

	return FMRES_IGNORED
}

stock updateViewer(v)
{
	if (!(1 <= v <= MAX_PLAYERS))
		return

	new onlyEnemies = g_bOnlyEnemies ? 1 : 0
	new onlyHidden  = g_bOnlyHidden ? 1 : 0
	new brightness  = g_iBrightness

	new CsTeams:vTeam = cs_get_user_team(v)
	new deadViewer = !is_user_alive(v)

	new Float:cam[3]
	new obsMode, camEnt
	getViewerCamera(v, cam, obsMode, camEnt)
	new Float:camSpeed = getCameraSpeed(v, camEnt)

	if (g_iLastViewMode[v] != obsMode)
	{
		resetViewerEma(v)
		g_iLastViewMode[v] = obsMode
	}

	new bool:inEye = (obsMode == OBS_IN_EYE)
	new bool:inChase = (obsMode == OBS_CHASE_LOCKED || obsMode == OBS_CHASE_FREE
		|| obsMode == OBS_MAP_CHASE)
	new bool:inRoam = (obsMode == OBS_ROAMING)
	new bool:canPark = (!deadViewer || inRoam || ((inEye || inChase) && camEnt != 0))

	new Float:camLead[3]
	camLead[0] = cam[0]
	camLead[1] = cam[1]
	camLead[2] = cam[2]
	new Float:viewerLead = 0.0
	if (!deadViewer)
	{
		viewerLead = calcViewerLead(v)
		if (viewerLead > 0.0)
		{
			new Float:vel[3]
			pev(v, pev_velocity, vel)
			camLead[0] += vel[0] * viewerLead
			camLead[1] += vel[1] * viewerLead
			camLead[2] += vel[2] * viewerLead
		}
	}

	new Float:fovDot = g_fFovDot
	new bool:useFov = (!deadViewer && fovDot >= 0.0)
	new Float:fwd[3]
	if (useFov)
	{
		new Float:vang[3]
		pev(v, pev_v_angle, vang)
		angle_vector(vang, ANGLEVECTOR_FORWARD, fwd)
	}

	for (new t = 1; t <= MAX_PLAYERS; t++)
	{
		if (t == v || (inEye && t == camEnt) || !is_user_connected(t) || !is_user_alive(t))
		{
			g_bWallMoveHide[v][t] = false
			hideTarget(v, t)
			continue
		}

		if (onlyEnemies && !deadViewer && vTeam != CS_TEAM_UNASSIGNED && vTeam != CS_TEAM_SPECTATOR)
		{
			new CsTeams:tTeam = cs_get_user_team(t)
			if (tTeam == vTeam)
			{
				g_bWallMoveHide[v][t] = false
				hideTarget(v, t)
				continue
			}
		}

		new Float:torg[3]
		pev(t, pev_origin, torg)

		if (useFov)
		{
			new Float:dxf = torg[0] - camLead[0]
			new Float:dyf = torg[1] - camLead[1]
			new Float:dzf = torg[2] - camLead[2]
			new Float:tlen = floatsqroot(dxf * dxf + dyf * dyf + dzf * dzf)
			if (tlen > 1.0)
			{
				new Float:dot = (dxf * fwd[0] + dyf * fwd[1] + dzf * fwd[2]) / tlen
				if (dot < fovDot)
				{
					g_bWallMoveHide[v][t] = false
					hideTarget(v, t)
					continue
				}
			}
		}

		if (onlyHidden && !deadViewer)
		{
			new Float:chest[3]
			chest[0] = torg[0]
			chest[1] = torg[1]
			chest[2] = torg[2] + 8.0
			if (isVisible(camLead, chest, v))
			{
				g_bWallMoveHide[v][t] = false
				hideTarget(v, t)
				continue
			}
		}

		new duck = (pev(t, pev_flags) & FL_DUCKING) ? 1 : 0
		new Float:anchor[3]
		anchor[0] = torg[0]
		anchor[1] = torg[1]
		anchor[2] = torg[2] + (duck ? WH_BOX_Z_CROUCH : WH_BOX_Z_STAND)

		new Float:col[3]
		teamColor(t, col, brightness)

		new traceIgnore = (camEnt && !is_user_alive(v)) ? camEnt : v

		if (!canPark)
		{
			g_bWallMoveHide[v][t] = false
			new Float:dx = anchor[0] - camLead[0]
			new Float:dy = anchor[1] - camLead[1]
			new Float:dz = anchor[2] - camLead[2]
			new Float:dist = floatsqroot(dx * dx + dy * dy + dz * dz)
			if (dist < 1.0)
				dist = 1.0
			applyMarker(v, t, anchor, dist, 1.0, duck, col)
			continue
		}

		new Float:pos[3]
		new Float:placeDist, Float:frac, Float:hitDist
		new bool:startSolid
		new Float:dist = computeParkedMarker(cam, camLead, viewerLead, anchor,
			traceIgnore, pos, placeDist, frac, startSolid, hitDist)

		new bool:wallHit = (!startSolid && frac < 1.0)
		new bool:wallMove = false
		if (wallHit)
		{
			if (g_bWallMoveHide[v][t])
				wallMove = (hitDist < WH_WALL_MOVE_SHOW_DIST && camSpeed > WH_WALL_MOVE_SPEED)
			else
				wallMove = (hitDist < WH_WALL_MOVE_HIDE_DIST && camSpeed > WH_WALL_MOVE_SPEED)
		}
		g_bWallMoveHide[v][t] = wallMove
		if (wallMove)
		{
			hideTarget(v, t)
			continue
		}

		new Float:emaAlpha = markerEmaAlpha(placeDist, dist)
		new Float:filtered[3]
		filterMarkerPos(v, t, pos, emaAlpha, filtered)

		new Float:rawRatio = placeDist / dist
		if (rawRatio > 1.0)
			rawRatio = 1.0
		if (rawRatio < 0.0001)
			rawRatio = 0.0001
		new bool:nearHit = (wallHit && hitDist < 65.0)
		new Float:scaleRatio
		filterMarkerScale(v, t, rawRatio, emaAlpha, nearHit, scaleRatio)

		applyMarker(v, t, filtered, dist, scaleRatio, duck, col)
	}
}

stock Float:calcPlaceDist(const Float:eye[3], const Float:anchor[3], const Float:dist, ignoreEnt, &Float:fracOut, &bool:startSolidOut, &Float:hitDistOut)
{
	new tr, Float:f
	engfunc(EngFunc_TraceLine, eye, anchor, 0, ignoreEnt, tr)
	get_tr2(tr, TR_flFraction, f)
	startSolidOut = bool:get_tr2(tr, TR_StartSolid)
	fracOut = f

	if (startSolidOut)
	{
		hitDistOut = dist
		return dist
	}
	if (f >= 1.0)
	{
		hitDistOut = dist
		return dist
	}

	new Float:hitDist = f * dist
	hitDistOut = hitDist

	new Float:pd = hitDist - g_fWallMargin
	new Float:minPd = dist * WH_MIN_PLACE_RATIO
	new Float:nearFloor = WH_NEAR_CLIP + 0.6
	if (pd < nearFloor)
		pd = nearFloor
	if (pd < minPd)
		pd = minPd

	new Float:maxBehind = hitDist + WH_BEHIND_HIT
	if (maxBehind > dist)
		maxBehind = dist
	if (pd > maxBehind)
		pd = maxBehind

	return pd
}

stock Float:calcPlacement(const Float:eye[3], const Float:anchor[3], ignoreEnt, Float:pos[3], &Float:placeDistOut, &Float:fracOut, &bool:startSolidOut, &Float:hitDistOut)
{
	new Float:dx = anchor[0] - eye[0]
	new Float:dy = anchor[1] - eye[1]
	new Float:dz = anchor[2] - eye[2]
	new Float:dist = floatsqroot(dx * dx + dy * dy + dz * dz)
	if (dist < 1.0)
		dist = 1.0

	placeDistOut = calcPlaceDist(eye, anchor, dist, ignoreEnt, fracOut, startSolidOut, hitDistOut)

	new Float:k = placeDistOut / dist
	if (k > 1.0)
		k = 1.0
	if (k < 0.0001)
		k = 0.0001
	if (k >= 0.9999)
	{
		placeDistOut = dist
		pos[0] = anchor[0]
		pos[1] = anchor[1]
		pos[2] = anchor[2]
	}
	else
	{
		pos[0] = eye[0] + dx * k
		pos[1] = eye[1] + dy * k
		pos[2] = eye[2] + dz * k
	}
	return dist
}

stock Float:computeParkedMarker(const Float:cam[3], const Float:camLead[3], Float:lead, const Float:anchor[3], ignoreEnt, Float:pos[3], &Float:placeDistOut, &Float:fracOut, &bool:startSolidOut, &Float:hitDistOut)
{
	if (lead > 0.0)
	{
		return calcPlacement(camLead, anchor, ignoreEnt, pos,
			placeDistOut, fracOut, startSolidOut, hitDistOut)
	}
	return calcPlacement(cam, anchor, ignoreEnt, pos,
		placeDistOut, fracOut, startSolidOut, hitDistOut)
}

stock Float:markerEmaAlpha(Float:placeDist, Float:dist)
{
	if (placeDist >= WH_EMA_FULL_DIST)
		return 1.0
	if (placeDist >= dist - 0.0001)
		return 1.0
	if (placeDist <= WH_EMA_MIN_DIST)
		return 1.0
	new Float:baseAlpha = WH_EMA_MIN_ALPHA + (placeDist - WH_EMA_MIN_DIST)
		* (1.0 - WH_EMA_MIN_ALPHA) / (WH_EMA_FULL_DIST - WH_EMA_MIN_DIST)
	return emaAlphaForRate(baseAlpha)
}

// Convert the base EMA alpha (tuned at 100 Hz) to an equivalent per-update
// alpha for the current update rate so smoothing stays time-consistent.
stock Float:emaAlphaForRate(Float:baseAlpha)
{
	if (baseAlpha >= 0.9999)
		return 1.0
	if (baseAlpha <= 0.0001)
		return baseAlpha
	if (floatabs(g_fUpdateRate - WH_EMA_REF_RATE) < 0.001)
		return baseAlpha

	new Float:k = WH_EMA_REF_RATE / g_fUpdateRate
	new Float:a = 1.0 - floatpower(1.0 - baseAlpha, k)
	if (a > 1.0)
		a = 1.0
	if (a < 0.0001)
		a = 0.0001
	return a
}

stock filterMarkerPos(v, t, const Float:raw[3], Float:alpha, Float:out[3])
{
	if (!g_bEmaInit[v][t])
	{
		g_fEmaPos[v][t][0] = raw[0]
		g_fEmaPos[v][t][1] = raw[1]
		g_fEmaPos[v][t][2] = raw[2]
		g_bEmaInit[v][t] = true
		out[0] = raw[0]
		out[1] = raw[1]
		out[2] = raw[2]
		return
	}

	new Float:dx = raw[0] - g_fEmaPos[v][t][0]
	new Float:dy = raw[1] - g_fEmaPos[v][t][1]
	new Float:dz = raw[2] - g_fEmaPos[v][t][2]
	new Float:jump = floatsqroot(dx * dx + dy * dy + dz * dz)

	if (alpha >= 0.9999 || jump > WH_EMA_RESET_JUMP)
	{
		g_fEmaPos[v][t][0] = raw[0]
		g_fEmaPos[v][t][1] = raw[1]
		g_fEmaPos[v][t][2] = raw[2]
		out[0] = raw[0]
		out[1] = raw[1]
		out[2] = raw[2]
		return
	}

	g_fEmaPos[v][t][0] += dx * alpha
	g_fEmaPos[v][t][1] += dy * alpha
	g_fEmaPos[v][t][2] += dz * alpha
	out[0] = g_fEmaPos[v][t][0]
	out[1] = g_fEmaPos[v][t][1]
	out[2] = g_fEmaPos[v][t][2]
}

stock filterMarkerScale(v, t, Float:rawRatio, Float:alpha, bool:nearHit, &Float:ratioOut)
{
	if (!nearHit)
	{
		g_bEmaRatioInit[v][t] = false
		ratioOut = rawRatio
		return
	}
	if (!g_bEmaRatioInit[v][t] || alpha >= 0.9999)
	{
		g_fEmaRatio[v][t] = rawRatio
		g_bEmaRatioInit[v][t] = true
		ratioOut = rawRatio
		return
	}
	g_fEmaRatio[v][t] += (rawRatio - g_fEmaRatio[v][t]) * alpha
	ratioOut = g_fEmaRatio[v][t]
}

stock applyMarker(v, t, const Float:pos[3], Float:dist, Float:scaleRatio, duck, const Float:col[3])
{
	new ent = g_iEspEnt[v][t]
	new wantModel = duck ? MODEL_CROUCH : MODEL_STAND

	if (ent)
	{
		if (!pev_valid(ent) || pev(ent, pev_iuser4) != WH_ENTITY_MAGIC)
		{
			removeTargetEntity(v, t)
			ent = 0
		}
	}

	if (!ent)
	{
		ent = createMarkerEntity(v)
		if (!ent)
			return
		g_iEspEnt[v][t] = ent
		g_bEspShown[v][t] = false
		g_iEspModel[v][t] = MODEL_STAND
		g_iEspFrame[v][t] = -1
	}
	else if (g_iEspModel[v][t] != wantModel)
	{
		g_iEspFrame[v][t] = -1
	}

	if (g_iEspModel[v][t] != wantModel)
	{
		g_iEspModel[v][t] = wantModel
		engfunc(EngFunc_SetModel, ent, (wantModel == MODEL_CROUCH) ? SPR_CROUCH : SPR_STAND)
	}

	engfunc(EngFunc_SetOrigin, ent, pos)
	set_pev(ent, pev_animtime, get_gametime())

	new Float:ratio = scaleRatio
	if (!(ratio > 0.0001))
		ratio = 0.0001
	if (ratio > 1.0)
		ratio = 1.0

	new Float:modelScale = (wantModel == MODEL_CROUCH) ? WH_BOX_SCALE_CROUCH : WH_BOX_SCALE_STAND
	set_pev(ent, pev_scale, ratio * modelScale)

	new frame = chooseBorderFrame(dist)
	if (g_iEspFrame[v][t] != frame)
	{
		g_iEspFrame[v][t] = frame
		set_pev(ent, pev_frame, float(frame))
	}

	set_pev(ent, pev_rendercolor, col)
	set_pev(ent, pev_renderamt, 255.0)
	set_pev(ent, pev_renderfx, WH_RENDERFX)

	if (!g_bEspShown[v][t])
	{
		g_bEspShown[v][t] = true
		set_pev(ent, pev_effects, WH_EF_FORCEVIS)
		set_pev(ent, pev_renderamt, 255.0)
	}
}

stock chooseBorderFrame(const Float:dist)
{
	new maxb = g_iMaxBorder
	new Float:thick = g_fThickness

	new Float:want = dist * thick / 1000.0
	new border = floatround(want)
	if (border < WH_BORDER_MIN)
		border = WH_BORDER_MIN
	if (border > maxb)
		border = maxb

	return border - WH_BORDER_MIN
}

stock createMarkerEntity(v)
{
	if (g_iEspMarkers >= ESP_MAX_MARKERS)
		return 0

	new ent = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "info_null"))
	if (ent <= 0)
		return 0
	if (ent >= ESP_MAX_ENT)
	{
		engfunc(EngFunc_RemoveEntity, ent)
		return 0
	}

	engfunc(EngFunc_SetModel, ent, SPR_STAND)
	set_pev(ent, pev_solid, SOLID_NOT)
	set_pev(ent, pev_movetype, MOVETYPE_NOCLIP)
	set_pev(ent, pev_velocity, Float:{0.0, 0.0, 0.001})
	set_pev(ent, pev_avelocity, Float:{0.0, 0.0, 0.0})
	set_pev(ent, pev_angles, Float:{0.0, 0.0, 0.0})
	set_pev(ent, pev_starttime, 0.0)
	set_pev(ent, pev_impacttime, 0.0)
	set_pev(ent, pev_animtime, get_gametime())
	set_pev(ent, pev_rendermode, WH_RENDERMODE)
	set_pev(ent, pev_renderfx, WH_RENDERFX)
	set_pev(ent, pev_rendercolor, Float:{255.0, 255.0, 255.0})
	set_pev(ent, pev_renderamt, 255.0)
	set_pev(ent, pev_frame, 0.0)
	set_pev(ent, pev_framerate, 0.0)
	set_pev(ent, pev_scale, 0.0)
	set_pev(ent, pev_effects, EF_NODRAW)
	set_pev(ent, pev_iuser4, WH_ENTITY_MAGIC)

	g_iEspOwner[ent] = v
	g_iEspMarkers++
	return ent
}

stock hideTarget(v, t)
{
	if (!(1 <= v <= MAX_PLAYERS) || !(1 <= t <= MAX_PLAYERS))
		return

	g_bEmaInit[v][t] = false
	g_bEmaRatioInit[v][t] = false
	if (!g_bEspShown[v][t])
		return

	new ent = g_iEspEnt[v][t]
	g_bEspShown[v][t] = false
	if (ent && pev_valid(ent) && pev(ent, pev_iuser4) == WH_ENTITY_MAGIC)
		set_pev(ent, pev_effects, EF_NODRAW)
}

stock removeTargetEntity(v, t)
{
	if (!(1 <= v <= MAX_PLAYERS) || !(1 <= t <= MAX_PLAYERS))
		return

	g_bEmaInit[v][t] = false
	g_bEmaRatioInit[v][t] = false
	g_bWallMoveHide[v][t] = false
	new ent = g_iEspEnt[v][t]
	if (!ent)
		return

	if (ent > 0 && ent < ESP_MAX_ENT)
	{
		if (g_iEspOwner[ent] == v)
		{
			g_iEspOwner[ent] = 0
			if (pev_valid(ent) && pev(ent, pev_iuser4) == WH_ENTITY_MAGIC)
				engfunc(EngFunc_RemoveEntity, ent)
		}
		else if (!g_iEspOwner[ent] && pev_valid(ent) && pev(ent, pev_iuser4) == WH_ENTITY_MAGIC)
		{
			engfunc(EngFunc_RemoveEntity, ent)
		}
	}

	g_iEspEnt[v][t] = 0
	g_iEspModel[v][t] = 0
	g_iEspFrame[v][t] = 0
	g_bEspShown[v][t] = false
	if (g_iEspMarkers > 0)
		g_iEspMarkers--
}

stock removeViewerEntities(v)
{
	if (!(1 <= v <= MAX_PLAYERS))
		return
	for (new t = 1; t <= MAX_PLAYERS; t++)
		removeTargetEntity(v, t)
}

stock teamColor(t, Float:col[3], brightness)
{
	new CsTeams:team = cs_get_user_team(t)
	if (team == CS_TEAM_T)
	{
		col[0] = 255.0
		col[1] = 24.0
		col[2] = 24.0
	}
	else if (team == CS_TEAM_CT)
	{
		col[0] = 24.0
		col[1] = 120.0
		col[2] = 255.0
	}
	else
	{
		col[0] = 255.0
		col[1] = 220.0
		col[2] = 24.0
	}

	if (brightness < 255)
	{
		new Float:k = float(brightness) / 255.0
		col[0] *= k
		col[1] *= k
		col[2] *= k
	}
}

stock bool:isVisible(const Float:start[3], const Float:end[3], ignoreEnt)
{
	new tr, Float:fraction
	engfunc(EngFunc_TraceLine, start, end, IGNORE_MONSTERS, ignoreEnt, tr)
	get_tr2(tr, TR_flFraction, fraction)
	return (fraction >= 1.0)
}

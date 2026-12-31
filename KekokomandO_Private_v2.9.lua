-- Coded by KekokomandO | Kill Lightning | Aimware CS2 V6
-- Local cosmetic overlay + user-operated native yaw hotkeys.
-- Manual AA changes only the verified Aimware yaw-offset GUI variable. No external downloads.
-- FFI is used only for local Windows waveform audio playback.
-- Uses the documented FireGameEvent / Draw APIs and the user's verified
-- C_CSPlayerPawn + GetHitboxPosition V6 access.
-- v2.9: Front AA indicator settings; independent active/idle colors and geometry.
-- Settings follow the main menu and persist in a separate local text file.
-- CS2 event controllers and recent player_hurt coordinates are resolved
-- to victim pawns, without native memory access.

local TAG = "[KekokomandO | Private] "
local CFG = {enabled=true, r=164,g=108,b=255,a=255, duration=650, intensity=3, local_uid=-1, sound=true, volume=55, sound_style=5, theme_mode=4, ind_enabled=true, ind_md=true, ind_hc=true, ind_arrows=true, ind_dist=25, ind_size=6, ind_font=8, ind_offset=18, ind_spacing=11, md_r=255,md_g=255,md_b=255,md_a=255, hc_r=255,hc_g=255,hc_b=255,hc_a=255, arrow_on_r=255,arrow_on_g=255,arrow_on_b=255,arrow_on_a=255, arrow_off_r=85,arrow_off_g=85,arrow_off_b=85,arrow_off_a=180, trail_enabled=true, trail_r=164,trail_g=108,trail_b=255,trail_a=230,trail_time=4,trail_width=3,trail_fade=true,trail_glow=true, hat_enabled=true,hat_radius=19,hat_height=12,hat_offset=7,hat_fill=true,hat_wire=true,hat_glow=true,hat_rim_r=255,hat_rim_g=139,hat_rim_b=219,hat_rim_a=240,hat_fill_r=222,hat_fill_g=67,hat_fill_b=186,hat_fill_a=70,menu_accent_custom=false,menu_accent_r=218,menu_accent_g=27,menu_accent_b=36,menu_accent_a=255,menu_opacity=100,menu_scale=100,heart_enabled=true,heart_r=255,heart_g=75,heart_b=155,heart_a=240,heart_duration=1200,heart_size=13,heart_count=5,aa_enabled=false,aa_toggle=true,aa_left=81,aa_right=69,aa_reset=88,aa_front=70,ind_front=true,ind_front_idle=true,ind_front_dist=25,ind_front_size=6,front_on_r=255,front_on_g=255,front_on_b=255,front_on_a=255,front_off_r=85,front_off_g=85,front_off_b=85,front_off_a=180}
local UI = {}
local UI_LAST = {}
local STOPPED=false
local FX, HEADS, NAMES, CONTROLLERS, HURT = {}, {}, {}, {}, {}
local HEART_FX={}
local LOCAL_CONTROLLER=nil
local identity_logged=nil
local last_ignored=-1000
local last_cache, last_time = -1, 0
local serial = 0
local MAX_EFFECTS, CACHE_INTERVAL, CACHE_TTL = 6, 0.045, 1.8
local LAST_KILL, LAST_SOUND = {}, {}

local function log(x) print(TAG..tostring(x)) end
local function read(obj,key)
    if obj==nil then return nil end
    local ok,v=pcall(function() return obj[key] end)
    if ok then return v end
end
local function fn(obj,key)
    local f=read(obj,key)
    if type(f)=="function" then return f end
end
local function call(f,...)
    if type(f)~="function" then return nil end
    local ok,a,b,c,d=pcall(f,...)
    if ok then return a,b,c,d end
end
local function method(obj,key,...)
    return call(fn(obj,key),obj,...)
end
-- A config reload can briefly return numbers and booleans as strings.
local function bool_value(v)
    if v==true or v==1 then return true end
    if v==false or v==0 then return false end
    if type(v)=="string" then
        v=v:lower():gsub("^%s+",""):gsub("%s+$","")
        if v=="true" or v=="1" or v=="on" then return true end
        if v=="false" or v=="0" or v=="off" then return false end
    end
end
local function numeric_value(v)
    if type(v)=="string" then return tonumber(v) end
    return v
end
local function finite(v)
    return type(v)=="number" and v==v and v>-math.huge and v<math.huge
end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
local function channel(v) return math.floor(clamp(v,0,255)+0.5) end
local function clock()
    local t=call(fn(globals,"RealTime"))
    if not finite(t) and os then t=call(os.clock) end
    if not finite(t) then t=last_time end
    return t
end
local function xyz(v)
    local x,y,z=read(v,"x"),read(v,"y"),read(v,"z")
    if finite(x) and finite(y) and finite(z) then return x,y,z end
end
local function point(v,b,c)
    local x,y,z=xyz(v)
    if x then return {x=x,y=y,z=z} end
    if finite(v) and finite(b) and finite(c) then return {x=v,y=b,z=c} end
end
local function head(ent)
    if not ent then return nil end
    local a,b,c=method(ent,"GetHitboxPosition",0)
    local p=point(a,b,c)
    if p and (p.x~=0 or p.y~=0 or p.z~=0) then return p end
end
local function index(ent)
    local i=method(ent,"GetIndex")
    if finite(i) and i>0 then return i end
end
local function usable_name(n)
    if type(n)~="string" or #n==0 or #n>128 then return nil end
    if n=="nil" or n=="unknown" or n=="unconnected" or n=="C_CSPlayerPawn"
        or n=="CCSPlayerPawn" or n=="CCSPlayerController" or n=="CCSPlayer" then return nil end
    return n
end
local function entity_name(ent)
    local i=index(ent)
    local n=i and usable_name(call(fn(client,"GetPlayerNameByIndex"),i))
    if n then return n end
    for _,g in ipairs({"GetFieldString","GetPropString","GetField"}) do
        for _,field in ipairs({"m_iszPlayerName","m_sSanitizedPlayerName"}) do
            n=usable_name(method(ent,g,field))
            if n then return n end
        end
    end
    return usable_name(method(ent,"GetName"))
end
local function player_index(userid)
    local i=call(fn(client,"GetPlayerIndexByUserID"),userid)
    if finite(i) and i>0 then return i end
end
local function local_player()
    return call(fn(entities,"GetLocalPlayer"))
end
local function same_entity(a,b)
    if not a or not b then return false end
    local ok,equal=pcall(function() return a==b end)
    if ok and equal then return true end
    local ai,bi=index(a),index(b)
    return ai~=nil and bi~=nil and ai==bi
end
local function by_userid(userid)
    return call(fn(entities,"GetByUserID"),userid)
end
local function entity_class(ent)
    local c=method(ent,"GetClass")
    if type(c)~="string" then c=method(ent,"GetClassName") end
    if type(c)=="string" then return c end
end

-- CS2 event player ids can be zero-based controller slots. An entity's
-- pawn index need not equal that slot. Validate controller before using it.
local function event_controller(userid)
    if not finite(userid) or userid<0 or userid%1~=0 then return nil end
    local c=call(fn(entities,"GetByIndex"),userid+1)
    local name=entity_class(c)
    if c and name=="CCSPlayerController" then return c end
    c=by_userid(userid)
    if entity_class(c)=="CCSPlayerController" then return c end
    local ci=player_index(userid)
    c=ci and call(fn(entities,"GetByIndex"),ci)
    if entity_class(c)=="CCSPlayerController" then return c end
end

-- V6 builds may expose schema-backed GetField* instead of legacy
-- GetProp*. Resolve only read-only, available accessors and typed entities.
local function related(ent,fields,want_controller)
    if not ent then return nil end
    local function accept(v)
        if finite(v) and v>0 and v~=4294967295 then
            local i=v%32768
            if i<=0 then return nil end
            v=call(fn(entities,"GetByIndex"),i)
        end
        if not v or not index(v) then return nil end
        local class=entity_class(v)
        if want_controller then
            if class=="CCSPlayerController" then return v end
            -- No guessing from an unidentified entity class.
            return nil
        end
        if class~="CCSPlayerController" and fn(v,"GetHitboxPosition") then return v end
    end
    for _,field in ipairs(fields) do
        for _,g in ipairs({"GetFieldEntity","GetPropEntity","GetFieldInt","GetPropInt","GetField","GetProp"}) do
            if fn(ent,g) then
                local v=accept(method(ent,g,field))
                if v then return v end
            end
        end
    end
end
local function controller_pawn(c)
    return related(c,{"m_hPawn","m_hPlayerPawn"},false)
end
local function pawn_controller(p)
    return related(p,{"m_hController","m_hOriginalController"},true)
end
local function event_pawn(userid)
    local c=event_controller(userid)
    local p=controller_pawn(c)
    if p then return p,index(c) end
    local e=by_userid(userid)
    if e and entity_class(e)~="CCSPlayerController" and fn(e,"GetHitboxPosition") then return e end
    local i=player_index(userid)
    e=i and call(fn(entities,"GetByIndex"),i)
    if e and entity_class(e)~="CCSPlayerController" and fn(e,"GetHitboxPosition") then return e end
    return nil,index(c)
end

local function manual_uid()
    local n=numeric_value(method(UI.local_uid,"GetValue"))
    if not finite(n) then n=CFG.local_uid end
    if finite(n) and n>=0 and n<=127 then return math.floor(n) end
    return nil
end

local function identify_local(lp,t)
    local pi=index(lp)
    local me=call(fn(client,"GetLocalPlayerIndex"))
    local controller=pawn_controller(lp)
    local ci=index(controller)
    if ci then
        LOCAL_CONTROLLER={id=ci,t=t}
        return ci-1,"pawn controller field",pi,me,ci
    end
    if LOCAL_CONTROLLER and t>=LOCAL_CONTROLLER.t and t-LOCAL_CONTROLLER.t<=CACHE_TTL then
        ci=LOCAL_CONTROLLER.id
        return ci-1,"controller cache",pi,me,ci
    end
    if finite(me) and me>0 then
        local c=call(fn(entities,"GetByIndex"),me)
        if entity_class(c)=="CCSPlayerController" then
            return me-1,"client controller index",pi,me,me
        end
        -- A low controller index reported alongside a distinct high pawn
        -- index is compatible with CS2's zero-based event slot.
        if pi and pi>64 and me<=64 and me~=pi then
            return me-1,"client slot index",pi,me,me
        end
    elseif me==0 and pi and pi>0 then
        -- A zero-based local slot is a valid CS2 player id.
        -- Never assume slot 0 when the API returned nil.
        return 0,"client local slot 0",pi,me,1
    end
    return nil,"unresolved",pi,me,ci
end

local function log_identity(t)
    local lp=local_player()
    if not lp then return end
    local uid,source,pi,me,ci=identify_local(lp,t)
    local forced=manual_uid()
    if forced~=nil then uid,source=forced,"manual override" end
    local message="Local identity | uid="..tostring(uid).." | "..source..
        " | pawn="..tostring(pi).." | client="..tostring(me).." | controller="..tostring(ci)
    if identity_logged~=message then identity_logged=message;log(message) end
end

local function is_local_kill(attacker,victim,t)
    if not finite(attacker) or attacker<0 or not finite(victim) or victim<0
        or attacker==victim then return false end
    local forced=manual_uid()
    if forced~=nil then return attacker==forced end
    local lp=local_player()
    local ap=event_pawn(attacker)
    if same_entity(lp,ap) then return true end
    local uid,_,pi,me=identify_local(lp,t)
    if uid~=nil then return attacker==uid end
    local ai=player_index(attacker)
    if finite(me) and me>0 and ai==me then return true end
    if pi and ai==pi then return true end
    -- Use an unambiguous own player name only when a controller/slot
    -- could not be resolved. Do not match class names or duplicate names.
    local own=entity_name(lp)
    local other=usable_name(call(fn(client,"GetPlayerNameByUserID"),attacker))
        or usable_name(call(fn(client,"GetPlayerNameByIndex"),attacker+1))
    if own and other==own and NAMES[own] and not NAMES[own].ambiguous then return true end
    return false
end

-- Cache live coordinates, not entity handles, so the point survives death.
local function fresh(entry,t)
    return entry and t>=entry.t and t-entry.t<=CACHE_TTL
end
local function cache_heads(t)
    if t-last_cache<CACHE_INTERVAL and t>=last_cache then return end
    last_cache=t
    local lp=local_player()
    local list=call(fn(entities,"FindByClass"),"C_CSPlayerPawn")
    if type(list)=="table" then
        local names_this_frame={}
        for _,ent in pairs(list) do
            local alive=method(ent,"IsAlive")
            if alive==true or alive==1 then
                local p=head(ent)
                local i=index(ent)
                if p and i then
                    HEADS[i]={p=p,t=t}
                    -- Map pawn -> controller even if the controller's
                    -- inverse pawn accessor is unavailable on this build.
                    local ci=index(pawn_controller(ent))
                    if ci then
                        CONTROLLERS[ci]={p=p,t=t}
                        if same_entity(lp,ent) then LOCAL_CONTROLLER={id=ci,t=t} end
                    end
                    local name=entity_name(ent)
                    if name then
                        local old=names_this_frame[name]
                        if old and old~=i then names_this_frame[name]=false
                        elseif old~=false then names_this_frame[name]=i end
                    end
                end
            end
        end
        for n,i in pairs(names_this_frame) do
            if i and HEADS[i] then NAMES[n]={p=HEADS[i].p,t=t}
            else NAMES[n]={ambiguous=true,t=t} end
        end
    end
    -- Cache by the player-controller index as well as by the pawn index.
    -- The controller usually survives the pawn's death/removal.
    local controllers=call(fn(entities,"FindByClass"),"CCSPlayerController")
    if type(controllers)=="table" then
        for _,c in pairs(controllers) do
            local ci=index(c)
            local pawn=controller_pawn(c)
            if ci and pawn then
                if same_entity(lp,pawn) then LOCAL_CONTROLLER={id=ci,t=t} end
                local pi=index(pawn)
                local p=pi and fresh(HEADS[pi],t) and HEADS[pi].p or nil
                if not p and (method(pawn,"IsAlive")==true or method(pawn,"IsAlive")==1) then
                    p=head(pawn)
                end
                if p then CONTROLLERS[ci]={p=p,t=t} end
            end
        end
    end
    for i,v in pairs(CONTROLLERS) do if not fresh(v,t) then CONTROLLERS[i]=nil end end
    for i,v in pairs(HURT) do if not fresh(v,t) then HURT[i]=nil end end
    for i,v in pairs(LAST_KILL) do if t<v or t-v>2 then LAST_KILL[i]=nil end end
    for i,v in pairs(LAST_SOUND) do if t<v or t-v>2 then LAST_SOUND[i]=nil end end
    for i,v in pairs(HEADS) do if not fresh(v,t) then HEADS[i]=nil end end
    for n,v in pairs(NAMES) do if not fresh(v,t) then NAMES[n]=nil end end
    log_identity(t)
end

local function victim_head(userid,t)
    if not finite(userid) or userid<0 then return nil end
    local ent,ci=event_pawn(userid)
    local ei=index(ent)
    local vi=player_index(userid)

    -- Most recent pre-death damage position from the same victim event id.
    if fresh(HURT[userid],t) then return HURT[userid].p,"hurt cache" end
    -- Prefer a mapped controller or a verified pawn identity.
    if ci and fresh(CONTROLLERS[ci],t) then return CONTROLLERS[ci].p,"controller cache" end
    if fresh(CONTROLLERS[userid+1],t) then return CONTROLLERS[userid+1].p,"controller slot cache" end
    if ei and fresh(HEADS[ei],t) then return HEADS[ei].p,"pawn cache" end
    local p=head(ent)
    if p then return p,"event pawn" end
    if vi and fresh(HEADS[vi],t) then return HEADS[vi].p,"player index cache" end
    -- Last resort: a recent, unambiguous name, never a random player.
    local n=usable_name(call(fn(client,"GetPlayerNameByUserID"),userid))
        or usable_name(call(fn(client,"GetPlayerNameByIndex"),userid+1))
    if type(n)=="string" and fresh(NAMES[n],t) and not NAMES[n].ambiguous then
        return NAMES[n].p,"name cache"
    end
end

local function number_setting(obj,default,min,max)
    local n=numeric_value(method(obj,"GetValue"))
    if finite(n) then
        n=clamp(n,min,max)
        if obj then UI_LAST[obj]=n end
        return n
    end
    local last=obj and UI_LAST[obj]
    if finite(last) then return clamp(last,min,max) end
    return default
end
local function bool_setting(obj,default)
    local v=bool_value(method(obj,"GetValue"))
    if v~=nil then
        if obj then UI_LAST[obj]=v end
        return v
    end
    if obj and type(UI_LAST[obj])=="boolean" then return UI_LAST[obj] end
    return default
end
local function enabled()
    return bool_setting(UI.enable,CFG.enabled)
end
local function sound_enabled()
    return bool_setting(UI.sound,CFG.sound)
end

-- Local embedded memory WAV playback; no sound paths or network access.
local AUDIO={initialized=false, buffer=nil, key=nil, last_error=nil, error=nil, active=false}
local function audio_warning(message,force)
    if force or AUDIO.last_error~=message then log("Sound: "..message) end
    AUDIO.last_error=message
    return false
end
local function init_audio(force)
    if AUDIO.play then return true end
    if AUDIO.initialized and not force then
        return audio_warning(AUDIO.error or "Windows audio unavailable",false)
    end
    AUDIO.initialized=true
    local ok,why=pcall(function()
        -- Some user libraries replace require(); reuse an already loaded FFI.
        local f=rawget(_G,"ffi")
        if not f and package and package.loaded then f=package.loaded.ffi end
        if not f then f=require("ffi") end
        assert(f and f.load and f.cdef and f.new,"LuaJIT FFI unavailable")
        pcall(f.cdef, "int __stdcall PlaySoundA(const char* pszSound, void* hmod, unsigned long fdwSound);")
        local lib=f.load("winmm.dll")
        AUDIO.ffi,AUDIO.lib,AUDIO.play=f,lib,lib.PlaySoundA
    end)
    if not ok then
        AUDIO.error="Windows audio unavailable: "..tostring(why)
        return audio_warning(AUDIO.error,force)
    end
    log("Sound backend ready: Windows WinMM")
    return true
end
local function stop_audio()
    if not AUDIO.active then return true end
    if not AUDIO.play then return false end
    local ok,result=pcall(AUDIO.play,nil,nil,0)
    if ok and tonumber(result) and tonumber(result)~=0 then
        AUDIO.active=false
        return true
    end
    return false
end
local function le16(v)
    v=math.floor(v)%65536
    return string.char(v%256,math.floor(v/256))
end
local function le32(v)
    return le16(v%65536)..le16(math.floor(v/65536))
end
local function u16(s,i)
    local a,b=s:byte(i,i+1)
    if b then return a+b*256 end
end
local function u32(s,i)
    local a,b,c,d=s:byte(i,i+3)
    if d then return a+b*256+c*65536+d*16777216 end
end
local function convert_wav(raw,volume)
    if #raw<44 or raw:sub(1,4)~="RIFF" or raw:sub(9,12)~="WAVE" then
        return nil,"Not a RIFF/WAVE file. Convert MP3 to PCM WAV instead of renaming it."
    end
    local limit=u32(raw,5)+8
    if limit>#raw then return nil,"Truncated RIFF file" end
    local fmt,pcm
    local pos=13
    while pos+7<=limit do
        local kind=raw:sub(pos,pos+3)
        local size=u32(raw,pos+4)
        local first=pos+8
        local last=first+size-1
        if last>limit then return nil,"Truncated WAV chunk" end
        if kind=="fmt " and not fmt then
            if size<16 then return nil,"Invalid WAV format chunk" end
            fmt={encoding=u16(raw,first),channels=u16(raw,first+2),rate=u32(raw,first+4),
                 align=u16(raw,first+12),bits=u16(raw,first+14)}
        elseif kind=="data" and not pcm then
            pcm=raw:sub(first,last)
        end
        pos=last+1+size%2
        if fmt and pcm then break end
    end
    if not fmt or not pcm then return nil,"Missing format or audio data chunk" end
    local bits,channels,rate=fmt.bits,fmt.channels,fmt.rate
    if fmt.encoding~=1 or (bits~=8 and bits~=16 and bits~=24 and bits~=32)
        or (channels~=1 and channels~=2) or rate<8000 or rate>96000 then
        return nil,"Use integer PCM WAV, 8/16/24/32-bit, mono/stereo, 8-96 kHz"
    end
    local bps=bits/8
    local framebytes=channels*bps
    if fmt.align~=framebytes or #pcm<framebytes then return nil,"Invalid PCM frame alignment" end
    local frames=math.floor(#pcm/framebytes)
    local seconds=math.min(frames/rate,8)
    local sr=22050
    local n=math.max(1,math.floor(seconds*sr))
    local full=2^(bits-1)
    local function sample(frame,channel)
        local j=math.min(frame,frames-1)*framebytes+(channel-1)*bps+1
        if bits==8 then return (pcm:byte(j)-128)/128 end
        local value=0
        local mul=1
        for k=0,bps-1 do value=value+pcm:byte(j+k)*mul;mul=mul*256 end
        if value>=full then value=value-2*full end
        return value/full
    end
    local function mono(frame)
        local a=sample(frame,1)
        if channels==1 then return a end
        return (a+sample(frame,2))*.5
    end
    local samples={}
    local peak=0
    for i=0,n-1 do
        local source=i*rate/sr
        local l=math.floor(source)
        local k=source-l
        local a,b=mono(l),mono(l+1)
        local v=a+(b-a)*k
        peak=math.max(peak,math.abs(v))
        samples[i+1]=v
    end
    -- If stereo channels cancel almost completely, retain the left channel.
    if peak<.0001 and channels==2 then
        for i=0,n-1 do
            local source=i*rate/sr
            local l=math.floor(source)
            local k=source-l
            local a,b=sample(l,1),sample(l+1,1)
            local v=a+(b-a)*k
            peak=math.max(peak,math.abs(v));samples[i+1]=v
        end
    end
    if peak<.0001 then return nil,"WAV contains silence (or an extremely quiet signal)" end
    -- Moderate automatic gain for quiet cues (max 4x); never exceed output
    -- peak .85 at 100% volume. Preserve the envelope, with a brief end fade.
    local gain=math.min(4,.85/peak)*volume/100
    local out={}
    local fade=math.max(1,math.floor(sr*.008))
    for i=1,n do
        local v=samples[i]*gain*math.min(1,(n-i)/fade)
        out[i]=le16(math.floor(clamp(v,-1,1)*32767))
    end
    local data=table.concat(out)
    local wave="RIFF"..le32(36+#data).."WAVEfmt "..le32(16)..le16(1)..le16(1)
        ..le32(sr)..le32(sr*2)..le16(2)..le16(16).."data"..le32(#data)..data
    return wave,string.format("%d Hz / %d-bit / %d ch -> 22050 Hz PCM16 mono | %.2fs | peak %.1f%% -> %.1f%%",
        rate,bits,channels,seconds,peak*100,peak*gain*100)
end
local SOUND_BANK={
    [5] = {name="Neverlose", data=[=[
UklGRqSUAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YYCUAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAA//8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAQAAAAAA
AAAAAP//AAAAAAAAAAABAAAAAAD//wAAAAAAAAAA/v/+/wAA///+//7///////3///////7//////wAA/v/+/wEAAAAAAP////8AAAAA/v8AAAAA//8AAP//
AAAAAAAA/v///wAAAAAAAP////8AAP///v///wAA/v///wAA///+//7//v/9////AAD/////AQD///7//f/+//7///////////8AAP///v8BAP//AAABAP//
/v/+//7//v8AAP//AAABAAAAAQD///////////7//v/+/wAA/v8DAAAA///9//3/+//+//3/+////wQAAAACAAAAAAADAP3/AQD8//v////+/wEA/v8HAAYA
/f8BAP7//v/7//3/+//8/wkAAAAAAAcAAwANAPf//P////T/BgD9////BwAJAAIA+P8BAP7/+/8BAOv//v8IAAIAAwD+/wcAAQD+//b/9v8JAPn/BQAFAAEA
DQD7//X//v8FAAkAAQD1//3//v8GAAgA/v8EAAUA+P/1//z/BQACAPz/+/8GAA8A/f////P/9v8MAP3/AwAJAAQA/P/6////9/8CAPr/+////w0ADAACAPL/
AADy//j///8BAAYACAD0//b/BQAFAAAACAD5/wAA+P/r//r/CAAKAAQA+/8CAAMA+v/+//L/9//+/woA+f8DABMA9P/3//H/+f8TAAMA+v/7/wgACQACAPH/
8/8FAPv/+f8MAAkACgD2/+3//f8LAAwAAQDo//j/CgD3/w8A/P8FABsA8v/3//b/AQD9//b/AgAEACkA/P/t/woA6P8EAPn/4v/4/wgADAD7/xIAEQDr/w4A
4f/w/wgA+P8TAOr/CwAfAP3//P8FAPf/8v/2/+7/5/8ZAAgACgATAAYABwDv//j////q/wMA9P8LAA8AEwAhAA4ABQAPAAIA9P/7//n/9P8RABUAGwAfAAAA
+f/w/wIAEADy//v/AQD1/wgA/f8SAAsA+P/w//r/7f8KAOf/6P/p/wQAAgAAAAgA6v/0//D/7P/Z/+j/GQDn/wgAGwDv/wQA4//Q//T/BQACAOv/+P/3//f/
/f/9//j/+f8EAPL//f/y/+n/EgDz/xYAHwAbABUA5f/k//T/AgD6/xIADwAGAC0A8f/y////0v/z////8f8uAAAAMgARANP/AAD9/wgABQAGABgACQACAPz/
DwBEAA8AMQDS/9T/HgDt/yQAJwAdADYANQBBAPD/IACz/8L/GACx/8YAsgCn/10AVADu/3AAMQBv/wgAPADB/3YAJQASAEAAu//p/1IA1f/3/9z/NP+d/8QA
1f/1/zwAfv/P/1UARf+0/yMAPv8rAIgA6P/WACv/yf9TADr/bv/HACX/rP/9AI7/WgCL/4UAV/8DAI//6f//AAD/NgAvANoAOgCOAMwAFf8vAR4AhwDt/1z/
zQD+AIL/CgE5AJb+qADd/4b/A//jAHz/PP8TAaL/8v/x/z8ADgAp/6EAnQGj/2YAZgEsABcAYwJnAJ3+cwHi/2sAXAAYAMP/mv5xAPz/Cf9v/ogAbv6A/j8A
sf4p/7z+jwA7/iD/nwDW/zn/KQDs/7L/ygBmAFEA7P6VAYH/jwBK/xYAov9+/4oC2f7Y/yEAFgBg/sb/JwAT/3j/eQHL/wEAcABpAP//Mf5vAUT/3AACAGYA
QQBFAAMCsP8JAXH/y/6RAOn/PgCa/xYB5ADE/kwC6ADW/yb/Y/9g/wr+ywGNAZ3/vwCLAKIAQ/+k//n/gP1cAGP/FwDsAAgACACz/QIAP/4S/3UB9P0i/ln+
dwEaANP+9QGo/s/+fv9sABL+NP6YAcYAdgBqANIBBAE1AF//XP5c/00BAwDjALf/ef6UAV8CPgK8/Fj+MgDD/gcA4v9bADz+9/9gAev9jP6F/+wAtADQ/ZL/
f/5tAGL/uv9GAPL+ZwBf/0EBvfz4/4ACiAJeAOX+EwBz/u790ABTAxf9uwC2AAQCIQDt/kcElgBG/+0AzAEd/igB7gBLBE8DvP0yAAAAxf8sAX4DmAIB/yf9
ZQIqAGX+kwGK/fAAQQL+/bUAFAMP/Uv/tQIMAMX6kwCBAhQCzfph/VQFKP/J/QD/BQJ1/pYAgAJTAbb/wfkWAMQAJv3QBDH7SP97/4cA2f5V/I38x/5PAVD+
Ff5u+SD2WAfx/gsEgPpF/nED6/3uA0b/WwF2+U3/9/pSA8EB1wG0/HX/+AGb/KP+EAB+Cmb3ewF4BKX5jv71Auf+qvoZ/hb+ECgx7RjUwBjW6svkxhJE+l7Y
//Rd048VGg+a1Mv8HeyVzAgJvPS6EKsHUt7O8wUVK/iuF5IR/98cLPPjeRhUKkHx3h9OIsEBKvKHJ/v15wbyM3IA+ho1AeE5sv488JozfvHTAN8hTv9UC2sU
Mx2c9xoj1vxk8JEjFtJUJ+v/UPV1CgcRBQ585+knQ9u0DUUbk94/CGoCPAno6RYZGPfw6IkS2/gp8jbx6P9++yTn+RRC5i7qwiEj2Crv3vtNDjfe0AbcB8XP
NCYx3dsD3flf5+j/dOapGC3UjBE886jvrBmZ3A3/F/p78gHp4wTDELfeVBnhD+TixxlD+X/4HO3FDaz7mNLCN4bwEgxMFG/26vsO9nwjbsAeGZn9xOo4IWX+
SxV6788cE/nY+BED1d66Etv6SPqkEIv/TxPABz8J/PaD+YISdNV8EesADfc1E2IJTSEv3yItD/HD6s8RneraAbjx6Ctx5eYUGCQj4WwTAAWE/iHv7QmkAAX3
6SIr/nz/qxfB+9AQf/nW+pwAFv7bDJHr3SSO8zkIJBJm5F4Mf/wLF1Df1xaADqjrqShj9wz4AvolGODwSPdoI2XrvgWgFvDz+vqYB+UDOe+cBWMK7uOcFVYA
5gVnCHb7QQht61gXneg/AcP+DfSOHez1Ng5796gL3vIF97UK8dkPEVsHGvTyAg8QuAOl+ngZ9etF5o0XJPLY8D0KEgGT/GkJnhp84E4Hgwrv42gBAPS1AZbs
wxYq/374SB3e8r4LCPJZ/cT16vj1Awz4kRUp9T0J1A6d9HgBGv107ozzXwrzAEfpjBNzAsryMxh29rj3OPnxD0DoevP4GNvodhctA2n/q/WxB8YI+eI3FBjt
DgKnCZP9qgJu9zMLJfFPBOP7ePMrDlT4kACLB0D4FQLgAMoDfut2BPsIbefIG9b7ePt2AysKoPlO6jIa1ty7AQcNIPgiAfUEuBJo6zET1voE6W4H5Pkm+j/8
xgiWBvYJ8xE+9FL8FgOh7dUFq+21/LsFNAt6BiH4DhoY6YMNVf0N5lb/Uv4kBn/qFSA//SUBACD69Kn2Nf7lAyDlYgINDZ7voRFRElz2Mga+Ayv4EPHtAYP4
M+8LFJ31ow3rBLL/hQlA+8QIpOpECsjuGgKMEu/wvAxGBOAIkPOZCGf54ehSFBb6L/G9CH8HkPhkA74NoOy9+PUV/+oaAYMLOP4H/7MHqAsP5KYSufg/9hEJ
c/m7ByX35xLG8q8Cf/6R74YLO/HsAfH/7QFa/7oJ1Qq88ZULqgXA6pIF+v638JsHehE3ADH29x367772Ggy25rz1if9ADzfoyBFrDU7xnRcb/N35I/MiCh70
wvVnDnr32A4LDuYDFAMl/zz7ofih+dvzIfb5DDD4cArMEWLziAmBAWD+jeidCf/3P+zOIDr5iAMBC9oTvfS1/p8N29wRCDYFqvWH+5QLhQU6+hQS5PeD8+QI
+fjB90P+gPwrBo4FQQx4+hMKhAE3+FUMu+shBa8DpgX0+qMDCwpZ6hEVWvfd8mYE9wRk+vP5SBRK7vUBOg8M9BT7Ignd/qb33gxDBzn1TQ0YBpzzIwZq91v6
8flHCGP9C/6rDbf2VRAl+Hv5ePsF+E7+MPqGDIXzyhI3EB76aQddAYL2YfSYBkrw8/QBFUsCkv2nEjsAFflXA5X/xuaI+P8HTO1LDI0IfgayCCkO7QGu7hUI
KOwr+4T9fvycB1YHnA8v/zMLa/hd+IL/Vu+5+fL/8/vzAE0PyAfL+xEM0wGO74cHWPcL8ZADGwwM/ZX/BhdI9OsFqgfd8Yr2VQIoBEjv+Avo/2X8LA18/hH7
A/zWBBf71v4rBGv8XAgSAxn8XwQ++lb/kwK9//P9cgPSClTz0gnXAKzxfgJz/vn6Xfe1ELj3LP98FtX6GP7uAlf/Hu9mAn0BJ+++DaoNSgHgB+UHSPwb+Xv/
KPBI8VMFiPyKBngGRQUTCzQDqwG68tf8RfG1+vsDVPS9DAkNjgqLA4wL4PwK7ysG+e2678YEaAM1/YIMexO2+UkFLgdp6zz3af7f8ev4MAsRClT/cBPRA7r8
hAZ29lv2KvVqAt36iwIuBsr/OhD2/uMAjvz091L6h/xY/MnzEQxfCIP98gpjAqb49AIeBPvy/fmsDqX60P9XDSL5P/0KBhAByfDjBGsFsPTfCcUA+/yB/twE
b/qH+H0GFfmHA6sEmgMSBvgBNwEI/pn+dPdn+34Adfl3B+cJ0vxZB50IVPzD9en/fvMj8dkL6fpE/psPeQ+MAGAEpwYu65H+If5X8F/7SglnCPkCbxHaAev9
cQXJ9vnxw/SB+d375gLMB2sH/g5rB9AAewGe8Wj2vvlO98z7gQmXCyMAbBOlBbL4WQGY+Zbv9vUuBfXyMAFdEnwC5QV0Cq/+1fTtAZf5Gu7vAbME+v+XCagH
8gHaA7gFrfnp9kj+q/joAfH9oP4+BtED2AMq/8EAtfV2AXUCl/WIBF8FEP8hAD0IZ/kB+ZEKI/v9+kgKqgET+oEGDQT89OD/kgNH8/cAUgVk+3oBMQlNBT39
7AVl+Dj4Iv9++AT+PP/fCEMI4wpaAoD+4wPO9dr5vfjt9KD9pgmhBDkAXA/5BoL8VAQw97PsyvuB/+n2zAEBEhUEeAqGD//5c/kp/cP3E+4h////zvyVDvcJ
zQeGBfoDx/jV9eb3vfGn+/T+awUdDaQIkgZ1BwUBVfhF+rn4Y/KIAroFm/otCP8LvgN3AZkGnfXI868FhPUz9jwETwbBAIEJ4AdC9rwDrgKe9hL7RQFA/3kA
LAdK//b+XgW1/uz9Yf5B/AcB+v8KAL8AtwMm/db9hQPK9gz/BgN+/UUBZwrAAxj5Xwi7/fr14gBx/Cv3kgPlC1n8wwM0DJb9VP6t/4Tz6PNcAO/+MvsACX4K
GAemCqf/Ifoi+Yb5LvdT+Vf/HgINDnUHPwYXCXT/jvtt+gT21+7+/aYB9/thDIAOfgTzBpkH+vVM84/9QPLT9c4IOgSqA8wOTwz6/7YC0/5A7yT5avuD98j9
EAb3CPIH+QqX/43+yP2693X5w/YR/CYE1AfWAiAGaQlR/74Bz/9o86P5rgLa+8z7qgjDBNL+Hwru/qn1iwDC/+v3Wf7fB5H81gLZB+f7K/7+AdL+2Pr0A+kB
KP5aBMsAqwBLAFP95fv3/Nv9ov4WAiwAbAMXCi4AUPwpAH75Q/i9/hH+yfmkCvMMoP/PBkMF5fp3+k3+lvHG9CsHMwA+AWcLOAn0Aq4FwP4e8Rb4s/qL9rv9
pAROBxALfgv2BSgBmv5o9732ffU/9mQBpgLvBcIMGg3iAtcAS/9u8Pb1Ffrs9Fb9ZAwcCdYDPg7GBMD7WAFr+QHw6Pp8Ahf77wEeCywFnAcDCQ38VfhB/CP6
GfZ+/FwAeAPICd8E2AOzASf/2P1p+0r5GfylBEz/OwHKB3UB3/8OBL39hfeoAXgAZfhoA4MGSfx0AW4EL/q2++sDo/sQ+8IIHQMv/6UEKQJU/Dn/8/6F9gz+
gQJMAWsDcgSjBUcEhQED+o/48PfA+Kj/yv46AVkLJgtKAzIDNgAD9ob5/Pyj89/7VwhUBBsFNw0DB+H9GQQf+qbvWviz+mL4KgHXC+0G/QmeC+//2/tJ+mH1
b/OM+h//9wKmCCUJmQqrCNAArvyV+I/0M/h0+3v6CQGeDPIHmwWmCNv+k/rQ/Zr4M/Ef/hQEaf56ByMKUQPPBNkGf/kg9r7+Nfrv+c0CMQN/AuwHFAWC/T7+
tf5n+tX8Xf6S//ICwAEoAvkByABm/psAJ/5P/MADNACq/f8D1QSb/bj/IAEa+Hz93QI5+3j+UgnbBNn/TARC/sj3Af9q/Fz2MACjBm8ExQVJCMsBuwBUAEv3
ffZD+eD83v/TA1gGzghYCdIBmf8Z+3j1M/g1+jT5RABbCRkGGQdYDG4D2vz0/r/26/G8+p/9Jfv7BhYOhwaGCCUGEPvu9176bvQ39NsA5AIKBW0JLQh6BckE
UgDq98f3rvji+i3+LP9XBD4KjQjyBNkCk/xj+UD8lvgf9mcBiQTFAegGQwciABcB8AKZ95r5RgHZ/GH9HwUyBCkAHQadAdP6vf/x/zT7Kv7NAnkAaQE0Anb+
u/5IAK39jf0L/0kB0gMOAh0AIAL7Akj9c/1v/HX5RQCHA4D/rAEnCpoEbv8VAfv4efaF/dT8tPhgA/gJmAT+BpkGAv41/Tn+lPbH9eP91f8XAbkHYAiGBzcH
JQFQ+xD4/PZ+9hr6l/06BO4KsQeuB1MHiwA8+n35MvUr9En/wwC8/1oJWA2yBlEFQQIP93n3tvsL9Qr3UwOnBR0G+gmPBqcAwAIS/vX0e/fZ+vD8LQAPBC4F
IQiTCDECF/8U++r5SPus+rv7TQK7BeMCCAXmA/L9If+E/1H5P/xwAtP+c/4nBW0C8P7QA1//T/vPAKoBxPuO/94EeQDIAZ8BnPzA/FgAm/2I+xIBXQN6BCAE
6gCK/5v/G/3T+pz67vuAAWUFMgNABDgIAwPn/qb9vfdd9gD9+f0U/IMGAwpIBZEGowTO++n5FPz79PT2bABqAQADzAkDCqwFOAUu/273Z/cu+O/2ePsXAnAH
sgrnCEIFTQKa/s74D/cj9Uv4OAEfA/0CugfPClgFgAMf/2D2gvg0/Gz4HPqhBGEGLAaRCS8E+P0TANz8h/UR+Tv+Pv6WAf8F0wOXBG0F+P98/Ij8q/yT+9/9
0P/zAnkEJQJKAs4A1P5i/vb9wvtq//sDh//f/tACwQCQ/t8ASP01+4oCZQOU/WEBMgUTAUkBQAAS+pb6sgAp/iz9EgS8BV0FvgTKAMr7PvzP+/T4R/va/owD
UwbcBWgFPAWdAQH9K/u19+H3c/3o/nIAgghwCsgFKwWHAif6mPhw+YT0bfkBA8cDOwRICk8JqAMMA+f7FPXe97P6PPk//VwFLQhjCtgI2QIQ/xf9fPlW9s/2
LPvYAcMElwQCB8MHtANzAa386fYa+bT8x/pL/R0GPQbkBc8HLgIN/Z3+Zfys9kD8EQFj/3sCOQWFAiICPwO6/Zb7Pv+M/sb8Bf/fAEgCbANuAVT/zP8+APH+
Nf6K/UgBhQQaAUr/OgBC/7H9K/9Z/BD87QOmBG4AQgIEBHz/EP9i/kP4ofpMAe7/5/9JBvQGRgQaBKP/uvnq+i77Bfmb/AIC2wQYBtAG5gQeA7r/w/r0+B/4
VPrk/fv/EAN6CcUKHAXHAmb/iPmL+Hb4FPYL/BMGdgZzBd4IUAZoAR4ArflR9Bz5kf0H/PD/WwY4B7QIQwe5AJf8tPzb+SX3C/r0/aMCogXXBZUFwQSsATb+
TPvD+NX6vP1R/UYA0AUABVUD9wM6AKj8YP6F/DP5Ov8cA3cAnQG7A8IAWwCYAUX8pfv7AOUAN/4CAEMBwwBPAi4AofwD/ocAzv8l/yIAUgJGBHUCLv+5/f38
tPz5/VT93v7BBPYF4QK6AgQCGf1z/CL8w/jd+8cBcgEiAtoHqgaUAh8CAP75+E365/r1+Fz+SgUWBl4GIAcQBPMAHf67+Ej2KfkI/Ur/9wE1BRwJSglHBMj/
APw/+f74WfnM+Hv+6gZsBz4G/gbQA1b/V/7D+Vr1Zvrl/ir+3wHyBiAG/AWwBYX/N/ss/Oz5Rvj2/BIBBQN4BU0GGASOAt//1fu/+qr7tP3U/mP/yAHKBNsD
FwG7AAr/IP56/2H9eftXAJsDrwCZANYBf/88AFwBzvyo/FACeQJ6/9wApgDq/sIAMP+q+8f9iwELAe4AtgKJAqUCUAHa/eD75vuW/Mr9q/8yAsEFEQb9Av0B
KwCt+2D62PqD+iD+FQN3AjoDBAgcBiABf/9B/OX43PqJ+7758/9PB1kHeQb4BTQCD/87/dD3kvXC+oD/oQEIBAcGXQcnBxoDa/1W+nj57/kW+9n7agA/BicH
BgZ+BTEC5P0F/ej5mfcw/JD/df86A1EHAwWkAxMD7f2c+wH9q/rC+Wj/FQPfAiwEBATAAaABr/+K+z77Z/4rAAcADwCXALsCvwJOAMz+U/6R/8cAS/9G/UEA
3ALAAPD/of8D/jD/7AAw/kz+PANLA7gAWAGx/8z8/P3I/b775f4NAxECowKQBJQCTQDY/i38zfrH/FH93P1pAccEWQYJBUACWwAB/9z7Xvml+Xz7QgBQBJ4D
6gMSB4sFlwCE/Qn6IPih+yb9GfxtAbIH2Ad2BrsEZf9m/FL8nPhS90z87QD3Aq8FgwbmBCYEUAG3/F36NvqX+iL8z/4/AowFDQbrBA0EGQEd/V773Pkr+mv+
FQGaAFsDdwbmA4YB+/+p/IH8C/8T/Xv7hABiA2EChwKFAZj//QAEAbX8SvzX/wIBqAB5ALX/VQCMASwAJP6D/jwAUwHIAIj/ngBJAb7/6f51/oD9qP7JANn/
HwF9BAMDVgCiAOH+f/tS/NT8rvxMAbIEsgK/AroEGQKY/vP8mvqr+jD+7v6V/hUCAgaNBnMEQwFX/k/9vvul+Zf5lfwvAuQFggWEBCQF+wKt/tL70vh8+Mr8
hP+D/2MDXAf7BX4E6ALg/S/71/vt+dn58/4OAooCawVfBqoD4QFT/7L7DftR/MX7tfyRAOIDZAVmBJwCmQFaALf9VPuM+nn89wB1At0ADgIYBIYCegDU/mD8
n/34ADX/If1TABICIwGEAZUAi/5yAKcBZP4G/oAArABYAPUAsv+0/tb/Yv+c/vr/awGcAaQBbgG3AFX/Tv2+/ND9ov7S/0sBtAFuAwMFGAJe/kT+xP3l+4r8
+vwF/iwDUAaUAz0CTAO/AML9F/x4+S/6NP8dAYkAZgMaBoAFyAN2AE78P/uQ+7H6ZvsK/0IDBAZiBtwEKwNIAOP86frJ+W/6s/1uAJoBwARpBskDGQJdAQr+
lvuk+3D6yvsbAeYCEAJhBLUFFQOrALH9Z/qt+4v+vv3X/VoB8ANTBBMDaAD7/sz/MP8R/Vb8D/4RAS8CFwHIAK8BUgGGAID/w/2j/vcAIwDX/mIAggBM/0oA
NADG/kwAcgGz/1QADQI5AOD+8P8D/979v/6Z/hH/WgLtAy4CZQFMAdv/7P3J+/j6L/2FAB0CSwJ4ApsDPwQ/AS39M/yL/Kr8pf0I/vz+mAPCBmsEXgLmARj/
qPyy+4n5Nvqf/5ICxAIHBdcFhQPGAUv/N/sq+nn72vv1/eQBBAS+BDgFLgS/Abv+p/t3+ov7OP35/lsADgIJBdEFlgLg/0n/8f3X/GT8GPsF/XYCLARrAvUC
awOBARkAlv1u+jz8OQAxAKH/igFiAjsCAAK3/939O/8kAOf+YP4i/wQAzwDWAGQAcQBiAEIAFACI/7z/fwDy/5P/pADU//r9p/7E//T/TQGxAUIAbQHiAuj/
Bf2D/d/9Z/7f/3L/1f/LA3kFawL7/y//Nf6h/Y/8Ufts/fQBCQRxA6kCkQJbAkwA+/wm+4r7EP0B/w4AGQEHBNcFJgQTAkUAAP0f+3n7Yfvp/AsBOwPiA70F
9QTpAIb+VP2M+7f71vwH/aH/4AOwBC4DqAIWAtAA/f4B/E/6Vfx1/88AFgEKAggEvAQtArr+I/0P/dT9N/5n/ZL+VQKcAxECegHdAKb/1/8Y/+X88v2KAEEA
EABOAbUACAAHAWMANv8lADgAC/+l/0wAKv/N/pL/FQCkAJ4A1f8aAFoBsQGbAOv+mf7W/5f/vv2z/YH/mwGMA+kCbQCkAK0BAf/8++f71Pw4/xMCrgH0AIYD
eQSNAS3/tf1n/CH9Af5X/cz+egImBPwDkgMKAu//Rv5+/GP7//um/cT/CALUA7wE9APAAUsABP9n/Nn61Puw/WQAKgMtA70CWgS2A6//B/1O/Dj8/P0k/yb+
w//ZA4cEcQIqAQsAVP8+/079M/sG/YYA5wHxAfoBJgJEAiYBt/4e/Xv93/7C/3//x/8hAWEBsQCxAEIAc//+/wsA7f5t/yQABv9V/xMBhACN/1oAdAB3AJQB
pgC4/rj/1gAy/+P9O/4V/+YAAgLEAEoA+wGNAo0ADf79/NL9+/7t/tf+PwDVAq4EjwOTAET/Ff+W/VH8ivx1/QsAIwNEA1sCEQNsAu//rv57/bv7dPxU/hr/
DwGuA9wDaQOQA3oB//0Y/HX7/Psf/t//1wDnAvsEigTaARf/6P31/W39c/zE/Pr+IgLiA8QCgQFYAj0Crf85/QH8b/wE/5sAwf+aAEMDiAPnAXIAjf7H/dv+
h/5n/dP+/gCFAeAB1gGbAP//CgBO/8X+NP9q/5X/NgCMAB4AeP+e/7AAPQGMANz/l//E/1cAmf/C/Ub+qgAPASQA8v8bAEoBvwIUATz+q/7m/+n+zv3F/br+
qAHfA34CzQAmAeQAA/8f/fz7s/wz/wMBZQHpAewCSgMzAvX/Gv4d/aH8Mv1z/m///wARA6IDQwOhAjQAiP1J/Vn9d/wl/Qr/7ACbA+kExQL2ABsB0f8n/Zn7
ffuA/R4BjAKoARcChAMOA4oAsP1l/H394v65/lP+lf8jAp8DhQKuAEkAIQAb//f9C/1V/bP/iwFGAXMBEwIuATcA9P/F/hH+If+Q/4j/iQCXAHz/EgA5AagA
5v/F/6//VgDZAHD/KP4h/4wAfgCE/yT/VwAUAhcCYwD6/kD/SACp/5D9Qf1i/yUBoAE8AY0ATAGYAgkB8/01/cj9E/7n/pf/IwBvAnAEOAMYAeT/Rf71/Af9
Jv3K/QYAEALgAlED4wI2Ac7//v72/cH8Svx0/eP/AgLgAukCvgLKAtQBi/6A+7D7iv3T/tf/oADWATAEnARSAX/+Yv5r/uT9f/0z/cD+QgKSAw4CTgGNAf8A
0f85/sP8aP1r/0gARwDRAKUB+wGaAYsAY/+X/mP+wv4Q/1L/FQDDABEBjAEaAVj/0/7y/0UA5/++/0n/of/XAAsACv61/ukArwFdAVkAVP8jABgBTP8//Qn+
8f/bAJgAw/8VAAUC2AIaAf3+dP7r/sn+z/2n/UD/jAEjAxUDugHVAHYA7v4l/dP8K/0m/m4AJQJoAuAC7AJ6AUAAFf+//Kz7Sv0M/xcAWwEpAsoCugOzAmX/
RP1o/cT9j/1t/Vn+GQECBFwEagLFAHUA2/+p/X771fty/jMBfgILAq0BnAKDAvT/of1A/bv9t/56/yr/t//bAbYCxwEdAVgAJP/Z/rn+/P1M/rT/oQBhAfsB
MgH0/9n/FwCs//n+rv5F/3QA6gAAAP7+ff8DAUMB3P8w/ygANQEfAaX/8v1k/lAATgDf/iv/6wA+AmoCzwDM/g7/EgD4/oP99v1k/+cA7gGFAfEArQHkAU4A
ef5o/Qj9qf34/i0AZAG0AnEDDQODAVf/UP1L/OH8P/4K/9//xgF+A7cDmwJ4AKv+nf59/sT8BPz0/bMAxQJvA20C1QFiAioBuP2K+wD8zP2z/4wAvwAuAgsE
igPhAJf+xf3b/eL9pf0i/v3/KgIPA1UCMwGUAOL/0f4i/uj9DP4j/4YABAEsAV8B/AC5ANUAt/8B/gH+Kv/t/10ARwAHAAIB7wGNAJr+sf4PAAUBzwB+/9b+
8f+uAHP/If7Q/uYAPgKrATgAuv9PAGkABf9t/cv9rv+yAJAAogAoAegBPQLbALL+A/4j/sj9DP4j/x0AlwE4AyoD8QHBABP/jP1S/UL9Cf1c/gEBFwPhAzoD
pwGRAM3/9v2/+2z7lP1uAOcB/QFEAikDXgOZAVz+Qfzc/Br+Av4I/rP/UwKBBHgE7gHG/2n/iv6m/On79PxN/ysCYQOFAvUB7AHFAAX/xv0S/YH9Cv8uAKUA
NwG+AfAB0gHvAFL/Ev4P/vT+hf9i/6j/3wD8AfsBlwDj/uz+RgA4ANz+nf6+/woBZgH1/2b+Vf8aAcQAev9j/2AAjwF0AVf/vv2U/sz/o/89/8T/KgGFAlYC
lAAe/+D+7f5+/gL+W/6b/w0BKAJ/Au8BOQGtAI7/Cf78/In8Vf3Z/x0CpwLGAggDaALXAHP+y/tP+4H9YP/d/88AlgIWBDYE/gHC/nj96/2T/YH8yPwo/2MC
QASpAyECagHwADD/gfwj+1380/62AMUBbQIRA4MDcAKy/3r9z/zX/Jz9FP81AFMB3gJQAzUCxQAr/9P9//2//pb+ov7h/1ABIALpAZsAwP9CAGgACv+v/Q3+
1f9JASUBJQD9/+EALAHB/x7+k/6RAIIBvgCX/zP/2/9TADX/HP47/zMB3gF3AZ8A5v8TABAAp/6Q/TP+Xv9lAGcBuQGWAdUBnQExAIP+UP3d/LT9Uv91ACEB
JwJTA3IDywEu/z/90vxS/aL9w/1S/5cC6wRuBFkCYgAp/1/+0vwF+9H7YP9LAhED4wKfAqMCOwLK/338g/vR/Bz++f4PAKEBrQPRBHMDnQB2/k79ovyH/DL9
xP4RATAD/AMjA2wB3v/E/vb9df04/bX9of/dAXYCyQFUATAB7QD+/wD+uvwP/ikAkwAfAFIAOAElApkBP//X/fn+TgD//yj/Nf9xAMIBTwFe/3z+eP+AAFkA
v//v//kAmwHMAA//7P1A/j//wf8TAN8AsAEPAtIBggC1/u/9Fv5O/sX+af8CAGkBKgMzA5gBGAAU/0j+k/2V/F/8rP4gAs4DcQORAusBIwFA/0v8kPry+/n+
+ACLAT8CtAN8BPsCqv/N/B388Pxf/XL99v7uAUYEsQRKAxEBfP+O/hP9tPsg/AX+VACTAr0DcQPJAukBFwD2/W/8xvu+/D//XgEpAogC4QKqAmsBIf8E/cz8
Q/5u/3H/i//mAKIC4AJPAX3//P6e/6D/Qv6K/SD/bQEyAlgBGQDN/4IAUwCu/vv9Y/8OAYEBvACB/zj/8//n/+v+0v7y/ywBzgF0AV4Apv99/w//Wf4O/oj+
yv9sAXwCVwJpAaQAIgAX/339fPwI/RL/VgEtAukBYgJAA2kCuf/y/LT7nvxE/s3+Y//xAd4EYQVFAx8A1f03/dn8wvvl+6z+QwJOBEYEEAP1ASMBfv/t/C77
lvuT/cP/eAHHAr8DGgRaAxgBDP7r+337U/wC/uP/WQHcAlkEJgTgATz/gf0K/Yn9wP2u/S//HQLRAzkDjgFAAPf/yf9B/oL8Fv2s/5kBmgG8AKgAjwG6AQQA
7/28/U//dgAWAH7/EwBGAZ4BeQDM/mn+k/+AAGsAWwCoAN0AwgDX/0L+oP2D/sr/7AC2AaQBUwFuAeQAHP9v/Qn9+f2R/30AewAdAdkCuQNDAn//j/1T/a/9
Xv0S/Z/+FQLfBLEEfwLFAPP/sv6Q/Mv6VvuR/vQBLwM3A5sDugN5Arb/a/y6+qr7hf3m/nYAfgIpBMgErgPrAC7+wvxF/En8+PxY/nwAGAPNBG4EfAJlAOP+
ov1O/If7c/xQ/4wC6gMlAyQCzgH6AOv+nfzO+2r9///5AHcAzQBCAucCrwFe/9L9Tv5x/y//Y/4e/wsBUwLrAUoAF/9S/9r/d//o/lH/dgBKAQ0B8//+/uL+
YP/E/9n/EAC9AIUBywEOAWr/Gf4c/rT+3P79/uT/oQFTA00DLgEh/6X+h/6k/br8I/15/3cCogOxAuQBAwJvASz/S/zZ+gj8nv5zAGoB3gKvBA8F6AI+/0T8
RfvG+6381/34/+4CFwUhBWYD/gDV/mf9XPyA+8775v3RAFgDqwRRBPsCowHX/zH9+/qi+l/8Xf/nAekCUgP2A7MDeAEy/t77wfs+/Yb+Fv9DAJ0CdATmA1wB
EP9Y/m7+A/49/Zz9z/8rAqUCkAG1AKYAnwDR/1v+ov2d/iQAvAClAJ8AxgD0AJ8Ad/+K/uP++v/eACQBqgD3/8X/rP/0/i7+d/74/8EBeAKwAYUAHwADAAL/
Wf2//CL+YQC4AcEBnAFGAtkCfwF6/kP8Ofxu/Yf+Ov9sANkCCQWoBPQBNf+Z/cn8Nvzf+9D8w/83A/MEtQR5A9QB7P+4/X37b/qZ+2X+UQFfA1AEUwSiAxwC
jv+l/Oj6QvsH/fj+mwAxAvEDNAV5BHIBJf58/DH8RPya/OX9vwAZBF0FvwNfAff/GP/d/WP87fur/aEAVAIiAq0B6QEKAgcB+f5L/Vf9pv6g/9D/KAAqARAC
6AGrADn/mv4B/5H/nP+X/wcApAD0AJwAlf/Q/jr/MwCiAIgAcgCzACYBzwAj/5L9uf0R/ygAjwDXALsB5AKZAj4AwP0N/b79WP5p/ur+0ABMAz0E4gLXALb/
Gf/T/Rz8ivsv/UQA2ALKA8UDnAO6AlwAPf3w+pL6PPzG/vAArwI8BOUEDgTdAeL+SvxW+9v75fxR/l8A0QLlBGQFmwOqAGf+Kf0s/Gj72/s9/r8BSwSJBE8D
PAJiAYz/w/zp+oL7Av6CALcBLAIWA+EDzgL4/2f9lfxT/Wv+6f5n/+kAmwLZAqQBLgBS/zD/KP+i/kH+7f5BADgBZwHvAEcA+//t/5L/BP8D/+H/AwFtAakA
V/+u/g//f/9R/1j/ewAWArACjQGC/1v+nP7F/gP+uv0t/5wBQQMDA5MBtwCWAIT/Pv2x+078mv73ACcCjQJBA8kDmgK5/+H8ivve+xD9Z/4MAFsCmgRZBQcE
YwGe/on8eftb+yT8JP4+ASwEfAXNBLkCWwCK/gL9bPvd+nz8kP9cAsAD0wOYA2QD8QGw/oz7p/oC/Br+uf8OAfsC/AQFBWIC/v4P/dT8Ff0m/cD9v/9pAtQD
HwN+AXgA/v8o/+j9If2p/V///QCBAVsBVwFMAdAA4v/D/jD+x/7j/3UAagA5AD0AkACYAMb/5f4v/2EAOAEBATAA0v8qABcA1f6R/QD+BQDTAScCkQFXAYAB
wQCM/mL8SPwm/goA2ABMAUoCbwNTA0IBjf4c/QP9F/0n/fn9BgDLAr8EoATwAvEA+P79/HD77foO/OH+MAJeBOoEOgTIAt4AiP4F/HX6B/t1/T4AOgJyA2AE
wgSYA5EAEP0q+3T7pPyy/SH/mwFaBJUFQwRqASj/G/4e/db7lftk/ZcASwMFBDwDbwK+ASIAvf0G/CT86f37/xsBegH0AWgCBQKrABj/Lf5A/tr+O/9Y/8H/
sgCVAa4B3gDB/zf/e//I/4L/Qv/T/9EAIAE6ANn+dv6B/5wApABWAMYAmwGRAQUA+P1J/VP+dP+s/+H/GAHHAmQDDwLA/0H+7/2u/Rj9Mv3e/ocBjwPdA9YC
lwF0AOj+5fx5+7T7jv0XAD0CegMGBAUE9AKFAH39JPuB+s37H/5YAF0CUQRsBaoE/wGO/hz8j/sL/Jf8t/0oADADFgXHBNcC7ACq/yX++/ui+q37tP7AAU8D
mQOiA2sD5QHm/h78Yfud/Fz+q/+/ABkCbAOSAwIC1P9s/vj96/36/Uf+N//QACICRQJ5AYYA5P+d/1P/vf5q/gz/OADkAKYABwDo/3MAvgAYAD3/ZP94AB8B
ewBF/9P+XP/H/1T/4P7G/7kB2gIfAnQASP/s/oL+if0N/V3+5AC8AgIDWQKzATYBIQAi/mP8O/yD/S//owDeARID/wO/A9IBBP+p/Iz7v/ve/In+sgAsAxEF
NwVbA34AAv6C/L77evsz/JT+BwKbBAgF4QNdAtUA2P5M/G/68vqn/X4AHgL9As8DQgRJA4MAYf3l+zf8Af2+/RL/WwHIA80EqQNcAWz/MP4v/X/8z/xq/rEA
cQLjAk0CeQHBAO//7P4X/uD9e/6b/4IAwwDUACoBeAElARUA5v6b/l//FADx/5r/5f+SALkA6f/3/jr/ngCEAQ4BJADj/yMA2/+l/p/9K/79/24BpwFzAa4B
7gEgARn/GP2I/Hn9yf7G/90AZQKlA5sDAwKh/7X93Pyx/N38tv13/7kBrwNqBIwDyQH3/zH+b/ww+0D7Kv1qAFMDlARnBJgDNALY/938rvq5+tz8Z/8RAToC
qQPDBCAEhwF9/rL8avyX/Kz8nf07AFYD6QROBH0CtQBT/8b9D/x9+/X8kP/EAdsC/wK+AkMCDwET/1T9yfx0/cL+/v/GAF8BCAJCAn0BAwDD/nf++f5s/0//
NP/i//wAWAGkANb/4P+EAKsA0v/x/kT/XgCvAMr/4P4K/wsArQBVAP//xADeAagB7/8a/oL9Jv7t/j//4f98ASMDWwPnAeb/iv4G/q/9Q/14/fH+JgHfAmMD
4gLwAdMAX/+F/e77sPsp/ZT/ywEkA60DvQMgAy8BMf66+x37Ovz+/Zf/NgFSAx0F6QRrAkv/PP14/DP8Ffz8/KP/4QKXBB8ErAJ0AV0AqP6A/FX7PvyO/qIA
0AGlAnwDsANvAub/Zf1C/KH8pP3A/hwAtgH/AkYDNQJaAOX+Zv5k/mT+df7p/vr/OwGzASwBjAB4AJAAJQAh/1b+rf7S/2wABwCY/wEA2QAFATkAf//e/9YA
6wC7/5T+of5p/7H/S/9J/38AKAKjAoYBGQBq/w7/Qv5B/SP9m/7yAJkC7wKZAhYCKAGR/6b9Svxd/Mn9nP8hAUICEwN1AwsDdwET//78Hvxm/ET9f/5WAMIC
yQQIBSgDYwA1/ub88ft9+3H8H/9dAkwELAQKAxEC9wD8/pn8TfsI/Cj+HAA2ATACdgMOBOoCYQDj/a/8xPw8/c39Df8eAQsDuAPoAlAB5P/v/hr+V/03/S7+
7v+KAT0C/AFiAe4AcQCB/23+DP62/s7/XgAgAN3/YgA6AUUBcgDA/93/VAAjABn/av4R/0UAngALALP/WABgAYkBmgDB/83/9/89//v9iv2i/oYA1wEkAhcC
HgKqASUAEf6v/MD89P1p/5QAlgGpAlkD7QJUATv/hv3N/Or8WP0s/t7/KALyAz8E6wLiAD3//v2e/JH7Afw9/i4BPQPAA3ADCgMIArD/wPwJ+4j7f/1z/9YA
OQLQA4YEQQOKACT+I/0V/SD9Tf1i/pYA0AKqAw8D/AH+ANf/Sf69/DP8Tv1k/zMBMQKLAnUC9wHnAEr/1/1y/ST+L//k/ycAdQAwAdQBigFyAI7/fv/B/3X/
pP5e/kv/nAACAWsADwCmAFcB9wC8//L+Rf/f/5X/q/6N/rb/BgFbAewAuwAoAVUBWQCw/rb94/2U/iX/sP+0AC8CNgPfAk0Bbv8E/kf9F/1m/Wr+NQA7AoYD
egNPAtMAl/+B/lL9Z/ya/EX+kgBCAvYCMwM5A3sCXAB3/YX7oPsj/cv+PwDyAdQDwwSfA+oAc/5S/QL9wPzW/CH+nwDyArkDEAMQAjQB/P8l/nX8G/xZ/UL/
ygDAAXkC8AKhAksBav/h/UT9if06/gz/BwA5AUMCkALUAWwAOP/H/sD+mP52/vH+FgAdATIBhwAyAK0AHAGQAGf/x/4e/5//av/e/iz/hAChAXUBhQAVAHAA
oQDa/6L+M/7T/oj/m/+b/2EAxAGkAjMCxwBs/6b+HP6S/YL9b/4yAPwB7wLHAv0BCgHu/4z+M/1//AD9pP6SAOwBoAIGAwYDGAINAKv9RPx2/JL9o/64/2UB
XQNcBH0DRwE0/wv+Rf1f/Bz8kv1qAPkC6QNkA3YCjwEYAOH9FfwB/Iv9cv++AIIBUAITA/ECgAGG/xb+gP1z/af9Pv6I/1wB1AIfA0MC5gCn/8T+IP6q/cX9
z/5cAHYBnwE6AfoADgHaANz/qP5O/ur+iv+J/1n/1v8EAcgBTQE6ANz/QwBTAHL/YP5F/j3/JgAyAAIAmgCyAQ8CKAHF/wX/EP8R/4b+H/69/i8AcgHnAcYB
kwFZAZgAEv91/cf8af3b/mIAjgFeAuQCzQKlAaf/zP33/D39Bf7B/pj/AgGwAoAD0QI4Ab//xP7Z/cD8R/x7/QkAUgIvA/ICewLmAYkAQ/5P/Bb8ff0l/zMA
CQE5AlQDPwOaAWr/A/6d/Yz9h/0M/ob/fQHYAucCBQIEATUAU/9C/mz9a/1y/vX/GwGVAb8B4AG1AdMAUP8C/sr9kP5i/7P/6v+YAHoBuAH1APb/vf8lABYA
J/8//mv+gv9pAH4AZQDxAMEBpwFbAPj+m/4V/1v///7C/nf/xACNAWgB/gDxAPsAYAAD/7/9hP1Y/nT/UgANAdkBegJjAkQBjv8r/qD9uv0W/qT+qP84AbsC
NwNgAugAq//V/v/9Hv31/DX+XwAQAoUCRwImAvcB2wC7/tb8ePyH/cv+pf+jAEACsQOZA74BZv/4/ZL9av1R/fv9wv/OAeICmwKzAf0AcAB+/zL+Tv1v/XX+
vP+3AGQB/QFgAg8C1QAl/+D9oP01/u7+dv8cACIBEgIeAiYBAgCJ/5j/V/+L/hX+yf4qAPoA1wCRAPAAjgFKAfH/tv6g/jH/TP/U/sv+5/93AR0CiQG5AHoA
XQCX/1P+pP04/nz/XQCUAMEAXgH3AccBtABs/5f+Rv4k/hb+gP7A/38B1wIIAxkCtgCH/5j+r/0M/WD94/7VABECMgLjAdIBmwF4AJD+H/0Z/Rz+Cv+U/3sA
GgJxAzADYAFq/2z+IP6z/UP9zf2q/8MBtwJgArABPgGoAF7/wP3w/Ij95/4UAMgAXAH6AUUCuQFmAA3/Xv5U/oX+sP7//sX//QD+AR8CcAGVAPr/df+v/uL9
1v3v/nAAOgEZAdkADgFFAbgAhv+z/uL+b/9a/8X+1f4JAHoB9AFfAbMAjgBZAFX/+/2K/XD+zP+OAKUA2ACAAesBWAEJAPD+j/6Z/o7+gP75/jAAlQFVAh4C
UQF7AMj/BP8c/nv9w/0N/5sAlgHhAfYBDAKpAUUAUf4a/Vf9bv5Y/+3/zwAsAhADdAK3AEL/zv67/jb+kv3r/ZT/bQE5AgkCxAGuARYBef+T/cP8hP34/hcA
yACEAUwCdQKLAf7/x/5m/oP+jv6M/vn+CQBFAf8B5AFCAaYAJwBt/2z+t/31/SL/cwAZAR8BOAGYAZIBmQAm/03+gf4S/yj///6F/+MABQLmAdoAFgARAAkA
Of8f/u397f4cAIcAeQDcAL8BIgI+AZr/d/5Q/o/+ov7O/qX/DAEfAh8CRgFpAPn/pv8O/1P+Bv6L/p//mwAmAXYB0wEBAmwB7P83/lz9uf2q/nD/EwASAU8C
0wLzAUUAEP/N/sX+Rv7K/WD+GQCyARcCnwFVAWMB5QBd/7H9O/0r/mX/+/9IABUBMQKJApAB///u/qD+gv4x/iP+/P6IAM4BIAKnAfsAcQDn/x//Tv4F/pD+
i/9RAKEAyQAyAbUBoAGVAC7/YP5n/qz+vP76/v//hQFmAuYBpwDh/9T/q//g/hn+VP5+/38AngBuAOAAwwHxAdUAPP9f/nn+vv6u/tL+1P9cAUkC/wEDAUYA
+P+H/6v+8v0Q/gv/NwD0AD8BegG3AYsBpABH/zL+8f1l/gH/df/+//AAAQJiAqwBZwBw/wL/mv7r/Zn9gf5kAO8BNwKnAToBEgFpAOv+k/2R/bz+y/8JABgA
2AADAmACZwH2/yn/9/6j/gj+7f3+/sMABQIhApMBCgGYAN3/1P4E/v/9v/60/1UApAD8AHkBuAFJASsA+/5q/oj+wP7Q/ij/LwCAASwCsgGtABgA//+Q/4P+
uf0h/oD/qADpANcAQgHYAYQBCgCI/iT+uf4w/w//FP8BAFsB+wGAAbIAWQBDAKn/c/6W/e/9Ov98ACQBaAGpAcUBPAHy/5X+/f1P/vj+b/+3/zAADQHZAdwB
DQEbAI//Qv/C/hP+8f36/qwAyQHMAVIBHwELAVQA5f7G/ez9A//d/wEAKgALARsCLwICAZz/Bv8Y/+7+Y/5S/lT/0QCkAXYB/wDsAPQAXgAk/xv++v2f/mX/
7/92ADwB9wH9ARMBvP+8/nP+of7J/t7+UP9LAFABrAFEAbIAfQBdAKT/Xf6E/fL9Sf9qAN4AKwHEASkCdgG6/zn++f2U/gD//v5K/20AwwEqAngBmQA6AP7/
Pv8d/pL9Rv6z/80AOAFjAaQBsQEHAbX/e/4O/mb+8f5V/8z/ogCiASsCyQGwAKH/FP/W/ov+Uv6t/s3/FAGkAVIB1wDJANMANwD4/gr+M/4X/8D/5v9AAEUB
PQIHAp0ALP+6/vv++v6Z/rv+1P8hAY0BBAGCAKsA6ABaACL/Pf5R/v3+gv/J/1UARQECAt0B2QCm/+/+uf6r/p7+y/54/4wAcwGsAUgByAB5ABoARv84/sT9
bf6v/5IA0gAJAZsB/gFaAc//gf5K/rP+0f6n/h7/lwAoAowCpgGIAP7/ov/I/r/9n/3N/mcAQwE9ARwBXwGCAc4AeP9z/kj+pP7y/iD/sf/aAAACUAKaAWYA
Zv/d/ov+SP5f/h7/VABWAY8BGAGhAI0AcwDK/8P+MP6S/mz/7////00AMQHxAZEBOwAc//L+Pv8i/6n+wv7c/x4BbwHhAHcAqgDNABkA3/43/qL+fP/k/+T/
LwD9AKIBcQGRAMf/fP9g/wH/gf55/kP/fgBsAa4BfAEsAcEA/f/f/vT97P3U/vf/ngDMAA4BkQHBAQ0Bwf/H/p3+zP6r/nj+F/+tAC8CgAKmAZ4ADwCP/4/+
iP2R/er+igBTAUUBOAGEAYIBiwAL/xz+OP7I/h3/UP/4/yUBEgL5AQUBAgBz/yj/wv5W/mf+Pf9qADcBWgEmAfwA1ABNAEr/Uv4p/uT+0P9GAGMApQAsAWQB
xwC2/y7/df/L/3r/2v7c/sv/1gAYAbsAnADxAO4A+f+s/i/+1P69/woA6P8mAO4AcwEUATMArv+9/8L/Ov+C/nb+VP92AB4BOAEvATQB8wAUANn+Bf4a/tv+
pf8iAI0AMAHTAdEB5ACR/67+gP6S/oX+pf6G/wQBIwIXAi8BZgAYALb/wv7A/b796v5IAOkA/gBSAfIB7QGhAMb+uP3t/aP+FP93/2sAvwFxAtsBiQCU/1X/
Ov/M/l/+mf6P/50AIgElARkBJgHuACAA9/4m/jj+AP/U/0cAiwD1AGEBSgF2AHT/Dv9c/6b/Zf8G/1L/SAALAfMAYgA4AJYAqADh/+H+qv5T//f/5/+W/+j/
4QCHASoBQQC6/7z/pv8N/33+vf7R/9cAHQHcALwA3QDJAB8AKv+W/q7+GP9k/6D/LQAdAfQBAwIfAdz/7f6F/lr+Rf6e/rf/MwEhAvEBFQFlABsAp/+z/tn9
9v0P/zgAtwDbAFAB8wHUAYMAzv7r/SD+qv7v/k7/VQC2AWYC1AGaALf/ZP8T/3X+Df6G/sj/+wBsAUQBDgHzAJYAs/+w/kT+r/5//woAMABYANEAUAE8AX0A
ov9C/1v/XP8N/+7+kP+vAFwBGAFdAAkAOgA8AKT///4W/9H/QADn/2f/qv+mAFMBCQFEAOb//v/O/w3/a/65/tn/ywDpAJ4AogDyAOQAHwAd/6D+0/4x/1X/
eP8NABAB1QG9Ad4A2P81/+X+k/5E/nX+fP/hAMkBygFHAeYAngDb/4z+hv2u/ej+MgDVAB4BogEiAr8BQwCd/vj9Xv7f/vr+Lv8jAIoBSQLTAcoAFwDF/zb/
Q/6m/TL+tf8YAaIBhAFOAR0BiABq/1v+Hv7H/qr/JgA7AGsA6gBGAQIBMQBw/0D/Zv9b/xL/FP/D/70ALgHCAB0A+/86ADAAlf/8/ib/3f87AOL/fv/S/60A
FwGVANH/tP8YACQAef/G/uv+wP9XAEoAJACNAEMBWgFyAEH/qv7C/gH/G/9Z/ysASAHkAZYBtQDs/4T/O//G/ln+ff5c/4oAWQGKAXUBYQEMARMAlv57/ZT9
rv7j/6IALQHZAVMC2AFKAK/+Dv5S/q7+vf4M/y8AqgFbAtEBxwAWALf/EP8L/o/9Tf7V/xMBbAFKAUoBQAGiAGn/Uv4T/qT+V/++/xgAuABtAacBCwH7/yz/
8/4U/yr/Nv+P/0oA/AARAYcA/P/3/0EANACg/xz/Pv/T/yEA5v+0/yIA3AD5AEMAhv+F/xEAOQCk/xf/Rf/v/0IA+//W/2kAOwFWAXEAXf/x/hv/Mf8G/yX/
+P8aAbABXgGoACkA6f96/7z+K/5a/lP/eQAvAWwBeQFxAQYB+P+e/sb97/3P/q3/OgDIAJcBNQLwAbIAQf98/l7+T/41/qf+DADLAawCNAIbATsApv/W/tH9
fP1q/goANAFkATcBTQFlAdAAhP9b/h3+m/4h/2//5//VAM4B+gEpAfb/G//V/tD+yP74/pv/iQAzAScBlAATAPf//v++/zf/9f5e/wsAWwAnAO3/LgCeAI0A
7v9w/6n/QgBaAL//L/9W//X/PgD6/9n/WAAEAQcBNQBi/0L/kv+b/zb/Cf+h/54AMgEYAcIAnwB+ANr/w/75/R/+Hv9BAAEBZgGnAasBGgHo/5/+9P0p/tL+
bv/s/5gAggEnAu4B4ACo/+P+gf4q/vL9b/7i/5kBfQI0AloBpQAEAAf/2f1j/Sz+q//OAC8BXQG9AeEBIQGX/0n++f1s/vL+V//9/w0B8wH3ARQB//9W/x7/
8P64/sz+aP9WAAcBJwHiAJUAYQALAGv/x/6m/j//FwCNAHcAQwBUAG8AKgCW/1D/uv9YAGEAxf9A/2b/8f8lAOP/z/9KAN8AzAAGAGP/bv/J/73/OP/7/oT/
bQDwANQAngCsAKoAEAD5/iv+Rv4a//j/gQDkAFwBsAFhAVsAGf9N/jf+hP7n/m3/VACGAVkCMQIgAdT/9P5//iD+8f1v/sb/VAEiAuoBTwHiAHcAj/9D/oH9
6v0c/ykAwABIAf8BVwKUAd7/Uf7K/SL+qv4h/+j/DQEFAgoCIQEOAHf/Qf8D/6H+k/4r/yoA7wAiAfUAxACaACwAaP+x/pP+Lf/7/2sAaABaAIcAqQBVALT/
U/+W/xMAJAC//3r/xv9NAFYA3P+S/+n/jgC2AEAA0f/o/x4A1v8X/7z+S/9YAPkA6gCwALgAugAnAB//Z/6N/kb/3f8YAF4A+ACZAZ4B0gC3/+n+if5h/l7+
xP7W/0wBVAJaAnoBVABo/6/+B/6u/R/+bv/vAMsB0QGPAVoB7QDb/2L+df2z/bv+t/9rACwBHQKYAuABNwCt/g/+Mv5t/qr+ZP+1APQBQQKPAZwA9/9+/9z+
Kf4P/uv+NgAlAWgBOQEGAbkAGQAz/43+pv5N//3/QAA9AFwArwDSAHoAzP9i/3r/u/+0/4D/l/8wAMMApQDy/2n/jv8SAD8AAQDw/0cAlAAuADz/sv4a//3/
fwB2AHgA0gAKAZQAh//E/sr+PP9//4r/4f+2AI8BtAETASYAdP/7/o3+P/52/mr/wADCAf4BlQHuAD4AeP+D/sD9yP2t/gAAEAGWAdoB9wGTAV0ArP58/XP9
TP5D/w4A6QDpAYsCCQKbADf/i/56/mD+P/6q/ur/YAEWAtwBOQGyABYAEf/x/Yb9O/6f/8kAUgF1AXkBNQFxAFj/h/5y/vH+jv/v/ywAjQD4ABUBtAD3/2X/
Qv9m/3P/bP+g/zMAvgDAACkAn/+k//n/EQDH/57/+P9tAF4Auf9A/3L//P8pAOf/2P9aAPgA6QAhAFj/G/83/y3/Ef9j/2MAcwHJAT0BVACi/y//u/5Y/m3+
Mv9WADkBhQFcAR0BxgAiACD/HP69/TX+Pf9KABIBwQE3AhICAwFX//D9gP3w/Zr+Uv9FAIEBcAJiAk0B+P8f/67+NP7L/RH+VP/0APMB/QGSARwBjgB+/zb+
lP0M/i3/LwC3ABMBgAGyATMBFAAA/3/+j/7a/iv/sP+AAFYBoQEqAUAAcv8k/yX/L/9G/5n/NgC7ALAAKADB/9H/IQAkALr/bf+p/xwAMgDS/4f/x/8tACwA
sv92//L/sgDrAGUAxP+B/3//Qf/g/vn+3/8FAY4BRAGpADcA3f9C/4j+Nf6x/rf/nQAcAVcBgAFuAc4Amv9i/sX9A/7O/rH/hQBbARMCOgJ+ARwA0/4x/ib+
Sf6N/kj/ngADAowCDgILASAAUf9Z/nb9ZP2N/lQAngH4AcwBkAEaARMAtv7N/fH9yv6M//7/gwBMAfIBzwHZAKr/5v6e/oH+kP4K/xMANwHNAYkBwQABAIf/
Pv/1/t3+Lv/q/5YAygCKAEEAPABDAAAAcf8n/3T/EABaACQA3v/u/y0ADgCY/2D/0f+OANAAYgDU/7f/z/+v/zj/BP+O/2UA4QDCAIsAlQChADEAP/9y/mD+
+f6z/1kA8ACQAe4BhwFbAPb+HP4D/nT+FP/K/7kAqQEqAtsB4QDN/xL/nP42/v/9bv6l/y0BLAJCAsABEQE6AAn/xP0w/dP9Rv+dAFoBtwH7AfgBJAGh/0b+
x/0f/qr+Mf/2/xwBKQJXAnYBMgBA/77+bv5G/pP+gv+tAHYBegEPAaMATgDU/yj/mP6U/ij/7f+AAL0A1ADsAMUALwBY/9b+Cv+2/zkAQgApAD8AYgAvAKf/
Wv+r/1UAoABMANv/0/8WAAoAkf8y/23/DQBuAF8ASACOAOsAuQDZ/+3+m/7o/l//uP8zAPkArAG5AfIA1f///qr+kf6R/tv+qv/XAM0BEAKWAdAA+/8s/07+
qv3H/dr+YwCWAQQC5QGRAf4A7/+W/qT9rf2G/nv/NgDXAK0BVwIeAuMAU/9P/v79/v0w/uj+UADVAYQCEwICAQsAYv/G/ij+CP63/uX/4wBDATwBLwEUAZkA
qf+z/k3+nf5S//L/YwDSADoBSgG9AND/GP8A/1j/pv+7/9j/OACsALYAPAC4/6j/7f8LAND/mP/Y/10AfAD//2H/Tf+v/wIA/v///2kA7gDkACIAOf/b/hT/
Yf97/6X/NgD+AGIBDQFgANr/kP87/7L+Zf7A/sD/7ACmAcQBfgH4AC4AFf8L/qP9N/5p/5QASwGhAdMBuQEDAb3/ev7w/Sb+qf4m/9r/AgEuAo8CzwF0AFT/
pv4q/tD9A/4f/7gA4wETAp8BFwGVAMn/q/7O/df9vv7W/5sAHAGOAc4BbwFaABf/W/5g/tf+W//Z/20ADQFqAS0BewDS/4T/ef9b/yH/Lf+0/3cA7QDVAHUA
MgAUANj/YP8d/3T/NQCpAHQA7P+x/9r/+P/J/6b/+P+VANYAaAC6/2v/l/+3/3//S/+Y/1QA6QDvAJ0AZQBEAOT/Lf+B/nb+J/8UAMsAJwFRAVQB+wAhAAr/
Rf41/rf+Xf/5/6QAbQEGAu0B/ACy/7L+Of4l/kn+2f4LAH8BYgIzAksBWACo//n+MP7I/T/+bv+cAEUBewGeAaoBHQHa/3b+vf3u/ab+bf85AC0BCAIsAl4B
FgAE/4r+hP6c/uL+hf9xADgBcQEZAZAAJADD/0P/v/6L/v7+2v+PANAAtQCXAIEANACa/xH/EP+T/wwAFgDl//L/SwB8AC4Arv+W/+r/PAAdAM//1P8dADwA
0/9F/zn/wv9mAKQAkACNAJoAWwCm/+L+pv4T/7//OAB0ALYADAEiAcAA+P8+/+D+1P7f/gT/gP9qAHIB9gGrAc8A2f8c/3/+Cv4P/tj+MgBlAdsBqQFAAdEA
HwAJ/wX+uf1X/ln/MADOAHkBCwL/AQYBjP9r/hP+Of6H/gv/+P8pAfsB8gE7AV0AvP8n/4b+Gv5M/jj/XwA1AYEBbQEpAZ8Axf/U/k/+e/40//n/bgCiAM8A
+ADSAEgAo/9J/1r/hv98/3H/w/9rAOwA2wBSAOf/2P/f/7f/fP+k/y4AjwBXAMr/gP+5/yAAOAAdADYAfgCdADwAkv8y/07/m/+7/7//+v+KAAsBDgGVAPr/
i/87/+7+tv7n/qD/mQBSAXABGgGfACEAiv/P/jr+Uf4L//b/rAAYAXABqwFpAWwAFf8a/u79Yv4E/7v/rwDDAVAC4gG4AJf/9v6p/mb+Uf7Q/uX/CAGcAZkB
VwEEAXAAbP9P/s79Lv4n/yUA3QBfAbkBmwHhAMf/zP5x/qT+DP95/+7/hwAgAWEBEAFeAMj/eP9E/wz/9f5N/xQAygD0AKYASwAyACcA2v9w/0//rv8eAC8A
7//e/yoAdgBgAPT/s//l/zgAPQD3/8n/5/8GANH/cv9k/+L/jgDjAMUAcgArAN3/av/p/sf+Nf/x/5YA0gDOAMsAugBrAMT/CP+l/r/+IP+P/wQArQBuAcgB
YgFZAD//nP5o/mv+ov5Q/3sAiQHmAXkBxgA2ALD/6/4h/uz9lv63/6cAMgF5AaoBfAGaAE//Sv4M/nb+DP+X/0QAHAG+Ab0BEQElAG7/7v6U/mr+ov5n/38A
ZwGsAVsBygAyAJL/6f58/pr+Tv8mAKcAtwCiALIAuwBfALr/NP8s/3X/mf+V/8H/UADkAOkAXwDK/57/wf/G/5P/i//l/00ATgDh/5T/uf8jAF4APgAPABoA
NQAMAJ//R/9V/6j/9P8SACkAbwDDANsAewDT/0X/Cv8P/yz/Yv/j/6QARAFcAd8ANAC6/2r/Cv+h/pT+Lv8pAPAANgE8ATsBBAE7AAD/EP79/ar+hv8zANYA
hwHqAYwBewBh/77+nv6t/sD+Gv/t//AAkAGVAScBoAAMAE3/gf4M/lT+OP9IAAsBYAFmATABrADa//b+bP6G/hH/n/8BAGoA7QBQAS8BeQCp/zT/IP8g/xT/
RP/l/6kABQHEAEUAFgAdAPn/hv8q/1L/y/8gABcAAwA6AJQAmAAkAKv/l//g/w0A9P/K/9H/+P8CANj/t//r/2gAvgCnADsAyP+P/3X/VP9E/3n/AQCRANMA
rQBrAEwANQDi/0P/yP7P/lL/4P9EAJwAEAFiASUBPgAs/5n+oP7d/hr/hf9TADsBrwFeAagACgCV/xX/ev43/qv+sf+6AEwBbgFdASABdwB2/4v+MP6G/jD/
zv9ZAOwAbwGaATQBWwB0/9v+mf6b/sr+XP9PAEUBuwF3Ab0ABgCL/xz/uf6k/hT/6/+WAMcAqACpAMcAnQD7/0D/9v4j/3H/mv/K/0AA1wAWAbQADgCn/6P/
s/+S/3T/mv8EAEkAOgAAAP3/OQBgAD4A6/+4/8T/4P/R/53/jP/I/xsASABGAEEAXwCEAFoA0v9H/xP/S/+X/87/CgBxAOoAEAGxAA8An/98/1z/F//r/jT/
///JAB8BFgH6AMYAPQBO/3D+Mf60/o3/QgC9ACsBfAFXAagAsv/8/r3+x/7i/iL/uP+QAFUBoAFYAbkADQBn/8L+Tv5c/gf/DADuAFkBWQEgAccALABZ/6H+
af7K/mj/7P9XANcAUwFnAdEA5/8v//H+9/4H/y3/rf9yAAIBBQGdAEIAGgDv/4T/Df/z/lP/4P83AFIAdgCoAK4ASgCu/1D/Xf+q/9n/2P/Y//7/LgA2ABIA
//8gAFgAVAD//5P/Zv+H/7j/z//Y/wsAZQChAIIALwD+/wAA+P+l/zP/D/9t//r/XwCKALkA8QDlAFUAev/i/tb+JP9t/6j/HwDJAE0BQgG4ABkAnP8+/9b+
jf7A/nz/dgAoAVQBLQHbAGQAtv/w/nP+g/4M/7b/PgCrABIBYQFGAaQAsf/n/oz+kP7N/j//BQD2AJ0BmgH0ACIAkP8t/9r+q/7f/ov/WgDPAN4AzwDSALkA
NQBm/9H+yP4m/43/4/9QANcALQH/AFgAs/9q/2T/ZP9X/3L/0P9FAIcAeQBSAEMAPgAWAMP/cv9q/6H/5v8BAPT//f8lAFUAUAAgAAEAEAAYAOP/gP9B/2z/
0v8aACsAOABtAJUAawD7/5L/f/+S/4D/UP9Q/8b/awDWANwArgB4ACcAkv/i/of+yv5+/y0AmwDYAAcBAwGqAPv/Sf/r/uP+Bv89/5r/OADtAGUBXwHYACIA
f//9/p7+if7q/sD/rABAAVQBFwHFAFYAt//7/of+o/4z/9b/UQDCADYBbgEWAT4AXP/l/tr+/P4y/5X/QADnACoB6wB+ACwA6v+M/xn/3v4T/6D/MgCOALwA
zQDFAHIA3v9R/xz/Uf+m/+j/DAAoAFcAegBoAC4AAgAAAP//2f+U/2//l//2/z0ARAA2AEAAYABJAPz/vf+6/+r/7P+1/4X/o/8IAFcAYQBUAGAAcABCAML/
Rv8u/2X/qP/N//f/VQDCAPQAswAtALv/b/8x//L++P5l/x8AzQAWAf8AqwBNAOD/Y//w/r3+/v6Q/xcAdgDBAAsBLQHdABoAP/+y/qL+2/48/87/lgBWAZQB
KgFhALX/Uv8I/9D+0P5J/wYAqwDxAO8A5wDJAGUAqv/y/qj+4P5a/9f/UQDPAC0BMAG+AAMAbf8r/yL/Mv9W/6z/MwC1AOoAvwBoACIA4f+S/z//HP9a/9v/
PwBaAEgARwBbAFEACACs/5D/rv/G/6n/hf+v/xoAagBiACkADQAbABwA4v+i/5j/xv/k/8z/oP+5/yQAhgCiAHoARgAZANH/Z/8T/xb/hf8WAHkAnQCmAKcA
jAA3AK//PP8S/zD/Z/+f//n/fAAEAT8B5QBDAKf/Qv8E/9P+5P5j/zMA6QAsAQwBxAB4AAgAVP+m/nf+3v6K/yoAmwAHAVIBOQGPAKT//P7A/tr+E/9d/+D/
jQAPASYB1QBoAAEAkP8T/7D+q/4p//H/oAD/AA8B6gCWAAQAU//a/tb+Pv+9/w8ARAB4ALIAvwB4AAEAqP+N/4f/Zv9S/5D/GwCTAK8AdQA4AB0AAQDB/37/
ev+9/wgAEwDw/+z/HQBXAFYAHQD0//b/CADn/6n/jP+v/+j/AgD8/wIAQQCFAIkARADd/5L/c/9h/1T/d//i/2kAxgDDAHkAMQD7/8H/av8a/xH/ZP/W/zkA
fAC9AP8A+ABzAKD/8f65/uj+P/+p/0AA8QBdATsBnwDx/4j/S/8N/+L+B/+e/1gA2AAHAfwA3wCPAOX/HP+V/pv+Hf+//0oAvgAVATQB8ABKAI3/Ff/5/hH/
PP+G/wwAsAAfASABtgA1AMv/c/8g//f+Kv/C/2cAsACmAIIAeABiAA8Amf9M/1//mf/B/9D/AwBpAL4AtwBGAM//of+v/7L/pf+1//r/PwBBAAgA2//s/y8A
UwAyAPL/1P/S/77/mv+N/8H/FgBXAFwANwAjADAAMQD6/6X/a/9p/5L/u//d/yYAkwDkAMgASgC+/27/Tf84/yn/Wf/o/40A6ADbAJ4AcAAuAK3/A/+l/tn+
cP8TAIEA0wAUAR4BsgDv/zL/3v7w/iX/YP+9/1EA5AA0ARUBnwAZAJ7/Jf/C/qP+/f7K/6IAJgE6AQABoQAhAH7/7f64/v7+h/8BAFIAjwDRAAEBzgAzAJL/
Pv8m/yX/OP+I/yAAxQAOAdEAXQAAAMz/kf9A/yD/Zv/f/zYATQBTAGcAgABkAP3/lv9t/4z/tP/H/9X/BQA9AFcAPgANAAMAFwApAAwAyv+Y/5X/vv/d/+7/
EQBLAHwAdwAuAOP/zP/W/8r/l/9x/47/5P80AFgAbgCVAKsAZADF/yr/7f4e/3b/yf8nAJ4A/wADAZkAAQCZ/1//NP8L/xL/eP8gALYAAAEEAdQAegDt/z3/
r/6S/vX+nv87ALUA/wAcAfUAcwDD/x3/y/7V/hP/aP/s/5QAKAFXAf0AWQC4/0f/+f7Q/u3+dv88AMgA7QDMAKcAegAjAJD/GP/5/jn/n//u/0QAqwAHAQUB
iQDk/3T/UP9X/27/nP/w/1gAmACKAFYALAAfABYA6P+f/37/kv/G//z/FwArAFEAcQBYABEAzv++/9j/6f/M/6X/rv/m/xUAGwAdAEAAbwBnABMApf9s/4D/
m/+Y/6H/6v9dAKcApwBrADYAEADE/1L/9P4G/4b/GQCIAMAA3gDbAI4A+v9b//7+Av9F/4n/1v8/ALoAFgERAa4AHACV/yb/2f7B/v7+r/+LACYBRQH/AJAA
FwCS/wH/s/7Z/mb/+/9eAJ8A2gASAe8AWQCW/xD/6v7//iz/hP8kANgAQgEbAZQADQCv/2n/IP///jf/vP9KAJgArwCqAKQAbQDy/2//Hv8x/4D/2/8SAEYA
fgCWAHcAIADT/7b/wf/D/6D/iP+r//7/QABSAEMANQA7ACQA2v+N/4r/y/////j/zP/G//n/LAA5AC0ANABOADwA3f9j/zP/Z//C/wIAKQBZAJYAqQBtAP//
pf+I/37/Zf9X/4T/AACQAOMA4wCnAFgA9P95/wD/0/4Z/6j/RAClANEA4QDaAI4A8P9J/+D+3v4b/2z/3/94ABoBZgEbAWoAr/80//j+2v7p/lz/GgDGAAYB
7QC6AH8AKACT//v+s/7l/mv/+P9sANcAJgEhAaEA2/8x/+n+Af9G/5L/9P9pAMYA2ACWADkA8P++/4//Uf8s/2D/1P9OAI0AkAB/AGEAKwDJ/27/V/+R/97/
///+/w0ANQBYAEsAFADs//L/9v/c/6f/nf/S/wkAGQD6/+7/GABOAFcAKgAHAPv/4/+n/2P/W/+m/xsAdQCVAIUAbgBLAPv/mP9N/0r/fP+7//L/JQByAMcA
6QCtACgAmv84/wX/AP80/7j/cgATAT0B8ABuAPj/kf8l/9v+4f5X//b/dQC9AOcAAgHeAFUAj//r/rj+5v5C/73/UwDrAEkBKAGaAPP/dv8y/wL//v43/7r/
XgDcAAoB6QCjAEIAwP85/+D+8P5o/wEAdACsALcAswCGACQAsv9o/2P/hv+i/7L/5/9EAKEAuQB4ACIA2v+x/4b/Yf94/9b/QQBmAD8ADAACABcAEgDz/97/
6f8BAOT/rP+W/8H/DAA/AD0AKwAsADEAHwDr/7n/oP+q/7D/sP/B//v/WwCqAKwAYQAGALr/ff9I/y7/Xf/N/1kArQC2AKAAhQBRAOX/Wf/w/u/+S/+6/yQA
lgACATQB7AAxAHX/Bv/z/gb/O/+k/0EA1gAVAfcAmwBAAN//Zv/u/rP+9P6S/0UAzQAbASsB9QBpAKD/7/6q/t3+Vf/X/00AswD2AP8AswAvAKX/VP8w/yD/
Mv+D/xQAqwAEAeIAigAsANL/ev8j/xb/b//x/1EAawBsAHQAfABRAOz/kv9+/5r/sv/C/+f/JgBsAHMANQDz/9v/6f/4/+7/2v/g/+n/6P/N/8D/5P8uAGUA
YQAvAAEA6v/U/7P/l/+W/8D/9/8ZACkAQwB0AJEAagD1/3v/N/83/17/m//+/4YA9wADAaAAFACm/2T/NP8R/yf/k/8vAKcA2wDbAMIAgwD+/1D/yP60/hD/
m/8qAKUACwEzAfQAXQCp/yf/7/7w/h3/ef8HAKYAIAE2AegAXwDJ/0f/2/63/vL+lf9ZAN0ABwHjAJ4APgDO/07/Af8N/17/vv8MAFYArADtANgAZADK/1//
O/83/1b/of8hAJ4AywCaADsA9//Z/7//ov+R/63/6P8PABQAEQAoAEMASQAaANz/wv/K/+P/7P/k/+X/8P/9//r/8P8BACkAUwBUABoA0v+k/53/n/+m/73/
/P9YAIkAgABYADYAFQDS/2//If8w/4//CQBwALgA3wDdAIYA3f83/+n+AP9U/6v/CQB9AOcACQHOAFsA5v9//yr/5f7f/j//9f+xACwBRAH/AIQA5P8z/7f+
of79/qT/TgDBAPoACgHjAHkA2P86/+f+6P4k/37/+v+XABgBPgHpAEcArP9I/xL///4n/6L/QwC1ANEArAB8AE4A/v+J/zD/Jv9m/8v/GgBVAIwApQCHACIA
tv99/4f/tP/T/+P/9/8XACUAHwALAAEAEgAgAAwA3P+3/7v/3//1//D/5v/v/wsAGwAYABoAMQBJAC4A2P93/0//c/+1//r/QwCPAMUAsQBMAMb/dP9X/1f/
Xv+H/+f/awDRAOkAvAByABIAlf8T/8T+4/5x/yAAswACARsB8gCKAO7/RP/Y/s7+FP9+//v/fgD/AE0BKgGYANr/L//L/rL+3v5g/yEA5QBRAT0ByQBBAMX/
Wv/9/tP+E/+f/zIAmgDYAPwA9QCdAPH/Pv/d/uj+Ov+r/yMAnwD5AP0AmwAQAKP/bf9n/2v/gf+4/xUAZACDAHEATAAyAAIAwv+J/3P/o//w/ycAMwAkABQA
EwAGAOr/1//w/xQAHQD3/8P/tP/O/+//7P/v/xAAOQBhAFAAGgD6/+b/vP96/07/bf/d/10AqgDFALAAfgAVAIX/D//2/j//tf8lAHcAuADmANcAfwD2/3n/
IP8C/xD/Tf/W/4sAJQFiAScBjgDf/0D/z/6m/t3+cP9BAOwANwEqAeUAgADu/0L/vv6h/vX+kP8rALEAIAFTARkBcACd///+yP7n/i3/mv8uAMQAFwECAZ4A
KgDC/2L/DP/l/hv/pP9FALcA3wDTAJMALQCt/zv/Hf9Q/7H/EQBEAFgAYQBfAD8AAwDQ/7r/vf/D/7r/vv/o/yMATAA1AAYA4//l//H/7f/v//7/HgAeAN//
mf+H/7v/BAA2AE8AXABpAEwA+P+T/1j/ZP+Q/7b/5P8vAJAAyAC1AFsA5/9//y7/A/8S/3D/DQCqAAkBBgG6AFEA1v9Z//j+1f4R/5f/MQCuAAEBLAESAaIA
4f8S/6D+o/4L/6D/SAD0AGkBbAHrACUAc/8K/+D+5v4b/57/UwDlACQBEAHHAF4AzP8n/7D+qv4g/9P/dQDjAB4BDAGwABcAcv8K/wL/Qf+X/+n/QwCYAMsA
vABkAPP/m/9s/1H/V/+L/+X/TACJAHYANgD0/9r/yf+z/6v/w//w/w8ABQDr/+j/BQAdAA4A6//o/wsAJAAcAP3/4P/a/8T/pP+R/8T/LwCRALAAhwA6AOL/
kv9J/yL/UP/G/0UAmACzAKgAhABFAOf/b/8N//v+Mf+X/w4AigAAATUBBAFhAJX/8/6r/sX+HP+n/1gA/gBcATQBswAWAI//Gv++/qf+//68/4gAFQFFAS4B
0gA5AG//wv6K/tD+Z/8IAIcA7AAnARABqgACAG//Ff/4/gv/Sv/N/3MAAgEwAe4AbgDf/2f/Hf8I/z7/uf9HAKcAsQCEAFIAJQDx/7T/hP+A/67/4v8FABwA
QABpAGIAJQDP/5//s//h//r/BQAVACIAEwDf/6j/qf/o/zQAUwBEADEAFwD3/7j/ff9u/5z/5P8bAEkAbwCUAJAASwDQ/1z/H/8l/2H/wf87ALgACQH7AJQA
/P97/yn/A/8M/z7/vf9hAOoAGwEFAbAAMgCa/+7+fv6R/i7/AQC6ADMBVgEtAaoA3P8U/6P+sP4M/4T/BwCSAA8BSQEUAYgA2f9I/97+rP7I/k//GwDgAEsB
PgHZAEgAtf8p/9T+1v46/83/VgCuANAA0QCqAE8Ax/9N/xr/OP+I/+T/OgCFALsAqQBOAN3/lf+N/6n/vf/P//b/KgBHADoAEQD5/wAAAwDn/8//2f8CAC0A
LQACANj/w/+5/7n/z/8RAGQAlgCBACQAtv9s/0z/Vf+H/+L/TwCsAMkAnABIAO//oP9U/xj/Ef9V/93/cgDVAAMB9ACbAAwAUf+3/pH+5P5//yYAtgAcAUUB
DwF5ALT/Ff/F/rz+9P5r/x8A6QBwAXgBCwFbAJ////6X/o3+/v7D/4wAFQE+ARoBwQA6AJ3/Cv/C/tP+Nv/D/1QA1wAmASoBxQAPAFf/4P7O/g//gv8MAI0A
5wDsAJUAGwC3/4H/cf9j/3D/rf8EAFMAbwBhAEQAIgDu/6b/bf98/8L/DwA5ADEAFwACAOP/vv+v/8j/BgA8AEYAIAD4/9b/wP+o/5P/q//j/y0AZwB7AHIA
UwAaALX/Tf8W/zH/m/8oAJwA4QD1AMQAUwC5/yz/6P4C/1T/vf8uAKkADgEsAeYATQCk/xn/v/6m/uj+lP97AD4BigFTAcQADwBV/7n+dv6r/kv/EQCxABIB
NAEgAbgADABP/7/+lf7M/k3/9P+oADYBawEmAXkAsv8W/8r+1P4Z/53/PADIABcB/gCmADcAx/9n/xv/A/9M/9f/YgC4AMkAqwBpABAAof9P/1P/mv/1/ysA
OQBCAEgAPAASAN7/yP/V/+f/7P/r/wEAJwA5ABcA1/+r/6n/zf/+/zIAYwB9AGYACQCS/z7/M/9x/9L/LQCBALoAvgCAAAwAjP84/yH/Mf9e/7b/OADGABQB
/gCTAAAAb//2/q3+uf5A/wsAyAA2ATUB9ACAAN//Mf+s/pH+5v5//ywAwwA1AWYBKAF8AJn/2/6D/pj+B/+q/2sAEQFoAUgBwQATAHb/Ef/Y/t/+LP+//20A
9QAvARQBswAuAIv/8P6p/tr+cv8kAKkA6wDuALcASAC9/0//Lf9X/6D/5f8XAE8AggCLAFsACADK/6j/ov+e/7P/7/81AGEATQAOANn/yv/O/97/9P8aAEMA
SQAjANv/p/+Y/6n/w//h/xUAVwCNAJEAVwD7/57/Wf8w/zL/dv/6/5sABAEJAbMALgCt/zT/5f7g/jP/0P9qANcA/QDxAMYAVgCv/wr/qf62/hv/s/9eAAkB
eQFyAeUAAAAq/6b+iv7F/kz/CgDQAFUBZgEKAXgA2/9L/9b+n/7O/mP/KgDWADsBRwECAXgAwv8O/6z+t/4s/8//WQDCAP0A/wC0ACkAlv8s/xL/MP9z/9L/
SgC+APcAwwBLANX/hf9l/2D/hP/X/z0AeQBsADYAAgDn/9z/zf+//8P/7f8RABUADgD9//n/7P/D/6D/pv/i/zQAZQBoAEEA//+u/1//Mv9G/6f/NACjAMgA
rABmAA0Aof80//v+D/93//r/ZAC8APEA8wCkAAQAS//L/rX+8/5s/xAAtQA9AV4BBQFVAJ7/EP/B/rH+6v6A/0MA9gBZAVUB8gBRAJr/2/5o/nT+Av/f/6sA
NQFiATMBsQDy/zf/vv6v/v3+fP8HAIUA+QA1AQoBjwDl/1P/+/7d/gr/fP8jAM4AJwELAZcAFACh/1L/Kf8//5H/CwBqAIcAegBZADsACQDE/4v/ff+v/+//
GQA1AEQAPwAeAOH/qv+i/8z/DAA7AEYAOgAjAPf/v/+T/4r/sP/4/zYAWwBsAG0AWQATAKr/Sf8l/0n/nf8KAH8A4gAMAc8AOgCJ/wL/3f4A/1r/2f9zAPgA
LQH5AHkA8/98/w//yv7L/jP/6/+hACgBVAElAasA7P8f/4b+bf7W/ov/UwD0AEsBTgHzAE0Aif/x/qn+v/4g/67/VQDvAE4BPAHMABgAbf/5/sX+4/5J//D/
mgADAQgBwQBgAPL/hv8p/wL/MP+c/xgAdgCpALcAmwBBAL3/UP8u/2H/uP8KAEsAagBuAEMA+f+4/5//vP/s/w0AGAAjACgAHQAEAN//xf/K/9r/9f8RADgA
YwB0AE4A+f+Y/1z/Vf+G/9P/OwCiAOEA0QBkANz/Z/8q/xz/N/+L/xUArAACAQgBvABKAM7/Qv/X/rn+DP+0/3QA/wA6AS8BzwAsAG3/2P6f/tX+WP/w/4UA
CgFSAT8BxQAAAEL/uv6M/r7+Rv8LAN0AbgF8ARABVQCU///+sP62/hP/u/9uAO0AEwH1AKwAOwC0/yr/2f7r/kv/2v9cAMYA/QDwAIsA8P9d/xL/IP9p/8D/
IAB2AKgAoQBcAAAAvf+i/5T/nv+5//D/OwBmAFwAJgDv/8f/sv+q/8H/+v82AFsASQAFAL7/mf+K/5f/u//w/zkAbgB5AFAABwDJ/5P/Wf85/0r/p/8rAKEA
2gDPAIsAFgB+/+z+r/7s/oL/LgC8AAEBDgHbAFsArv8Y/9H+4f4n/53/JQC9ADIBRgHxAEUAjf/2/qP+o/4F/7z/igAsAV4BIAGfAPn/V//c/qH+y/5T/wgA
qQAOASYB/ACJAOL/Mf+9/rn+G/+s/zsAtAD6APwArAAYAJH/Pf8u/0b/d//F/ywAkADCAKgAXQABAK3/aP8+/1P/sv8oAIMAlQBwACcA4P+s/4j/lP/M/xsA
TwBRAC0AAwDj/9D/vf+z/87/BgA7AFkAWQBAABoA4f+d/1n/UP+V/wMAcACzAL0AmABEAMj/SP8B/xf/cf/l/1YArQDuAPEApgAYAHn/B//W/vj+Vf/j/5oA
KwFVAQsBaQC4/yj/0f6//gf/mf9RAOEAKQEdAdIAXADL/zT/w/60/gr/rP9eAPUASQFKAeQALgBd/87+rf72/n//EACcAP0AHAHgAF8A1f9q/zL/Hv80/4f/
BgCPAOAA4ACeADkAzf9n/yf/Lv+C//3/YgCNAIQAYgAtAPD/rP+G/5P/xf/8/yIAOABHAEcAJQDr/7H/nf+8//7/MwBUAF8ATQAYAMr/iP94/6n/+v9BAGYA
cQBuAE8ABwCx/27/Xf96/6v/6P89AJkA2gDKAGAA0v9T//z+6v4b/5b/RwDlAC4BAgGNAPn/c/8O/9X+7v5V//D/hgDpAAwB+AClABIAZP/Z/qL+2v5r/xQA
tAAiAUABAQFnAKj/EP/H/tb+J/+i/zcAxwAkAR4BwAArAJ7/Jv/c/t3+OP/e/4sA+QAGAcgAXQDq/3v/Lf8h/2L/zv8lAF8AggCRAIQASwDo/47/Xv9q/5P/
1P8iAGsAlgB6ACwAy/+S/47/sv/q/xgAPQBOAD4ABQDE/63/vP/d//7/FwAqAEYATQAsAO7/sf+L/4P/kv+4/wEAXwCrAKwAZQD2/5X/Tf8r/zn/fv/4/3kA
wwDFAJgASQDh/2v/A//c/g//i/8lAKkA+QAMAdAAPACA/+v+p/7S/kf/2v9xAN8AFgH2AIYA8P9m/wr/5v7x/j7/y/90AAABNQECAYIA5v9M/9T+sf70/pL/
RgDOAAEB7QChADIAsv89/wb/Iv94/9X/LwCAAL4AyQCKABMAnf9W/0X/Y/+i//n/XACYAJYAWwAKANH/rP+f/6P/uf/v/yYASgBNADAAEQDw/8z/t/+2/93/
HgBVAFsAMAD2/8j/pf+b/7D/8P9HAIEAiABPAAkA0/+q/4X/eP+U/9v/LwBqAIkAkgB+AEMA0f9a/xH/Gf9s/+b/ZQDMAAIB5wB2ANf/Sv/+/gP/Qv+s/yMA
ngD2AP8AvgBHAMT/Vf8F/+/+KP+i/0gA1wAdAQUBqQArAJ7/H//c/vj+Yv/v/2wAwwDqAOIAlwAWAIH/DP/w/iD/e//4/3sA3QD3ALgANACy/1z/N/9I/3r/
zv8qAHEAiABxAEIAFADj/6j/eP9u/5L/1/8jAFUAZQBXAC8A7f+p/4X/mv/S/xEAMAAvABkA/f/e/8L/s//G//b/IAAtACAAEwADAOz/wv+d/5T/vf/7/zIA
VgBxAHMASgDy/43/Uv9T/4j/z/8jAGwAoQCpAHQAEACs/2f/Pf87/2D/uf85AK4A7ADVAH8AAgB6/xD/4f4F/3v/GQCdAOUA4ACkAEUAz/9a/wv/Af87/53/
BQBuAMQA7QDMAGIAxP88//X++f44/6j/OQC7APwA4QB2APf/lv9R/yv/NP94/+X/UgCQAJ4AjQBZAAQAqv9Z/z3/af+5/xAATwBvAHYAVgAaANX/ov+X/7D/
z//q/wYAHwA1ADcAFwDu/9T/x//N/9n/8f8VAC4ALAD5/7//nf+l/83//v8sAE4AXgBEAP3/rP+D/4f/pv/R//v/MABgAHgAZQAqAO3/sP9+/1n/Wv+V/wIA
dQC6AMIAjAA3AMP/U/8M/w//Y//c/04AnQDBALgAggAaAJ7/O/8J/yP/av/d/04AtQDyAN0AeQDw/3T/K/8b/zf/h//4/3EAwwDOAKEAUAD5/5n/Qv8W/zH/
k/8PAHMAsAC8AI8ANgDC/1r/Lf9N/5r/6v8qAFoAcQBpADsA+//L/6//n/+W/6D/wf/+/z4AXABOACYA+P/U/7b/o/+3/+n/GAAzACYABwDp/+b/8P/1////
EAAoACgAEQDo/9f/1f/d/+D/6v8KADkAXgBaADkAAwDU/6f/g/97/6n/BABVAIAAfgBiADIA8v+k/2//Xf94/7T//f9EAIIArgCqAGAA6f9z/yn/H/9H/6T/
HgCUANwA1wCCAAoApP9d/zr/PP9q/8D/KwCDAKoAogB9ADkA2f9s/x3/GP9i/8//PACNAL4AuQB5AAkAk/9P/0f/ZP+c/9v/KQB2AJsAiABHAP3/u/+E/2P/
af+b//X/RQBwAGcASAAkAPf/zf+n/6L/tf/W//P/BwAYADIAPwAwAAYA1//B/8T/1v/j//v/EQAZAA4A7P/P/9H/9v8cACsAGwAIAOz/y/+r/6P/w//6/ykA
OwA4ACwAIgAMAN//s/+e/6T/uv/Z/wwASwB7AIgAXwAOALj/ff9l/2z/m//i/zsAhACZAIEARgAAALf/d/9H/0f/gv/n/0oAjgCoAJQAUwDz/4P/M/8p/2H/
sv8CAEcAfACUAIMAPgDm/5z/bf9W/1b/g//Y/0UAmACqAIcAOwDm/5L/Vv9J/3L/yP8cAFEAYQBbAEQAJADu/7v/nP+T/6P/vf/m/xQARABhAFgAKwDs/8H/
sf+z/77/2f/7/yAALAAcAAkAAwAFAP//9P/i/+L/6v/x//H/7f/5/woAFgARAA0AEwAcABoA+v/P/7j/vv/O/+L/CwA5AFYAWgA0APn/zv+1/63/r/+8/9b/
BAAxAEkAUgBFACYA+v+2/3T/Wf9z/7z/DwBVAIEAhwBjABsAwP9y/1r/a/+a/83/BQBAAG4AgABYABYA2v+h/3T/W/9v/67/DQBlAIcAgwBlACcA4v+Y/2P/
Yv+U/9b/EwBHAHIAhgBtACkA1v+S/3P/df+X/8v/DABLAGwAYQAyAAQA3f/A/67/pv+t/8b/9v8dADIAPABDADYACADU/6n/pf+6/9z//f8YACgALAAnAAUA
7f/s//z////q/9n/1P/h//T///8SACkAOwA7ABoA9P/Z/9b/1f/P/9L/5P8IACgAOwA8ADMAIwAAANX/pv+T/6f/z//9/x0APgBRAE4AMgD7/8f/oP+J/4v/
nP/O/xcAWwB9AHEAPAD5/7b/fP9d/2r/pf/x/zcAXgBnAF8ARwASAMn/i/9s/3f/lP/H/wsAVgCRAJEAYAAEAKz/ef9e/2z/nP/n/zkAbwB3AFoANAAFANT/
pf+C/4L/pP/f/xkARgBjAGoATwAVAND/nf+M/57/vv/h/woANABLAEYAKgAFAOn/1P/C/7H/sf/S//z/IwArACMAHgANAP3/4//U/9X/4//o/9//2f/k/wAA
GQAiAB8AFgACAOn/yP+0/7z/2f/w////BQALABcAIgAdAAcA8f/e/8L/qf+d/7L/5/8qAFUAXgBCABUA5v+x/4r/e/+a/9D/BwAsAEEAVQBYADoA+v+6/4v/
gP+N/67/5v8vAHAAjQBtAC8A7f+y/4z/dP99/6z/9/9DAG8AfABvAEkACgCy/3f/Xv+A/8D/CQBQAHcAhABlACsA4f+r/5X/nP+t/8b/7v8mAFUAZQBdADMA
AwDV/6b/iP+L/7//CQBHAFwAUQA8ABoA9f/M/7v/xP/h//j/AwAHABYAKwA4ACwADwAAAPD/5f/a/9j/5/8HAB0AFgAIAAMACgAPAAoAAAD3//H/6f/Y/9T/
2f/y/w8AHwAhABoAFAALAPL/yf+s/6r/t//R//H/FgBDAF4ASwARAMr/lv+A/4L/mf/L/wYAOQBWAEoAIwD+/97/tv+M/2//fv+y//H/MQBjAHcAbwA1ANj/
f/9R/2L/kv/W/xsAWwB/AHoAUgAMAMn/ov+O/4n/jv+7/wMASQB3AHkAWgAmAOP/pf9z/23/mP/h/yQATQBjAGIATQAhAOf/r/+X/6L/uf/a/wgAQABmAGgA
RgALAN3/xP+9/8H/0v/z/xUAKgAjABYAEQAWABIA/v/o/9X/2f/i/+3/+v8PACEAIwAUAPf/7P/4/wUADAD//+n/4P/P/87/1v/1/yMARwBKACoA+v/R/7z/
sP+w/8T/8P8cADwAQgA3ADAAFQDs/7b/i/+D/6H/1v8RAEAAZwBvAE8ACQC5/4X/cv+D/5z/y/8NAE4AdwB2AFMAFQDQ/5H/X/9V/4H/2v83AH0AjwB3AEgA
AwC4/3//av+F/7j/8P8gAEQAZgBzAFsAGgDQ/5H/df95/5b/2v8zAHgAjQBvADAA7v+7/57/lv+o/9P/CgAvADkAOAAwAC8AEgDs/8L/sv+7/9f/9f8NACYA
MQArABAA8f/c/9v/5//w//D/7v/3//v/+f/3//T/AgAMAAkAAQD2//n/+//y/9v/yv/R/+f/BgAcADAAPAA1ABAA2P+l/5b/q//M//X/HABAAFIASgAlAPP/
zf+0/57/kf+f/9L/FgBSAHQAbwBNAA8Aw/99/1T/Zv+i//7/RgBvAH8AbQA/AO//p/9y/2X/gf+v//D/NwB3AJYAhwBFAO//ov90/2L/df+y/wkAVQB/AIEA
XAAmAPT/tf99/2v/hP++/wQAPQBmAHgAZgAwAOH/nv+B/4//vP/q/xgAPABRAEUAIAAAAN//1v/N/8f/wv/W//n/HAApACsAHQAMAPf/3v/L/9b/8P8PABgA
CAD0/+z/6//w//n/CwAjADIAIgD+/9//z//R/9L/2v/t/wcAKwA/ADcAIQAFAOD/sv+S/4n/sP/r/ywAWABnAFUAMQD2/7L/fv9w/43/uf/r/yYAVwB8AHsA
TgD6/6b/a/9T/2X/mv/3/1gAogCtAHcAKQDT/5H/ZP9c/33/wv8XAFUAdQB5AGoAQQD2/5z/Y/9V/3n/wf8PAGEAkwCfAHMAGAC4/3z/b/+D/6n/5f8pAFwA
cQBhADgACADe/7b/lP+P/63/6v8mAEYAUgA/ACMA///X/7v/uP/U//b/CAAQABUAGAAaAA0A+v/n/+v/9P/1//n/AgANABAAAgDl/9D/2//3/xYAKgAxACgA
EgDl/7P/nv+p/9P/BgAnADwAQAA5AB4A8//G/6f/ov+j/7j/2/8YAF0AfAByADsA8P+o/3D/Wv9t/7H/DwBgAIoAhwBeACIA3f+V/2D/V/+A/8n/GgBcAIgA
mwB8ACwAyP93/0v/WP+O/9j/KQB0AJ8AkwBcAAkAw/+M/2v/aP+R/9v/LgB2AJYAiABXAA4AvP91/1n/eP/B/xMASwBkAF8ASAAgAOj/uf+q/7H/wf/X//H/
DgA0AEUAOAAYAOj/zP+8/7f/xf/n/xMAKQAnAAUA5f/V/9b/4v/y/wQADgAXAAkA5v/Q/9D/3v/p//j/CgAiADYAOgAkAP7/1f++/63/qP/G//7/PwBnAGkA
SgAZAOb/tf+N/4H/m//T/xQATQBtAHkAaQAzAOH/jP9U/1P/gv/N/yYAeACrAKIAZQD//53/Yv9U/2z/o//r/0EAggCXAIcAUAAIAML/fP9K/1D/j//s/08A
lACtAJgAWAD5/5b/Vv9N/3z/x/8RAE4AeQCIAGkAKQDg/6j/iP+D/5z/xv8GAEcAbgBrAD8ABADZ/7X/of+m/8P/8P8bACwAKQAeABQABADs/9D/xf/P/+n/
AQAQAA8AEwAEAOr/z//M/+n/CwAnACsAGQAEAOj/wf+r/7b/3P8QADQAPwA5ACIACADi/7j/nf+X/6z/0/8AACwAVwBtAFkAGwDJ/4D/W/9h/4z/1f8kAHIA
kgB9ADwA6/+i/23/Uv9b/5T/6v9GAIgAnQCGAE4A+f+b/1D/Of9e/7P/FgBlAJEAoACBADwA3v+O/17/WP91/67/+f9OAJEApgB/AC8A1P9//1L/Uf+C/9X/
MQBzAIYAaQAzAPr/wv+d/4z/m//B//H/GwA1AEUATAA7ABAA2/+u/6j/uf/d/wYAJwBBAEAAJgD+/9z/2f/n//3/BwARABUAEgAHAO//3//j//X/BAANABwA
LAAyAB4A+P/Q/7H/sP/A/+L/DwA+AF8AXAA3APb/vP+Z/4z/lf+z/+f/JQBWAG4AZAA8AAIAwv+D/1b/Xv+c//j/WQCXAKcAiQA+ANj/ef9B/0j/g//Q/yQA
ZwCQAJ4AegAtANL/jf9f/1P/b/+z/xgAdwC3ALIAdgAeAMP/dP9K/1P/j//r/0IAewCPAIIAUQAOAML/f/9i/3b/sP/x/zIAZQB5AGgAMQDo/63/kv+b/7L/
0v8BACkAQQBBACkABwD0/+P/0P/D/8j/6f8KACMAJgAbAAYA7//f/9b/4v8CACMALQAfAPv/2f/F/7//z//t/xQAOgBIADgAGwD2/9P/uv+s/6z/wv/t/yMA
TQBhAFoAPAD//7r/ev9c/33/uP8JAFAAgQCPAHIAMQDZ/4X/WP9W/3j/tv8LAGYApgCuAHwAIgDD/2//O/83/27/z/82AIgAowCRAFoACgC6/3H/Tf9U/4n/
2/8sAHEAngCgAG4AEwCq/1z/Q/9f/6P/+f9QAI0AkQBqAB0A0f+e/4X/h/+b/8n///81AFIAUQA9ABkA7P+5/5v/k/+s/+T/FQAyADYALQASAPH/0f/D/8//
6P8EAA0ADwAKAAYA+f/m/97/4v/1/woAGwAnACcAGgAAANj/sf+u/8b/+f8nAEwAWwBSAC0A7P+y/43/kP+p/9H/AwA3AF8AcgBhADIA6/+l/3T/Xf9k/6b/
BABmAKIApABuABUAt/9i/zX/Pv9+/+H/PgB7AJgAkQBjABYAt/9n/0P/Uv+J/9r/NQCHALUApQBhAPj/l/9X/0T/Xv+d//f/UQCNAJkAdQA1AO3/o/9r/1X/
cv+z/wwAUgB7AH0AWQAjANv/nf9//5D/wP/w/xUANABCAEcAMwANAOn/1P/K/8T/0f/q/woAMAA8ACsADgDy/93/3v/n/wAAGgAvACsACwDo/9D/1f/n/wAA
HAA1AEUAQAAhAPn/1P/C/8L/xP/a/wAAMABeAG0AXAArAPL/tf+E/3T/i//O/yIAaACKAIEAXAAfAMr/e/9P/1b/hf/S/yMAbACdAKIAcgARAKX/U/8x/0L/
hf/k/0UAlgCtAIwAQADo/5r/YP9L/1n/kP/o/0AAggCdAJAAWAD//5v/Tf80/1v/sP8PAGMAkACXAG8AIwDN/43/dv+F/6b/0/8FADgAXQBhAEIAEwDm/7z/
m/+U/6r/4P8YADsAPwAvABUA8//a/8f/yP/a//b/BAAKAAgAAAD///X/6//l/+r//P8QAB0AFQACAOr/z/+1/6r/w//y/ygATABOADkADADb/6j/iP+J/6z/
4/8XAEAAVgBeAFAAIADc/5j/af9l/4X/xf8WAGsApgCiAGIAAwCg/1j/Of9O/4z/5v9MAIoAnAB/AEIA9f+g/1r/OP9L/47/8f9LAIkAqACZAFAA7f+F/0T/
Pf9l/6//CABZAI0AnQCAADUA3/+X/2v/Y/99/7//EgBjAI4AhABVABAAzv+a/4L/i/+6//r/KQA/AEUAOAAhAAQA4P/D/7v/xv/W/+//CwAlADUALAAOAOr/
1P/S/+f/BAAZACMAIwANAOz/z//J/97/BwAjADcAQAAyABsA8//K/7L/sf/E/+n/DAAyAFkAZwBVACQA4v+m/33/f/+f/9j/JABoAIwAfgBJAAQAv/+B/1v/
W/+H/93/NwB6AJkAkwBbAAAAl/9A/yL/QP+N//T/UwCSAKYAhAA1ANH/gv9R/0n/Yf+g//P/RgCMAKAAgwA+AOP/j/9O/zv/X/+z/xoAbACVAIgAWAAUAMj/
iP9q/3n/qv/m/xkAQgBaAFkAPQAJANT/qP+f/6j/wv/u/xoAPABCAC4ADADs/9r/1P/X/+P/9f8HABAADQADAPj/8v/w//D/8/8AABIAIwAgAAYA6f/N/7z/
u//P//X/KQBRAFkAQAAOANv/sv+U/5b/s//o/ykAVQBoAGIARAAVANf/lP9n/2X/jf/T/yMAbwCXAJoAYgAFAKL/WP8//1n/mf/z/00AkwCtAIsAQQDr/5j/
Vv89/1X/mf/1/1QAmACmAIQAOgDg/4b/Sv8//2n/uf8SAFkAhgCOAG8AMADc/4//Yv9f/3//v/8LAFMAfwCCAFEABwDE/5T/gv+O/7b/7v8nAEIAQgArABIA
9//c/8T/uv/A/9b/7/8GABkAHAAWAAcA6//T/87/2v/2/woAEAAJAPf/3v/J/8D/zP/v/xYALwA1ACQABgDq/8T/qv+g/7L/3P8IADQAUgBbAEkAGADU/5X/
cv97/6f/5v8rAGwAjACHAFEACwDF/4r/cP9u/5n/5P84AIUAqgCgAGoAEACv/2H/N/9R/5//CABpAKMArwCLAEQA6v+U/13/Vf90/7f/BQBMAI4ApACNAEcA
7P+a/13/T/9t/7X/EQBlAJUAkwBjABcA0/+Y/3b/e/+k/+D/HABKAFoAWQA8AA8A2v+q/5n/pf/H/+7/FgAxADoAJwAIAOf/0P/L/9L/3v/s//j///8FAAQA
9v/q/+L/5f/s//T/AQAWABoADgDu/8j/sv+z/8v/8/8gAEkAWABEABAA0f+k/43/lP+z/+T/GwBIAGYAYQA+AA0A0/+b/3P/bf+O/9n/KgByAJYAjgBYAAcA
pv9e/zv/Uv+a/+//RACCAJoAhABCAOn/kP9S/zv/Uv+Q/+L/SACOAKIAegAsANX/gP9M/0H/Y/+t/wUAVQB/AIEAZQAqAOL/lf9e/1r/fv/B/w0AUgB+AH8A
VAAOAMX/jv9+/5H/vf/w/xwAOwA+AC8ADQDw/9b/xf+//73/z//p/wcAGwAdABMA/P/r/9j/0v/a//D/DAAXAA4A9//l/9X/0v/b//D/EQArADgAKQALAO7/
0f+6/63/s//S/wMANABSAFgAQgAWANz/oP94/33/pP/l/ygAWwB3AHIASwAJAML/iv9s/3H/mP/W/yYAbgCYAJAAXQALAKr/Yf8//1D/k//1/1oAmwCmAH8A
OgDm/5n/Yv9V/3P/tv8CAE4AhQCVAIQASwD1/57/Y/9a/4D/wP8UAGAAlgCYAGUAGwDP/5b/fP9//5//2f8bAEwAZwBdADoACwDY/6z/kf+b/8H/8/8hADgA
NgAjAAkA6v/T/8j/zv/e//L/AQAIAAkACQABAPT/5P/i/+b/9P8EABMAHAAXAP//3f/C/7T/xf/s/xsAQABSAEcAIQDq/7P/mf+Y/7f/5P8UAEYAYgBnAEoA
GADd/6r/hv96/5P/yv8bAGUAkACQAGEAFwDH/3//V/9j/57/8f9EAIIAmwCLAFkACgC2/2z/Uf9j/6H/+f9OAJQAqwCTAEMA6P+V/1//Wv90/7f/BwBRAH0A
fwBhACYA5P+k/3L/Xf90/7T/AwBJAHAAcQBNAAsAvP+D/3D/ff+w/+r/HAA4AD8ANQAVAOz/zf+6/7j/vf/Q/+j/BwAiACkAGAD//+T/0v/Q/9f/7P8FABgA
GwANAPf/3f/Q/9b/6P/7/xIAKgAwAB0AAQDd/8n/vP+6/9D/9f8lAFAAWwBPACcA8v+6/5H/gv+d/9b/HABVAHEAbgBOABkA2v+c/3r/d/+Y/9T/GwBjAJUA
mAByAB8Aw/9w/0j/Uv+I/+P/QwCKAKEAigBAAOz/oP9l/1X/aP+i//T/QAB5AIQAdAA8APP/ov9g/1L/a/+t//3/RQB4AIAAYAAdANH/k/9y/3v/m//P/wgA
QABiAF4APAAHANb/rP+V/5n/uv/u/x4AQABAADAADQDp/87/xP/H/9j/7v/9/wsACwAIAP7/9f/l/9r/3f/m//3/DQAUAAwA/f/m/8v/uf/D/+f/EgA6AEoA
QwAkAPj/xf+i/5b/sP/i/xUAPgBXAGEATwAjAOf/sv+P/4L/mP/O/xEAVACGAIoAYwAdAM//iv9p/27/mv/n/zcAcgCSAIQATwANAMD/fP9Z/2b/n//s/0EA
egCXAIUASwD2/5z/aP9c/37/tf/+/0IAcgCBAGEALADr/67/hP9z/4T/uP8AAEsAcgB1AFoAIQDc/5//hP+L/7T/6v8gAEEASAA9AB8A+//X/8P/vf/H/+H/
+P8OACAAKgAjAAkA8f/Z/9b/4v/1/wMAFAAeABEA/f/j/9X/2v/o//r/DgAdACUAIQAGAOT/yP+3/7v/zP/q/w8AOABQAEUAIgDt/7j/lP+I/6D/zP8MAEQA
YQBhAD0AEQDc/6f/h/+A/5z/0f8QAEwAbwB7AF8AHQDN/4L/XP9h/5X/4/8zAHUAlgCHAEkA//+w/3r/aP93/6f/6/80AG0AhQBvAEMAAAC4/4L/a/95/7P/
+/8/AGwAdABdACkA6f+r/4j/if+f/8//AwAyAFMAXQBHABkA4f+0/5//of+9/+r/GQA7AEQAMAAQAO7/1f/N/87/4P/z/wYAFgAXAA4AAwD8//L/6//l/+v/
9/8NABcAFAAOAPj/4v/L/8v/1//7/yQANwA5ABoA+v/V/7//sf+//9n/AAAPAPz/AQADAAQAAwAEAAMAAwD5//v////8/wAAAgADAAMAAQD8//7//v/+/wAA
AgADAAMABAABAAIAAAAAAAAAAgD//wAAAwAAAAEAAQD/////////////AQD9///////7//v//f/9//r//P/+//7/AAACAAMAAAAAAPr/+P/3//j/+/8AAAYA
CQAIAAcABAD///j/9//5//z/AAAAAAIABQAEAAQAAQD///z//f/7//r//P/9//7///8EAAQABAAEAAIAAAD+/wAAAAACAAIAAQACAP//+//8////AgADAAIA
BQACAAEA///+/wAA/v///wIAAgAFAAQAAwACAP7//v/+////AwAEAAQAAwAFAAEA//////3/AAD//wAAAwAEAAIABQADAAAAAQAAAAAAAQAAAAIAAQADAAAA
AQABAP//AAD//wAAAAAAAAEAAQAAAAEAAQABAP//AAACAP///v8AAAAAAAADAAEABAAEAAEA///+//z//f/9/wAAAgAEAAUABQADAAAA///9//v//f//////
AgABAAMAAQABAAMA///+/////f/8//3//f8CAAMAAwACAAAAAQD/////AAAAAAIAAwABAAEA/////////f/8//3//P//////AAAAAP7/AQD+//3//v/8////
///9/wEAAAACAAAA/v//////AAAAAAAA//8BAAEAAgACAAEAAQAAAAAAAgAAAP//AQD///7////9//z//v8AAAEAAgADAAAAAAD+//z//P/9//7/AQAAAAAA
AQABAP/////9//7/AAD//////v/+//////8AAAAAAAAAAAAAAAABAP//AAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAP///////wAAAAAAAAAAAAAAAAAA
AAAAAAAAAAABAAAA//8AAAAAAAAAAAAAAQAAAAEAAAAAAAAA//8AAAAAAQAAAAEA//8AAAAAAAAAAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAABAAAA//8AAP//AAAAAAAAAAAAAAAAAAAAAP//AAAAAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//AAAAAAAAAAAAAAAAAAAAAP//AAAAAAAA
AAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD//wAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
]=]},
    [6] = {name="Skeet", data=[=[
UklGRqYoAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YYIoAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAQAAAAAAAAAAAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAQAAAAEAAAAAAAAA
AAAAAAAAAAABAP//AQD+/wAAAQD///3/AgAAAP//AAABAAEAAAABAAEAAAD+/wEA//8EAAIAAAAIAP//AQD//wIAAgD//wEABwD8/wcA9v8CAAkA9f/0/xAA
/v/2/wEABAAFAAYAAQAMAPr///8FAP3/IAADAA0AJgAAAAAAz/8MAP//EwDm/+L/LADt/xAA4f///+7/6//6/+X/FgAhABIA2f/u/+T/IwA2ALn/4P8vAFEA
6P+z/9v/SQAhAMr/zf9TAAYABADf/9L/BAA6AAsA//8LAPL/EQDD/wsA+f/Z/24Aaf8RAOr/PwC7/5b/5f+K/+n/CwBNADMAsv/u/wIADQDD//H/zP/q/5UA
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
LwA5AIIAXAA1AE0AqwA9AB8ATwCNAEIAnwBDAGkAXQBGAP//ZwCYAGoAFQAwALwAEwASAL4ASQAEAIQAtwBaADIAIgACAKYARAAUABwABwBUAE0A+/9LAOn/
/P92AM4ALQE0AG0AhwBgAHgAUwBWANgA7wBWAKIAngBdAIcAsgAoAEAAqACCAOz/+P9LACIAZwDeAG0AxP8rANIAVQDH/0EA//8KAIoAPQBfAL3/t/+NADAA
mQD9/zIAlwBhANX/rP/q/wwA+v8nAAMAgv/v/+L/GQBPAPH/AAB5/wQAGACb/47/4f+u/4n/JQAPANb/2P/z/9H/1//M/7v/JwBgAEYA5P8PAAkA1f8wAEoA
KQAVAC8AgQD8/wUAPgAqAGIAiwBbAF8ALwBDAHYAUwCTAHsAEwAWAEgAHgAIAG0AdAA5AC4ACwA8AEYADAAaAAkAJAAKAAQAPQAkACwAAwAZAEcADQAIADQA
GwAZAB0AKAAoAEUALwAOACsAMQAZAEsASQAtACEAHwAvAEUAOABBAEIAMwBKAEIARwBSAEkAQgBSAFYASwBCAGIAXgBRAFUAVgBBAFQAXwBaAFsANAAjACwA
IgAfABAAAwAJAPr/DwAJAAAAAAD5//v/9v/5/+//6f/y/+z/5v/n/+//6//k/+v/7v/w//3/AQD+//n/+f8FAAUACAADAAUAAgALAA4ADgANAA8AEwAOAAUA
CQAHAAYABgABAAAAAgAEAAEAAQD8/wAA/v/9//f/8//y//v/+f/1/+z/5//r//D/7P/o/+n/6//l/+7/7f/l/+n/7v/s/+j/8f/y//L/+v/8//D//P/7//r/
AAD//wIAAAAAAP////8AAAMAAQD///3//f8CAAMACQAEAAcACAAAAAIAAwAAAAAAAQD7//v/+/////3//v8BAPv/+v/5//b/9f/5//j/+v/6//f/+P/3//f/
+v/7////AwAEAAYABgAFAAcACQALAAwADAALAAsACgANAA8AEAAQABAADwAPABAAEQATABAADQAOAAsACwAOAAsADAAMAAYABQAEAAQABgAGAAYABgAEAAQA
AgAAAAEAAAD+//7//P/8//3/+//6//n/+P/6//n/9//5//r/9v/2//f/9f/6//j/+f/8//r//f/7//n//f/7//v///8BAAIABAACAP7//////wAAAwACAAEA
//8CAAIAAAABAP////////3//f/8//v//P/+//z/+f/7////+//7//3/+//8//r/+v/6//v/+v/6//n/+P/5//r//f/9//3/AAD//wAAAAAAAAAAAAAAAAAA
AAAAAAEAAgADAAIAAQAAAAEAAwACAAEAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==
]=]},
    [7] = {name="Pop1", data=[=[
UklGRtAbAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YawbAACe/5D/df+O/6L/hP+c/5r/m/+j/6j/mv+Y/4T/cP+R/37/f/+L/5T/qv+i/7v/
vf/V/wcAOgCAAJwApQCUAMMAzQDEANIAvQCHADgARgAbAMz/s/+d/2z/Rv9L/yT/Hv80/2b/0f8CADcAswARAYMBPwKnAhUDYgNtA3gDDQNOAp8B2QDL/7D+
rf1i/Ff7nPrx+cz5LPrO+m37Wvxu/WD+Iv/+//oAywL0BIkH1AnvC2UNDA32CxoKfQZ9AfL8Wfh48w7wNu0b6/7pier/697tdvAW81D1mPil/V8C9wZ+CxgR
xhSLF1EWaBS5ElUMUgW0A2AAYPZt7kront8W3OvgJunQ8iT7GP0Y+P/qhtjJzK7AHLYAsoW1G7pOvyrIb9fy7McM3Co8SEVfp3AGftZ+Yn7HfMd9nX6GfGZ4
03A0aMpfr1lGVEdPu0kfRCE9VDf8HSPxWM7Or+qWaITHgdCCv4KHgj6FnosBlOSeSMpxCVA4yl71ebt++3kjcqNomV8PWCdPUESEJWbo9blQlt6CToGSgWyB
E4L3ho6Q0KBq0wcbrVG/eP9/HH+NdoZs/2UcXH5Q9S7P7J+wIIkAg12BfYASgoaGqY/5rLn2zkXeeEV+4XrRfmN68nBIZV5SOR1q05iYQoGrgACAmYAAgH2D
NpI/v/0ZB2DZfP9/c35Vf/9/JHlRagM/C+6jomKC3IHpgKuCBIB/g2KKgbIYBcxVTXq0e5V+sH7/f6Z/Z2n2JcXMAJUjigOE7YETgQCAQoH4ihu67hGpZJR9
N3qIfkN/yX7/f7NwlyJl0BqWMIlJhxaAi4AAgF2AopETzyQa5mGddg53+X9yf2V//3/CYt4ZMtRrmO+LxYvigp6AAIBsgHWaiMyNCflNNXNwec18/3/kfv9/
BWRVMLn6ncN2lyaHvYQAgOKA4oIwmx3EnvSwJddTFHTifKZ//38ZfbxhRDr9D6LjVr3cnyOM0YSriWCYS7GBz9PuZRLMNBFSw2dGc+xwv2W0Uzk3CxeR9ozW
Q721qOGbQJn4n1iwl8fx5nsFEiNUQdtWP2eZbS1rsV+BSYct2A4H7o7Om7cYpAeY+ZbWntCv6Mco5RMFsCLTPPZRj2BqZHNf9VPqP2Uncgve7PHQeLo0q+Kj
SKa4r5XAitYL8L4NESrzP3lOplQLVLRLZDynKUgSNfhd3/TGBrTRqFWlsqjWs5nEy9n68CEJeyAcM7U/T0YPRsc+zTH/IL8Ny/mz5e7SYcROucG1j7cNv9XL
fdtu7Hf+eg97Hd8nYC1lLt0q0CKUF5YJYPpm6rPb2M42xfq/I7+Ew8XMethO54X3wwbQFI4fuyaZKAQmAh/VFHUHZ/id6IzZLM11xQPCucKlx+TQqd1Q6mH4
LAf9E7sdXSSFJhAk+B2RFaoMAgJg9bHoM9zx05bOSMyBzGfQ+tj64qbu7PuaCEIUUBu4H+AhDiEBHYkVhwuBAHX1BOrZ4OnZ5dTg1EbX7tsE5Irt1PcRA5UL
xBOTGsEdWh7wGxMX6xFSCQ0BcPn28XjrO+Yt4xXjZeV26STvC/YS/U8FXAwUEnEW7hhTGcMY8RUmEcsKDgNp/P71afFV7h/t8+y+7qXykff5/Z8FewwbEl0W
WxmTGiQawxcxFLAOHAkKA+/8p/hR9brz5POV9cT4jf3vAnwJ7g/NFBsZvRtvHDwbDBgiE/oMUAbG/8/5FfXE8ezvRfBd8uT2kv25BH4M6ROfGoQgfiSsJggm
uiNlHxQZkhJrC8AEDf7X+MT1dvSW9eP3N/zQAa0HnA2iEz4YcRvSHE8cMxotFjcRRAu9BYAAxvvC+Iv3ZPcs+ST8ngDTBWgKFA/sEjkWHxiYGD4XKBRWELwL
ygZKAuX9fvpg+Ir3FPjX+TX9cwF3BgALeQ9qE1MWvBe3F1kWSRPfDhkK5ASe/zL7lvfJ9fr0LvZ4+F/83gDMBaEK7A5pEnkUQxVlFNkRsA3kCJYDFf41+e70
lfGB7xfvDPCX8hv2Rvou/yME8QiyDJMP/BCHES8QuQ0lCgYGUAHa/Br55fWs8+TyF/NH9Iz2ivk6/XwAlAMGBqQH7Ad2ByQGiwNLAAP9nfkn9n3zgPH48L3x
KfPH9QX55vzwAOMEpgiPC/cMfQ0TDVwLpgjDBEwAyvvy99bzq/Bl7gvtYO2O7qXw1vOd94j7df9kA+EGNQllCjAKAgnuBscDFQAe/Gr4G/U98uXvOe+X7/3w
QPPS9Rf5h/z+/1kD0gWbB0kIiAfxBbMDoQAT/Sn5uPVp8xjx9e/473rwk/JJ9TH42PtN/3wCNQU3B+wH2AfXBk0EdwFK/tj69PdS9UfzBvJQ8bPxVPOT9YD4
U/tD/vAAFwNDBNIE6QTOA6UB9/5w/Hz5h/Yi9AzylfAJ8KTwDvJH9Gz2p/g7+9n9nACJAsEDRgTyA+AC0QEuAM395/tg+kL5Mviw98H3e/hw+Vn6hfuF/PT9
Cf/T/y0AFACY/9L+jv1a/E/7WPqx+UD5y/jg+LL5ivpa+0f8gP21/tD/mABEAY0BlwEgAWMArP+t/v/9WP16/Hf7GvuN+9b7Lvwn/D/8YPxp/Lr8G/1l/Yn9
Yf08/RP9xPx//BT85/u1+6v7mPvH+zD8b/z4/Gn9of23/bP9av37/Mz8Xfyh+wz70vq4+rz63/o2+xX8/fxi/uX/LwFcAkwDJgTKBB4F7QRhBI8DYwIsAcj/
h/4x/Q78Sful+n/6evqz+nf7lvzn/Sj/aACZAXQCLgNzA4cDXwO+AiICXQFOAFL/cf7Y/Z39Y/1g/c79b/4k/+j/ygDXAZwCLwOqA6oDnANEA7YC3AFbAfMA
RAC0/3X/ev+k/wgAqwBAAdMBigLtAjADagOIA4oDUQPxAmwC5wE8AbAAUgAfABsAcACsAAsBywF1AnoDOgTXBGwFnQWCBTUFjQTOAwQD7QE3AUsApf9K/wn/
Uf/C/3UAUwE0Aj0DFQSzBDcFYwVRBecEaQTdAxcDUQJqAdwArACqAHwAlQAlAeEBqAJYA/MDLwQwBAkEqwMiA5kC4AEVAYIA5v+0/7b/EgC5AHsBoAL2AxoF
RgYwB/IHVQgSCJsHnAZCBdMDPwLIAH3/c/6t/RP94fxO/eP9xf5BAMEB+wIMBC8F2gVRBm4GOAZ2BXcERQMbAh8BMwBM/yD/Q//B/4sAXwGQAocDjQRlBQAG
agZ5BjEGlAW4BK4DdQI5AVEApP8k/wr/KP95/0AAVgFbAhwD5QOnBAwFXAVdBQkFYQSVA7kCrAHPAAYAYP/p/qb+nv79/on/SwAiAQgC2wJ6A/UDOAQqBNsD
WwN1ArEBAQEjAFH/xv6M/pL+hP6a/vH+f/8LAAEBowEaArYCAwNZA6sDqAN9A18DQgPqAoYC+QGXAV4BMQFJAUABVQGBAYIBjgGlAbkBqAGZAVIBEAHLAGwA
BAC0/1P/H//Y/r7+2f7I/v3+jf+5/9b/EgBlANIALwGNAdoBBAIGAsYBmwFlAewAjwDo/2n/6/6b/lz+Kf4p/lf+pP72/kf/xv9HANoAUQGzAecBzwGzAZkB
UAHnAGYAz//y/kL+3/2S/W39h/2o/eT9Uf7E/i7/r/8tAKAA1gDMAOcAwwBoABYAo/9J/+7+m/6Y/pr+nP7F/iL/lP/+/z0AggCnAMcAygCTAFkA8f92/7X+
Jv6t/VL9Mf0+/V79m/0n/rn+Yf/6/20ArwCtAL0AXAC3/1P/sP7u/Sn9cfw+/Bn89vt1/PT8zP0TANEAmAF6AuICMQNtA2MD8wIxAmwBrgDA//n+Lv6V/TX9
M/1s/ez9pv58/1AAGQG+AUEClwKoApACAQJdAXYAm//K/gj+V/3O/IH8kPze/GX9DP6t/mz/IgCqAD8BqwHZAb4BfAHgAFkArf/3/ir+dv0d/Qn9Ef1A/ZT9
4f1Y/tP+Tf+//xgASABiAHAAYQBHAAgAzP92/yL/3P64/n3+ev6U/qL+zf7l/hz/Q/9W/1v/SP82/x7/8v7v/t7+vf7A/s/+A/8g/yz/Zv+V/5n/nf+7/9j/
/P8kAB0AHQAEAMn/j/9x/0b/D//8/vb+8/71/hz/Jf8d/zj/QP9K/0j/Lf/3/vL+3v7l/tv+1/7u/rT+0v7t/uv+3f7l/v3+QP9a/4D/q//t/9b/nP+Q/27/
jf+M/3X/X/8l///+2/7J/sn+yf7Z/iT/DP8Y/0T/f//D//3/OwBRAE8AKwAiAMj/o/90/w7/qv5J/vv95v3V/Z390v36/T/+h/7X/i//kf/u/xcAOQATANz/
dv8j/+L+k/5t/jf+DP4l/hn+Jv5s/uX+A/9G/5v/4v8KABMAKwApAB0AIwAeACgAHAAZAB0A///a/9P/yf+z/4v/QP8c/xr//f7r/tH+2f7a/vL++f4E/xL/
Gf8P/wn/DP/7/vP+7P4T/wf/Ev8O/+7+4f7N/uP+8f4D/yP/M/8n/zn/L/8P//7+BP8X/x3/Jv9B/0X/R/9G/zv/PP9b/2z/Zf9v/3b/d/+N/5n/pf+l/7T/
zf+//5//f/9t/0v/Z/9v/2X/e/9w/7z/1//B/9X/CgASAB0A5f/J/97/2P/0/yAAOwAzAE4ARABAAEAAQgBQAGEAagBCACUADQD6/wsAGAAfABEAQABrAGcA
lQBNAOv/+//q/9D/tf+r/8b/0P/O/77/tP+x/5v/tP++/9X/4f/f//H/+v///wsAHgALAPH/+P/g/+3/5v+2/87/4P/9/xMA9v////z//v8LAAoADAANAAAA
8f/o/9//2f/y/wIACgAgABYACgD8//b/GgARAA4AEAAfACkAMAAtADgALAAkAD4ARwBOAEYASgBOAEcASwBxAHkAfwB5AF0AcwCQAI0AhACMAJ8ApgCbAI4A
kwCDAIcAiQCdAKoAxwDHAN4AAgH3AAMB8ADyAPEA4ADzAPwABgGsAFsAHAC1/4P/f/9w/3L/ff9l/1H/Xv9W/1X/ef+g/6z/rf+f/63/zv/j/9f/4f/1//H/
4v/1//v//f8CAAEAFAAjADkAJAAuAD8ANgBcAFMATgBCAC0ANwBKAFIAPgA6AEgAUgBPAF8AgACJAIcAfgB0AIEAiACNAJsAnQClAKsApgCoAKsAowCbAIwA
iACpAKgAuQCyAKgArADIANgA0AC1AKYApQCgAKcAsQCiAJIAegCDAKYAkgCkAK4AvgDKANgA+wDqAPEA7gDoANwA4ADcANwA4ADZAOMA4gDWAMQAxADAALoA
0QDTANgA0AC+AN8A6wDjANEA5QDrAOMA0wDVANwAwADRANcA0ADiANUAtwC9AKgAqwCwALgAtwCyAKkAwgDCAL8AmgB9AHkAdwBiAGsAegByAH4AgwCDAIsA
gQCsAJ0AjgCVAKQAjACGAIIAoACkAJMAlACvALgAnQCfAIMAbQB4AIEAjQCZAG4ATgBiAFQAXgBnAGcAaQBXAHkAbQBgAG8AXABPAGMAUQA7ADQALgBKADYA
KAAzADAAOAAEABsAGQAZAA4AHQAfAAsAGgAOACIALQAaABwAJQAkADEAPABCAEoASQBMAF0AZwBQAEAANQA/AEcAOwAzACMAHgAnABYAKgAwACsAOQAyADQA
OwAvADQAOQAoACoANgAcACsAKQAlACsAJwANAAcAEwARABYAKgA5ADEAJgAaABcAEwATAAkACwAgABoAKwA4ADcAMQA9AE0ARQA2ACkANAAWACQAFQAGAB0A
DwAhAF8AdABtAIUAuACuAKkAcgBpAF4ATgBWAF0AaQBnAH4AgQB8AGgAYwBsAF8AcABXAE8ARwBbAGUAeQB0AGYAdwBcAH4AigBMAOv/2v/B/7j/s//E/7r/
tP+t/5z/jP9+/3T/cf92/4T/jf+L/4v/ff9//5D/jv+L/4z/df9a/1r/XP9i/3T/cv+E/4j/cP9n/2T/df+B/2T/aP9r/2j/YP9s/3b/Zf9X/0X/U/9P/0T/
Nf86/z7/Yf9o/3P/a/95/4n/cv94/3r/cv9n/3L/Xf9g/2r/TP85/z7/Qf9S/27/d/91/3L/af94/3P/fP94/27/i/+Q/4n/hf+A/1f/YP9g/3P/if9//43/
hP+S/5r/nP+S/4j/h/+h/57/of/p//n/BAAZACEAOAAuADYAPgAuADsAUgBMAEAAUgBEAD8AVABbAFMAVgBeAFMANwA1AEoAQgBSAFsAQgA7ADIAKQAyADYA
NQBCADIAMQAhABsAKQAkAAsA9//i/9z/4f/m/+D/5P/b/9b/0P/U/+b/0v/I/9L/0//K/8//zf/P/9//0//O/9P/z//I/8H/z//h/9f/3v/k/9j/3P/n/+z/
0P+//9v/8P/2/+f/x/+i/5T/n/+k/5n/kf+d/6P/sv/C/9L/2P/Y/+H/9v/e/+j/3//Z//L/+P8gACAAKwAjABIAEAAJAPn/8f/9/wkAEwAUADMARQA6ADcA
HgABAAkABAAGABQAEwAZAAAAHAAnAPz//v/y/9j/0v/h/+f/BAAPACQAJQBkADoADAD0/8//7v/8/xcAJwAsAD4APQAnAB8ADAAiAEcAFwASAAgABwD//wwA
GQAUACAAIQAbAPT/+P8HAAIACwAoAA8AMwAoAOH/3v/G/9z/4f/m//P/6P/T/9z/6//h/9n/3//V/8//wf/Y/9n/7/8cAA8ABgADABMA1f/K/8//4f/k/+j/
0P/D/7v/vf+1/7z/x//C/9T/2f/g/+H/x//P/9f/4f/m//P/7P/X/9b/0P/Q/+H/2P/c/9v/zf/N/8L/2v/i/9D/4P/Q/87/7//3/+b/8v/4/+//8//n/+7/
+v/+/wsAEAALACYAKgAPAAYAEgAdABMAFQD+/+///v/1/+T/6v8DAA4AHwAeABUAJAAdACYAKQAQABsAIgAYAAsAIAAGAPX/8//Z/zwAaQBdAHgAhACUAKwA
fwBWAFsAXgB1AKEAqwCsAL4AxwC7AKUAlACKAJYAjQCCAHcAaABqAHYAjQCiAIIAfgCNAHEAjwBDAP//HAAXAB0AEQAcAO//3P/c/8j/y//Z/9b/0f/L/7v/
2v/f/83/4v/l//z/FQAOAAcABAABABAALwA9ADsAKwAaAB4AAAD7//7/CQAiACYAGgAGAP3/8//4/+b/8P/y/+7/+f/w/+j/7//9//n/+v/2//7////y//L/
BwAGAAUA/P/1//7/9f/4/97/5f/g/9T/5v8KAA8AGgAvAB8AIAARAAAABAAIABwALgAtAA0AGQARABAAAwALABsAIAAzAD4ATgA7AEwAVABeAFwARQBJAFUA
QADq/8z/pP+H/2v/Yv9p/1D/Qf9C/zj/RP9Z/13/Vv9T/0D/Qv9i/3H/hf+H/37/dv96/37/jv+I/3b/g/+I/5j/mP+h/5D/ff+K/5r/n/+u/6P/m/+f/7X/
0P+5/7n/xf+v/7j/wf+4/6j/uf/I/9z/7v/v/+v/4P/W//D/6P/q//D/7//1/wcA/v/3/+7/3f8QAAIA+v/8/wkADAAbACEACQAOAP7/9/8AAAAAEAATAAUA
+f/7/xIAEAAMABsAHgAjACMAHAAXABkAGgAcACIAMQAvADIAKQAYABAACgAXADMAVgBZAFkAXQA+AD4ARwBOAFsAVwBSAGQAbgBpAG0AXgBdAGAANwAyAEAA
RgBSADwAMQA7ACoAHwAZABsALwAwACwATQBVAFMANAA1ADUAMgA/ADcAPQA+AEAAOAAmACUAIQBYAF4AQAA5ADUAKAAiADEANAAvAD8AMgBPAFYALgA6AC8A
PAAyADkAMABRACwAHAA8AD8ASABGAEMAQAAXABUACQD3//z/AQANABoAHQALAAEA8v/1/+P/1v/a//f/EwDy/+v/6v/t//j//v8AAPf/+f/7//r/BgANAB8A
MQARABUAEQAJAAUAAwADABQAJAAoACAADgD+/xAAAwDy//f/BQAiADsAMAAlADMAIwALAAQABAAKAAQAAQD5/wEACwAQAAcA/v/2/+n/+P/3/+//8f/w/+//
6v/x//r/BAD5//f/9/8FAAwADwABAA4AFAAWABsAEwAPAAcAGwAIAAMA9v8JAB8ACwAAAPz/8P/r/zMANAAxAFwAmQCTAH8ASAAZAB8AMwA3AD0AQQA4ADgA
QQBPAFkAVgBaAFkAVgBAAEIAQgBIAEoAZwBWAGgAfQBYAGMAXwAdANP/yf/C/7f/w//e/+b/8v/c/8b/1P/Q/7z/vf+x/6v/w//f/9r/z//B/73/sP+g/7P/
uf+0/7//rv+p/5j/n/+6/8//z//N/+L/z/+3/7L/tv/P/9r/3//P/77/t/+1/6//qf+x/8X/xv+3/6j/rP+2/7z/x/+5/6//t/+p/7T/vv+1/8r/4P/X/8b/
sv+5/8f/uP+8/67/n/+v/7H/tv/I/+P/5P/k/+H/zf+w/6f/rP/T/8f/1f/g/9D/3//G/8j/y//S/8f/zP/b/+//7//0//7/7/8zAD0AKAAuAC4AOQA4ADYA
QwBJAEsAUQBCAEEALwA1ACYALAA7AC8AOQBMAFkAVQBmAFwAQgBBADYAOQA2ADIAOQBUAEYAMwAxACEAEQAEAP//DQAVAAUAHQAcAAMAAAD4/wEAEAAGAAoA
EQAFAP3/DAAeAAgABwD5/w4AGwAfAAoADwAWABEAEQAFAAoA/P8IABAAFQAWAAkABQAAAP7/DgAXAA0A+f/h/+v//P/z//7/9f/s////BgDq/+j/4f/l////
CQAcABkACwAJABoAEQAEAAAABQAIAPf//P8NABIAFwAcABUADwD3/+7/FQAYADAARgA6AEcAQAAwACsAHwAVAAcA8/8DAAQANgA1APz/+v////r/5P/4//b/
8v/1//H/BAA2ABMAAgAGABAAGQAOAA8ADAATAA4AHgAiACwAIAAfADEA+v8CAP7/AAD//wAA/////wAA//8AAP//AAD//wAA////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////
]=]},
    [8] = {name="XPUp", data=[=[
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
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD//wIA
/P8IAO//TgADALv/kf4e/tX9pv3b/d79Ff1g/tr/wv+5ADgC1QJJAa0BrQEWAqYBMAB9/wD/4f4y/R389Pyq/iv/gf9zAEUAoQBWAjQDqQBuAIcBzACRAGH/
Lv6k/l3/x/5v/jL/OgHkAGUAsAGaAT8B/wAUAO3/2f+D/2IARwBx/5D/ZP81/3v+gv/5AID/hP66/38A8wBhAWIAdwASAVYAQv+h/w4BKgAs/xQATP/4/iIA
XgC9/77+Ev5P/2wAAAHWACsAowGVAdkASADnAsMCKP/T/VD4bf+CA7UBFP4o/Gb//PwMA+ABwwDe/wkAUgYmAg==
]=]},
    [9] = {name="Trident", data=[=[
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
CQe+Cej48PGVEBEBrf4jChIEkwd898MBQwduBWgEAPKcBPD/bAbzDaL6Cviz+ywDZQU3+U8I9f3SCSIPRgukA+IGgwY9A5gH3QG/Dd4Q2At4FxgF8AatBs4C
xQwnCakQaAxsCqkIUglgBTgHswofB/kJcRE0BmAGHAplCDUM6wWLAxYAugYzCQQCVgiVC+cD5guVDvIGsQ0sCKUHwgKhCEwJ/QScBmwGDwpZBM0LbAzSA7wP
+QU8B5YKFgXlCxwIMAlECLAEkAc/Ah8FYgKWCfoHCgCdATL9bADQCWgC3f8uBEkOQgNeA8ALwQaHBgQBxP8tBmcALAUbA5kJoP9T/04KiQRfBOn7/gCPAJ/+
2wJB/zAAHwEWAcwHSAcgBmkB6QKXBAz+qgLiAC4CsgAW+58DNAQi/ir8FP6yALP8fPxC/Pb7pgBx+4v8sP1C/scBhgA6COYB3P2u/gT9kAHE/kQDDwGA/J/7
Hvp//RH8Ufy5/lf6yv7G/YL/jf8u//H82PtDAPT1Of6iAaf8if/t/R77Tf8V+9b6r/uK+sj8T/mwAM76DQELAwH9k/0P+mz9Z/sV+0kAgPwI/M78ZfsP/ff6
bwBC/Dj7yfyK+CIA/Pss/SX7L/t//rj6LvsR+rv5zfti+Q75WPrV+5n62fZ8/en4I/hF+sz5bPsw+Wz57fgU/T/7oPeY+pX6MftB97L61fi6+Bz7m/mC+Db5
/PsJ+Lj4FPuB+X368/v99/v4afhf9bH6vfbc+dH4ofoH/OD0Vvlu+xz7Dvv9+ED7Mfas+U/64vb3+JDzZ/6//tv8eP1A/Jv5vffF/kv6tvnw+sr/AfqH+1j9
xvwQ+wH+MvtG/Zf/3f4nAIr9nv2n/Nv7TPuQ+s7+CAUcAYwDYf4A/Ez8xvyp/NX9wf6c/rX9bwDjAg0D+P/+AFgAXP+7ApP+TwK9AbwAVv6O/lABhgCx/An6
TvzOAPwC5P8f/ooDkgHeBDEHrQOYAwoBVAOwCcUNcAfDC7kBLgEa/1f/4gW5AKUDDwSZ/8AE2fu6+v8I9vzhA9QDtgL/BjMFJgNEAjEC4f84BQkG7ApECCX/
ZgZQ+8ACCgTyANADCQUmAhkCegXxBxQFrQiwCk4KxgmlA1sFgQXrBOIKaA42AH0EMQbVBGsB6AJoA5sAbwhhCTQFvwULAcAFmAdIAoYKhAoHC6wLuQaXBLkG
7wNbBw8HFQPkBKMBOQc+BRkBEQcVAT4BvQBXBT0G6QPABB8C4ATIAkUCVwNTA2QEM/6DBBcC5gGGAg4ABwPAALD+LQDA/LP64/ru+QT8xP4yAVkD2ABOA4IA
Bf+IAtMAmQKuAof/pgRcAWECnABDASMBpf5XAYYDAAGAAPr/y/99A1f+WQOcAsoCGgI/+935Jf0B+4H+0QCa/lQB2Prr9Y/5M/vJ9yH7mv67+xr8iPrM9sL8
Q/n++UD+fP61/Cj/H/04/9n9iwCtAGkBGv8B+SD67fwm/Bv4/fuM+dr9hf7N/DL8pfwN/iEC7f4P/UADLAAr//X7XwEXAe38Of7S/8f97/8//UD5Lvyp+7v9
JPyq+8H9xfwZ/jb9kfzMAS0A5fuv/yH+S/yT/74A1/15/2H/wwIN/zj48P3zACcBYf45AfoAUf2KAacEAAFA/nb/XQCCBXcD4wVmBIwBUgP4BBwFnAKWBDYG
IgVNBHQF+gXJAnUDBwSKBgcBGAZZBID/Nf/m/jICP/+vAoQCMQI9AcgBWADvAHYBkgNFBeQAa/3I/pwC1AKIAZsBFgCO/l8BEASM/9X+KQJwA3kDjQWMBWAC
xv6uAmcCtf1xA7kDlgQJBPQDwv+p/HIBywNTAxADlAFn/mb8vf4EAVMABwKVAGABNQLh+8T7O/zL/Lj83/7vAOb8MgCkADD+5v3A/ycBPv97AjwD8gFQ/5r8
H/4k/In8VgB/AKD88vsM+076JfwB/nkAqP8SAcH+iPwm/2D+gPx6+ur6Z/1G/sX9svoF+8X7q/fj+Fb8Q/yf+y38O/oe+2P7FPx9+9v66v+H/rT6Dvse+076
ofxp++j6K/mG+5T96PvS+Y74Xvlc/vz8TPxK/rv/Kf+q/V79ZPr1+/D9sv7b/LD61vrU+l/6K/0P/MX9zv48/eT89v1E/kr+ofza+5P/AAC//+v+aP7X/f/9
FP/W/kb+G/sI/WP+xf1EAf37tP/gAMr6BwOdAjH9HQOJAAb/kgbs/hr+QwKI+BwHFv5BADQDPf36AkX/iwCgAA0BAQPdADgBMQF5AaQA4AExAHEA9wDW/wYD
nwHZAZUCYANfA6kBBQVwBHEBjgLKAY0F3QGLAuYDbgN6A9YDtwSIAzoCWAMsBF0E9ARUBQ4HKgYjBXEEpAXuBFQEHASNBIMESAQIA0oFFAY6AqEDeQZpASwB
EgQYAkMDYgQABTUFaQSVAzsDLP5FA7kGm/4IB1cFNQLcAm8CpAU7AEwC5gEiAkkCFACvBOD/SwF5Bcr/EgKgAWT/sQKs/y0CKwENAbYCwAFsA1oA0gFJAR7+
NwK/AVAC8QKWAD4Bx/96AFgAtP+6ABUBlwDZAHsB5wJUASwCFAG3APgBHQD/As8CsQBZAdf/8P9R/9L+eQGWAfv/QgFFAeUACACNACkBDQGCAdAA7wEEAUsA
gP4ZAbEC0AAL/57+Nf7C/mn+JP6w/tj+Zv3U/bX/6v+w/3f/Gf94/sP9cf2d/qD+wfwD/RP/+f7E/n7+3f7e/m79RfwW/E79sf34/R/+hP4F/1H/av9l/bb7
vP3c/Yr85fzi/d/6OvvO/Bz9Mf2i/Ff7B/z3+4r8M/0Z/Gn7X/wI/GX7Fv23/UL9QvxE/F/9F/yM+wX/Tv+h/JD8rfxK+z389P1y/HP8iv5P/XH8AvwK/d38
FvxW/or+9f0Y/uL+4v7C/xcAYgD8/sX+6P2j+/L9ZP9j/wwCuv9g/ub/FADw/1D/Pv+NAP/+MP8IAGz+8f6f/gb9cv6P/1r/ev31/s7/af+p/hYAf/8OABAA
k/78/u79bf/zAXP/fwD7ADP/CwC/ACYAcQCO/+L9ov5i/8n/GQHgAAX/R/+t/zMBLQIwAe0CywBZ/zgBSwFn/3MADwL2/0D+yv/5AZsB6P/HAqMAWgB8AgoB
FAADAyEEOQDV/rwCmP+r//gB+ALOAOf/CgLU/kEBoATUAd0BmQI7AS7/pQHZAf7/yQHWAe8CtgA9ANQALwJ+BCAD3AJpAb8AUALfA2kCQAAOAe0C7wAlAAIC
DQIfAAACvwL7AdoAVQGTACsBLwRxA9cAyQGm/6L/cwCoAvYCqQFHAiQB/QDEAA8B5QGDA7sB2wCCAFUAmgHEAmID9AADAK4Bev/nAUQFUwNXAKsCMAPo/gX/
nQIFAQMAFAB6ARb/Iv+VABz+K/zP/vgAZ/6i/wL+rv2V/6X+HABS/2T+Xf9p/k7/5f66/gICOAAk/nn/gv3oAL8CfABzArcAD/4x/7j/5ADt/d79TP+L/Qn+
fv4Z/tD/3P8bAFEBc//S/2z+0v17ACP9OP2H/2L9J/+l/sH7l//+/t39vQAz/+P+hQCv/tz/CP9g/8H/Bv8G//T96/65/dT/qgBsAQYAo/9U/wv/rv7c/Rn+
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
f/+f/3X/kP86AEIACwAYAPf/LADT/9//xv+p////w/+8/+n/AAAXAC8A/v9MAFkAXgCPAPH/aQCyAK0AoQBEAEMARgAlABkAMgALADAAGwAzADAAYf+N/7//
6P81ABEAxP9iAGYATQBHABYASgDj/yoAlACSALwAzgDVAAABnAB5AJ4A1wDxAIEA1wD8AMMAzgBMARABNwEjAS4BsgB8AIcAwgCgAJEALgAwAJ0AYAADABkA
2v/R/ygACgBRAHEAAQDP/9r/rf+p//T/4v+t//L+xv7//g3/OP+H/1r/vv/w/zsALwAnABYA/v/d/xMA8/+k/8b/gv+P/7f/sP/d/xQA9f/x/+z/pP8x/z//
KP/+/kX/Uv+S/7//xv/I/3D/lv9f/4X/kv98/7n/g//M/6L/bv8EAPv/BAAVAAUACgDQ/8H/8//1//b/4f/5/7X/3f/z/9X/yP/c/+L/0//G/8L/5f/P//v/
/P/q//v/6/8EAPz/2f/r/xwAGADy//n/6/8QAAEAJAD6/ygADAAXAB4AAgAjACIAHQAcAOT/+P8IAOn/DwADAPP/w/+W/5b/uv/l/6f/kP+d/6H/o/+n/4v/
fv+b/5T/kv+p/7H/rv+3/8D/tf/B/8z/2f/h/8L/3v/B/+X/2v/j/wAA5/8UAO3/BgAjABsAIgA2ABcAFQAEAOT/7f8NABAAJQD6/+b/HQAdADwALgAUADcA
SwA+AEkAPwArADcAQQBNAFMAWABVAD0AQABGAEEAKgBKADsANABNADgASQBQAB4ATAA9AEMAMgArADQAFAA1AAwANQA2ABIAGgBKADQARAAfACIAIgAUADQA
IwAgAD4AIgA/ACsARgBUAEQASQAuAEoAPAApAPr/AgAdANz/+f/Q/+L/AQD+/+f/3f/a/+f/2//d/+b/5//L/7z/0f+u/8f/s/+l/7b/nv+l/7X/m/+y/57/
rP+9/7L/ov+l/7//nv+s/6j/sv+s/7n/z//H/6n/vP/I/8r/uP/C/7H/nv+8/5r/n/+l/7r/sf+b/5P/tv+U/4z/o/+Z/5b/j/+V/43/g/+Z/4b/jf+F/4j/
fP9z/6z/jP+b/5L/gf+D/6r/mv+p/6T/p/+3/5X/k/+w/7X/wP+i/6v/n//D/87/vv/P/77/r/+3/7f/0v/D/9f/0v/d/w8A9v8AAOz/CwD6/+D/BgADAP3/
BwD4/9v/y//k/9P/BAD9//f/BwDh/+v/7//n/wMA7f/n//H/6P8aAA0ABgAYAAgAHAAIACIANAAZACIAPQA+AEUANABNADEAQwBfADoATABBAFIAMwBRACMA
QQBEADAAZwArAFAAWABNAD0AMQAyAGsAZQBEAGkAcQB+AHgAgQBqAGIAcQBmAGwAXwBbAFYAMwAxAEEAUABIAD4AUgBPAEsAJAA4AFsAKwBoAF4AWABkAFoA
aQBaAGwAWgBoAFgAbQBSAD0ASQA7AEwAIQBPAEcAJABDAD0AKwA8ADcALQAoABoAJQAvACQAJQAVACMACwAPAA0A+P8WAP3/BwAJAAkAGgAGAAUACQASAAAA
FgAAAP///P/2/+3/4//y/9z/5f/r/9P/AwDs/+f/zP/a/9z/2//3/+r/1P/W/93/1P/X/9X/x//M/9X/3//Y/8D/xv/D/83/0P+5/87/w//A/73/2f/u/+//
5f/r/+v/7v///+L/6f/z/9X/6v/r/9r/3v/M/8b/zP/D/9v/2v/m/9v/2P/o/+D/9//k/9n/7v/z/+T/CQD7//v/HQDt//L/CwAiABUAFQAcABgAJwArADAA
IwAhAC0AKAAuADsAQQAwACsAKQA2ACwAKwAtACUAKAAqACcAIQAsADcAOQA0ADgANABAADQAMwBAACMARgApACcAMAAhAD8AMQBGADYAOwA9ADMARQBWAFcA
ZwBVAEsAYABUAFcAXQBSAGUAYABrAFIAUgBkAEwAYQBfAFEAPwBDAEcAOABGAFMAUQBLAFAATABHAFEAXwBXAEUATQBRAE4ATQA/AEoALQA3ADQARAA6ADAA
UAAxAEkANwBTAGUAUAA7AE0AWgBGADsARgBOADgAUQAzAC8ANAAnADYAJQAlABYAHAAZACAADAALAPX/+P8EAPP/EQD2/9v/6f/4//r/6v/N/+H/xP/v/9//
3//m/8n/5v/b/9n/uv/K/+L/1f/j/8L/1P/B/8j/u/+5/8T/t//B/77/rP+0/9H/rP/N/67/qv+0/6//y/+x/77/y//I/7r/u//A/7n/vf+b/8H/vP+9/8//
rP+y/6n/uP+m/73/r/+j/6z/tP+0/6//uf+x/8D/vv+0/7b/sf+g/7H/vv+2/8D/pP+w/8T/qP+5/7r/y//D/8//z/+8/9D/0/+//9P/zP/D/9//1v/U/8n/
3P/Z/9v/2P/O/+X/4//g/+P/0v/W/+7/5P/j/+H/1//g/8j/7v/h/9T/2v/a/+P/u//Q/+n/8P/S/+z/2//f//L/0v/l//f/1f8DAPX/BwD+/+P/6v/q/+//
7//t//X/9f/0/wUA4f/o/wAA6//o//n/AQDt/xAA+v/4/+D/9//o//3/BgD1//P/8f/w/+7/6v/m//r/4v/l/+//3v/w//X/5v/o//T/7P/d/+H/2v/0/+L/
7P/j/+f/6v/N/+D/5//T/+D/1v/h/9n/0//c/83/1//O/9H/4v/X/9X/2v/L/9H/yv/H/9n/6//o/+r/4v/e/+L/6f/q/+H/+v/y//P/+//x/wgACgAFAAMA
8v8BAAIA+f/6//j//v/s/+H/5v/t//T//v8QAAwA/f8KABIACAD+/yEAGwANABEACAAPABMAAAD///X/9v/t//T/+v/9/xAA9v/4//v/+P/7//b/AAAMAOz/
AwAWAAkAEwAOAAwAGAD8//j/GAAOAAgACgAHAAIA8f8AAAYA9//+/woA/v/6//7/CQALABYAFAARAPL/DQAeAAgACgABAA0ABgD2/wAAEAD0//r/BwD8/wYA
DQAFAP7/BAD3/wAAAQD+//v/8f/9//7////2//T/+//4//r/9v/v/wIAAQD8/w0AAwD+/wYADAD5//3/CAD1/wkA9f/u/xAA+P/5/wAA9/8NAAUABwAKABsA
GgACAAgAHQAeABgAIwAYABsAHwAUACUAJAAcAAsAFAANABEAAgAZABMAEQAWAAMAHAAfAAwAHAAmACMAIAAsACAAFQAiACkAKgAhADIAHgAcABsAGQAbACkA
MQAbACUAIwAwADMAJwAvAEAANAAzADEAPAA9AD8ARAA7ADUAPAA+AEgASABIAEcAPwBNAFoAQABUAE0AWQBWAEoAQQBJAEgASAA+AEwAQAAxAE4ATQBJAEkA
QgBJAEoAUgBGAEoARQBWAEgARQBJAEkASwBFAEwARABMAEwARABLAD8ATwA7AEYARAA3ADwAPgA4ADEAMgA1ADwANAAtADAALgAsACwAIgAaACoAJAAgADcA
FgAcAC0AHAAsAB0AIAAaABUAHQAkACMAFAASABIAHQARABAADgASABYAGQAbACcADQAYABYAGAANABIABAAJAAUABwALAAcABAAEAA8ABgASAA4ABgAQABIA
CQAHAP//9P/z/+3/8v/v/+3/7P/0/+z/8f/0//X/5//w/+r/5f/1/9v/3f/9/+//BwD2//H/9v/q//X/8//m/+//8v/v/+7/4P/1/+j/4v/l/+v/3f/h/+D/
5//d/93/5//j/+L/2f/O/9L/1//N/9H/0P/G/8//0f/a/8b/wP/G/9T/1f/a/9f/yv/K/8X/zP/D/8r/xf+5/73/tP+7/8D/uf+1/8D/vf+4/8X/wf+6/67/
wf+6/7v/xv+2/8H/tv+i/8X/tf+6/7//uf+0/67/s/+s/7n/qv+l/6v/oP+3/7b/q/+p/6r/rv+q/53/ov+u/6f/nv+y/7T/wP+y/7z/xv+p/7n/uv+0/7n/
uP+1/8D/vv+z/7T/x/+9/7n/v//D/9f/y//M/9b/z//Q/9X/zf/S/9r/2P/M/9P/0f/Z/8r/3//n/9n/7P/j/9f/3P/x/+//8f/k/+H/9P/g/+7/9f/0//T/
6f/0/wgA9v/4/wIA6f/5/wEA/P8UAAYACgANAPT/CgAUAAkABAAcABQAAgAEAAcADgATABUAEwAdABIAGQAkAB0AHwAcABoAGgAWACQAJwAQAA4AHAAIAA4A
IQAbABYAKQAiACEAGwAKACQAEQApAB0AIwAtABoAJwAeABgALAAdACoAKgAvACcAMwAoACcALwAwACwAJgAzACAAKgApACIALQAqADEAKAAuAC8AMAAiACoA
MAAkACsAJgAdACQAMgAkADEAGQAiADAAJgAlACMAJgAfAB8AJgAXABsAFAAUABQAFAAUAAwAEwASAAcAGAALAAcAEQAPABIAAgAFAAYAFwAHAAQACwAIAA4A
BwAOAAcABwAEAAwABAD7/wgAAwD+//T/BgAIAPb/7f/5//r/9//3/wUA/P/5//H/8v/5//L/9v/q//r/9//4//b/7P/5//b/5//6//n/8P/p/+v/5v/0//D/
3//y/+z/6v/o/+v/5v/x//D/5//q/+3/+P/m/+//9v/n/+b/9//u/+f/9v/z//b/5//3//X/7P/z/+7/5v/p//D/5v/u//P/AAD+/////f/y//r/7P/t//b/
+//8//X/8v/5/wMA///6//L/BwACAAUACwAEAAMABwAXAAYACAASAPn/EQAMAA0ACAAEAAMACQAMAAcAAwD3/wQAEAARAA0AEAAOAA0ACwARAAoAAQAJAAkA
DAAdABEACwAcABUADwAaACAAEwAdABMAFwAeACAAGwAgAB0AJAAkACUAIAAcABoAHAAsAB0AGAAdACMAJwAvACQAHAAzACgAHAAsACcAMgAvAB4ALQAqACAA
KQAWAB8AFwAkABMAIQAYABQAGAAHACAAIAARABIAHwAZAA0AEQAQABAAEQAGAA4AGwAVAAAAEwAFAA4AGAAFAAoABgDw//n/BQABAPH/+f8JAPH/+v8BAPL/
/f/y//n/BAAFAAAA9v8AAPz/6f/x/+z/+P/7/+b/5P/j/+f/7v/n/+T/5P/l/+L/6f/m/9j/4//g/97/5//p/+r/6P/r/+P/6P/q/+L/5f/j/+X/4//l/+P/
5f/p/+3/8v/y/+r/7P/m/+H/5//w/+T/6//d/+r/6P/t/+n/6v/u/+L/5v/p/+3/+//u/+v/5v/t/+z/7P/z/+3/6//x//H/8v/t/+v/7P/0/+v/+f/y/+L/
7f/r/+T/7P/p/9n/4f/s/+3/6//u/+b/6f/n/+r/9//z//H/9f/4//X/BAADAAAAAgAAAPv//f8AAP3/BAD+/wAACQADAAQA/v8PAP3/AQAAAPz/+v8OAAYA
/f8MAP//CwAKABIACAAPABUAFQAPACAAGQALABMAEQAQAA8AEgASAA0ACwAUABcAFQAbABwAHAAcABQAFAAdABsAFgAOABAAHQAdABoAHwASABIAHwATABkA
CgANAAoAEAAVABQAHAAcAB0AEQAXAA0AEwAXAAgAEgASABEAEwAMAAwAGwAJAA4AEQASABcAFwAdABsAJAAcABwAHAAdABsAHgAZACwAGwAYABgAEgAkAA8A
IwAdABAAGgAYAA4AGAANABEAEAAUAAcACgAYAA4AFQALAA4ABgAQAAsAEgAPABEADAAKAAwA/v/6/wIABAD+//3/AAABAPz/7//v//z//v/1//3/AQD3/wIA
+v/8//3////3//3//P/8//3/7//v//P/8P/y//D/8//s/+/////3/+//9//v//T/8//2//D/9//1//X/9v/0//n/6//0//j/6f/r/+r/4f/h/+3/4P/e/+j/
5v/o/+X/7P/0/+z/7P/t/+v/7f/q/+//7f/q/+f/4P/o/9//4//Y/+v/3//g/+H/5v/m/+T/6P/f/+L/4f/e/+P/5//v/97/6f/o/+j/6f/e/+v/4v/2//H/
6//0/+j/7//x//j/7P/t//n/9v/+//v//P/0//P//v/2//j/8f/2////+//9//z/8P/1//f/+f/6/wAA+//9//r//v/2//n/+P/u//7/+//9//D/9f8DAP//
/P/7/wEACQD6//3//P/8/wcADwAGAAAABQAMAAkAAgAIAAUACwAMABQADAAMABUACwAOAAcACAABAAUACAAGAAQABAADAP//BgAIAAMA/v/6/wIA//8IAAAA
BwABAAYADgAPABMAAQAGAAsAAgAAAAIACwAFAAgAAwANAPr/AgAAAAQAAgAGAA0ABQADAAMAEgADAAUAEgAKAA4ACgAZABEAAwAMABQACwANAAoACgANAAEA
EAARABIACAAKABgADAAJAAIACAANAAMABQAIAAMA/P/9//r/AQABAPv/BAD8//v//f8CAAkACAD+/wcABgAHAA0ACwAMABQADAAMAA8AFwAWABAAGQAVABgA
FgANAAcABwAOAAsADQALAA4ABwAHAAUABAAJAAUACAAEAAoABwAIAAgABwACAAUACAAGAAQA/P/8//z//P/8//z//P/9//v//f8CAAoA//8AAAEABgAOAAwA
CQADAAQACAADAPj/AwD//wAAAgD5//7/+f8CAAcA//8CAPn/AgAJAPn/AgD//wgACQAGAAcACAABAAIA//8AAAkA/v8DAPj/AwD//wAAAgD5//7/+v/+//b/
9/8FAPv//P/8//z//P/0//z//P/9//v/9v/3//f//v/7//3/+//9//v//f/6/wIA//8AAAAA//8CAPr//f/7//3/8//9//v/AQABAPr/BgACAAEAAQD6/wEA
AgD4/wMABwAIAAkABgAGAAMA+f/6/wYAAgAIAA4A//8HAAUADQD+/wkA/f/4/woA/f8AAAYACADz//3/+/8AAA0ACwANAAsABQALAA0AAAD8//z/AAADAPX/
+P/9//z/+/8AAAIA+P8CAAAA/P8DAAkAAQAFAAcACgAOAAoABgAHAAYADwD+/wkACQAGAA8AAgAPAAYACAAKAAEA/v/5/woAAAD8//j/9v/+//v//f/8//z/
/P/8//z/+/8BAPr/+f8JAAkA+f////z//f8BAAcAAgD6//z///8DAPj/AgAAAAMABAD9//D/9v////r////2//D//P/0//v//v/2//n/8P/3//z/AAABAPv/
+f/1////AgD+/wIA///2//j/BQD8//v//f/6////9f/6//b/9P/6//L//P/1//j/7v/3/+//6//1/+v/+P/9//H/6f/7//f/+P/4//f/+v/1//f/7//0/+3/
8//4//X//f/w//b/9v/8//H/7f/3//n////2//n/+f/q//n/9f/z//z//P/8/wQA+/8IAAMA+P8DAP7/CAAJAAUAEAD+/wgADQAMAAwADQAHAP7/DwD+/wAA
AgABAAEACgABAAMABwAIAAkA/v8HAAIABgAIAPr/CQABAAIA/f///wcACgAPAAYABwAFAAEAAQALAAcAAAABAAYADgADAA0ACwANAAsAFQATAAYABgAIAAwA
DQAIAPz/AwAAAAQABQAIAAMABQADAAgABgADAA4ABwAEAAMAAQACAPn/CQAMAAUAAAADAAUA+//9//r/AQAJAPr//f/7//7/9//3/wYAAgAJAAoAAAADAP//
AAACAAEACQAFAAsADQAIAPr/CAAOAAcABgAQAAUAAQAQAA8ADQAEAAAA+//8/wcABgAAAPr/AgAAAAcACwAAAAoAAAAEAPv/CQAAAP//AgD6//z/AQD+//v/
BAD///z//P/8//T//f/w//P/9P/4//3/8//8//z//P/0//z//f/7//3/8P/r//X/8//4//3//P/8//T//P/8//T//P/8//T//P/x//H/8v/w/+7/9//2//j/
+v/o//v/9//4//n/7v/2//P//f/4//f/9//v//j/8//u//L/+v/x//P/9//8/wQA9v///wIAAQAGAAgABgAIAAUAAQACAPf//f/8/wcABwAGAAAABgAAAAMA
/f/7/wEA+//2//j//f8EAPz/9f/4//7/AAD2//v/CQACAAEAAgD5//r/AAAHAPz//P8BAPT//v8CAPv//P/1////AgABAAYACAAOAAgABgAIAAUACgAAAPz/
AwADAP3/9f8AAP7/AgACAAkAAgAIAAYA//8HAAcABwAHAAcABwAPAAYAEQABAAcADQAFAAcACwANAAQADAANAAgAAwAIAP7/CAD+/wEA+v/3//7//P8DAAEA
CgACAP//9//6/wEABgAAAAYA//8HAAYACAACAAIABwALAA0ABQAIAA8ABgAMAAsACgANAAQACQAGAAAA/f8JAAEA+/8IAAcABwAHAA4AAAAGAAkA+v8CAAgA
//8HAAcABgAJAAIACwAFAPz/BAAHAAcABwAHAP//BwD//wgAAwABAAIAAQAAAP7/BAD//wgAAgACAAkA/v8IAAYACAAGAAkAAgADAP3//f8AAP7///8CAAkA
+//1/wQA/P8AAAMA+P/8/wQA/P8EAP3/9P/9//v/AgD+//z/+v/z//7/AQADAAQA/v/+/wMACAAAAAMA/v////r/CgAAAAQA+//6//3/9f/4/+7/9//3//f/
9v8AAPL/8v/4//f/9v8DAP3/9f8BAPX/+f/y//L/+P/3//P/8f/y//X/+v/x//L/+P/2//j/9v/4//X//P/7/wEAAgD7//3/BAAEAAAAAwABAPv/AAD+////
//8AAAQA/P8FAPv/AQAJAP7/CAAHAP//BwAHAAAA/v8JAAIA+//9//T/+f/9/wQA//8BAAIAAwAIAAgAAgACAAkA/v8IAP7/AwAGAPj/AwAAAAYABwD//wcA
BwAHAAcA//8HAAcABwAHAAcABwAHAAcABwAHAAcA//8HAAcABgAIAAYAAAADAP7/AAD+//v/AAD///z/9P8EAP//AAACAAEACQD9/wEAAgABAAoAAQACAAgA
BgAHAAcABwAHAAcABwAGAAAABgAAAPv///////r/AQD7//b/+/8BAAMA9v8AAP3//P8EAP3/+/8BAAMA/v8AAPf/9/////f///////7/+P/+/wAA9f/8////
CQD5//v//P/5/wEA/v/9//T/BAAHAAcABwD//wcABgAIAAIAAgAAAAcAAwABAAEA/f8AAP7/AAD7//X/BAD8/wAAAwABAAAA/f8EAPv//v/2/wQA+//7//z/
AgAFAPX/AAD3////AAD9/wQA+//5/wIAAgD2//v/AAD///z/9f/4//7/9//3//////////f/9//+//r/AQACAAIAAgD6//b/AAD2//v/CAAHAAQA/P8FAAMA
+f8KAAQAAgAAAP3/AgD7/wcACAABAAMABAABAAoA/f8CAPn/+P/9//3/AwD5/wEA/f8JAAIA9//2//v//f/z//7/+v/6/wEA+v/+//j//v8DAAAABwAEAP3/
BAAIAAcABwD//wcABgAAAPv/9v8AAPf/AAD2//n/+v/y//j/+v8AAAcA/P/1//v/AAD+/wEA+f/7//3/9f8AAP7/+P/+//v//v/7//7/AQAEAAMA+v8AAP//
+//2/wAA9//3//f/9//3//f/9//3//f/9//3//f////+//j//v8EAP//AAD6/wIABQD8/wQA//////7/AAADAP7///8BAAoAAQADAAUA9f8EAAAA/v8AAPz/
9f/9//z//v/3//v//v/z/wYA+v/6/wEA/v8HAAgAAwAAAAMAAAAEAAQA9v/3/wIACQAGAAgABgAIAAMA/v///wIAAgABAPr/AQADAPX/+/8AAAcAAwAAAAMA
AQADAAAA//8HAAcABwAHAAcABwD+/wAAAgABAAoAAgD///7/AwAIAP7/CQD6//r/AQAGAP//CAADAAEACgAFAAkAAQACAAgA/v8IAAYAAQACAAIAAAAHAAQA
/P8FAAQA/f8EAAcABwAGAAkAAgACAAkABgAIAAcABwAHAAcABwAHAAcABwAIAAMA/v/3/wMAAAAHAAMAAAADAPn/AwAIAAcABAD9/wQAAAD//wcABwAHAAcA
BwAHAP///////wcA//8AAAYAAQD6//r/CAAGAP//BwAHAP//BwAIAAYACQACAP/////4//3//P8EAPz/BAD//wAAAgABAAEABgAIAAYACAD+/wEAAgACAAEA
/v8AAPv//f8DAAgABwAHAAgA+//2//j/AQADAAAABAADAAEAAgD6/////v8DAP7/+//+//r/+//9//z/+f/0//3/+//3//7/BAAEAP3/+P////7/+/8AAP//
+//2//j//v8DAAEAAwD2//j/9v/4//7/+P/1//z/BAD1/wMAAAAGAP//AAD7//7///8DAAgACAADAAIACQAGAAgABwAHAAcABwAHAAcABwAHAP//BwAHAAcA
BwAHAAcABwD+/wkAAQADAAcAAAD6//v/BQD1/wAA/v/4//3/BQD7//n/CgACAP////8AAP7/AwAAAP//BwD8//z//v/6//v//f/1//j/9v/4//X//P/8//X/
AAD+/wEA/f/9/wQA9v8AAP7/AwAIAAQA/P8FAPr/AwADAAIAAAAAAAIA+/8FAPX/AwABAPr//////////v/7/wEA+//9/wMAAAD+/wgA/f8GAAAA+P/7//n/
+//6//r/+v/6/wIAAQADAAAA//////j/AwABAAMAAQD//wAA//8AAP//AAD7/wEA+v8CAAIA+v/6//v/+f/8//3/9f/7//n/+v/6//r/+v/6//r/+v/6/wIA
AgACAPr/+v8CAPr/AwD5///////4//v/AQACAAIAAgD6//n//v8DAAkAAwD+/wEAAwAAAP//AgADAP7/+v/5/wcA/v8FAAgAAwAFAAgAAwAJAAgA/v8JAAUA
BQAMAAkACgACAAIACwAHAAAABwAAAPf/AAD//wAA/v8EAAYAAQAFAAUABQD7//j/AAD+//3/AQD/////AgACAAsA/v/5//n//v////j/+//5//r/+v/6//r/
+f/7//j///////n/+f/+/wAAAAAEAPj///8CAAMA/v/6//n////+//3/AQD/////AwD9//z/BQD9//n//f8FAP3/AgD4/wAABgD9/wQAAQACAAIACgADAAkA
BAD9/wIAAQAGAAsAAgAHAAAAAwAAAAcACwACAAoACgAKAAIACgAKAAoACgAKAAoACgACAAIACgAKAAsAAQAEAAQABgD//wEAAgD+////AAADAAEAAgD6/wIA
+v8DAAEABwD///j/AwD6/wIAAgACAAMAAAAHAP//+/8GAPv///8HAPn/AgACAAIAAgACAAIAAgD6//r/+f8DAAAAAAD9//7////8/wEA/v8BAP7/+P/+/wQA
/v/5/wMAAQD+/wMA/////wgA/v8BAAEA/v8DAAIA/v/5//v/+v/6//r/+v/6/wIA+//5//v/AQD7/wEAAgACAAIAAgD6//3/BAD9//r/+v/6/wIAAgACAAMA
+f///wIAAwD9//7/AAAAAPv/+f/7//r/+v/6//r/+v8CAPr/+v/6//r/+v/6//r/+v/6/wIAAgD6//r/+v/6//r/+v/6//r/+v/6//r/+v8CAAEA/f8FAP3/
+v/5///////4//v/+v8CAPr/+v/6//r/+v/6/wIA+v/7//n///////j/+//5//r/+v/6//r/+f/7//j///////j/+//6/wIAAgD6//r/+v/7//j///////j/
+//5//r/+v/6//r/+v/6//r/+v/6//n//v8EAP7/+f/7//j///8HAPn/+//6//r/+v/6//r/+v/6//r/+v/6//r/+v8DAPj////+//z/BQD9/wIAAgD6//r/
AgACAPr/+v/6//r/AgD6/wIAAQD+/wAA9/8AAP7/+f/7//r/+v/6//r/+v/7//n//v8EAP7/AQD7//n/+/8BAPv/+f/7//n/AwAAAP/////4//z/+P///wIA
AwAGAAIAAQD+/wIAAwD+//n/+v/+/wQA/v///wgA/v/8/wUA/f8CAPr/+v8CAPr/+f/9/wQABQACAAIAAwABAAcA///4/wMAAgD6//r/+f/+/wMAAQADAAYA
AQD7/wEAAwAAAP/////4//z/AAD//wIACwAFAAUACwAKAAcAAAAGAA0A/P/+/wcAAQACAAUACwAJAAIACwAFAAUABAABAAAA9/8AAP7/+f8CAAMAAQAHAAcA
AAADAAEABgAEAAAABAAEAP3/AwABAAsABwAAAAcACwABAAMA///4/wQAAAAAAP7//P8EAP7/AQD+/wwA/v/5/wMAAgADAPn/BgAAAP//BAAAAP//AgADAP3/
/P8FAP3/AgACAAIAAQAGAAwA/v8AAAcACgALAP7/AQABAP7/AAD/////AgACAAIAAwD/////AAD//wAAAwABAPv/+P///wIAAwD+//n/+//6//r/+v/6//r/
+f8FAAQAAQADAAYAAAAGAAMAAQACAAIACgACAAIACwABAAQA/f/+/wgA/////wMA/v8BAPv//P8GAPv///8HAAEAAwACAAEABgADAAEAAwABAAMAAQADAAYA
AQADAAEA/v8DAAkACgAKAAIAAgD//wAA//8AAP//AAD+//n/AgD6//r/+v/6//r/+v/6//3/BQD9//v/+P8AAP7//f8AAAAAAwD5//v/+f/7//n/+/8BAPv/
AAD//wIAAwAGAPz/BgADAAcABgAFAAAAAAADAAEAAwACAAIA+v8CAAIA+v/6//r/+v/6//r/+v/6//r/+f/7//j///////j/+//5//r/+v/6//r/+v/6//r/
+v/6//r/+v8CAPr/+f/7//n/+/8BAPv/+P8AAP7/AgABAP/////4/wMAAQADAAAABwD+/wQABAAAAAQA/v/4///////4//v/+f/6/wIAAgD6//r/+v/6//r/
+v/6//r/+v/6//r/+v/6//n/+/8AAP////8BAPr//f8EAP3/+f/7//n//v8CAAIACQADAAYAAQACAAIAAgACAAEA/v8EAAYAAAD+/wQA/v/4//7/BAD+//n/
AgACAAIAAgACAAIAAgD5//3/BAAAAAQA/P/+/wAA//8EAAAAAAD///j/BwACAAIA/v8BAAMAAgACAPr/+v/6/wIAAgD6//r/AgD6//r/+v/6//r/AgACAPr/
AQD+/wMACQADAAcA//8AAP7/BAAEAAkACwABAAMACgACAAIACgAKAAoAAgACAAIAAgACAAMA/v8BAAIA/f8EAP3/+f8CAPr/+//5//7/AwADAP7//P8GAPv/
BwAHAAAAAwACAAIAAgABAAYACwAKAAoACgAHAAAABAAAAAgABgD8/wQAAgAGAAYABgAGAP7/BgAGAAYABgAGAAUACAABAAEACAAFAAQA+/8EAAIAAAAIAPz/
AAACAPT/AgAHAAYA/v///wEAAQAAAP7/+//7/wMA///+////+v/8/////f/6/////f8AAPn/AQD//wYAAgD1//7/AQAAAP3////9////BQAHAAIA/P8CAAcA
BQD//wUABwACAPz/AgAAAAIA/P8CAP///v8GAP7/BgD9////AQABAAAA/f/7//v/AAD7/wUAAQACAAMA/f/+/wEABwD9/////v/+//3/BwABAAAACQABAP3/
AgD///3//v/+//7//v/9/wgAAQABAAgA/f8HAAUA///9////AgD9/////v/+//7//v/+/////f/6/////f8AAPn//v/9//v/AwD8/wAA/P/6/////v/+////
+v/9/////f////3/AgAIAAQACAAAAAIABAD7/wMA/v/+//7///8CAPz/AgD///3////9/wAAAQABAP//BgADAPz/AgD//wUACAABAAEABwD9//7/BgADAPz/
AwAHAP7//v8GAAYABgAGAP3///8CAP3////9/wEAAQAAAAEA///9//7/BgAGAAYABgD+//7//v8GAAYA/f///wIA/f////7//v/9/wIA//8FAAcA/f///wIA
/f////3/AgAHAAUABwAFAAcAAgD8/wIABwAGAAYABgD+//7/BgD+//7/BgD+/wUA///9////BQAHAAYABgAGAP7/BgAGAAYABgAGAAYABgAGAAYABgAGAP7/
BgAGAAYABgAHAAUAAAABAAEABwAFAAYABgAGAAYA/v/+/wMA+/8EAPn/AgAEAPz//v/5/wAA/f///wUABwAFAAcABQAIAAAAAwADAAAACAAFAAcABQAGAAYA
BgAGAP3/CAABAAEABwAHAAIAAAAIAAUABwAGAAYABgAGAAYABgAGAAYABgAGAAYABgAHAP3/AAABAAEACAD9/wcAAgD9/////f////3/+f8AAAEAAQAAAP3/
///9////BQD//wIA/P8DAP7/BwACAAAACAD8/wgAAQABAAcABQAGAAYABQAHAAEAAQAIAAIA/P8DAAcA/v8FAAcAAgD9//7/AgD///3//v8GAAYABgAFAP//
+f8BAAgABQD//wYABgAGAAYA/v8GAP7/BgAGAAYABgAGAAUABwABAAEA//8GAAIAAAAAAAYAAwD8/////P8CAAcABQD///3///8FAP//BQAHAAIA/f////3/
AgD//wUABwAFAAAA+f8AAAgABAAAAAAAAQAHAP7//v/+//7/BgAFAAgAAQABAAgABQAHAAYABgAGAAYABgAGAAYABgAGAAYABwAFAAcAAQD+//3/+v/+/wcA
AgD9//3/+v////7/AwD7/wMABgD//wIA/f/+/wEAAAD9////BQAIAAIA/f8BAAEAAAABAAcA/f8IAAEAAQAIAAUA///9/wAAAQAAAAkAAAADAAMA/f/+/wEA
AAD9/wAA+v/9/////f8BAAAAAQD+//7//v/+/////f8CAAYABwABAAEAAAAFAAQA+/8EAAMA/P8DAAcABgAGAAYABgAGAP7//v/+//7/BgAGAAYA/v8GAAYA
BgAGAAYABQAHAAEAAQAIAAUABwD9////AgD8/wMA/v8HAAIA/f////7//v/5/wAA/P8BAAAAAgAGAP//AQACAP////8BAAEACAD9//7///8CAPz/9//8//v/
/P/7//v/BwAGAP//+//8//v////9////+v/9//3/+v////7/+//7/wMA/v/+/wYA///9/wAAAQD+//X/+//7//z////9//7//v/+//7//v8BAAEA+f/+//3/
+v////7/+//8/////f8CAP///f8AAAEAAQAAAPz/AAD4/wIABwAHAAEAAQAIAAUABgD+//v/+/8DAP7///8DAPz/AgD///3////9/////f///wIA/f////3/
AQAJAAAAAQD//wUABgD+/wYABwADAPz/AgAHAP3////9/wAAAQABAAAA/f8IAAIA/f8CAAAA/P8AAAAAAQAHAP3/BwD9////AgD9//7//v/9/wIA//8GAAMA
+/8EAAMA/P8DAAcABgAGAAYAAwD7/wMABgAHAAIA/f/9/wIABwD9/////v8GAAUA//8FAAgAAQABAAcABgAGAAcAAQABAAgABQAHAP3/BwAFAAgAAQABAP//
/v8DAPz////9//n/AAABAAEABwAFAP7//v/+//7/BgAGAAYA/v/+//7//v////3///8CAPz/AgD///3////9////BgAGAAYA//8DAPv/BAACAAAACAD8/wgA
AQABAAgABQD+/wYAAwD8/wIACAABAAEACAD9////BgD+/wYABgAGAAYA/v8GAAYABgD+//7//v/+/wYABwADAPz/AwAGAP7/BgAGAAYABwACAPz/AgAHAAUA
BwAFAAgAAQABAAgABQD//wUABwAFAAcABQD//wUA///9////AgD9/wIACAAFAP//BQAIAAAAAQAHAP3/BwAFAAcAAgD9/wEACQAAAAIABwD//wIA/f/+/wIA
BwAFAAcAAwD7/wUAAQACAAMA/f/+//r////+//3///8BAPn/AAD9////BQAHAAUACAAAAAIAAwD9//7/AQAIAAUA/v8GAAIA/f////3////9/////f8CAP7/
//8CAP3//v/8/////v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//3////8/wMAAwD8/////f/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//f////z/AwADAPz////9//7//v/+//7/
/v/9/////P8DAAMA/P////3//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v8GAAUA///8/wMA
AwD9/////v/+//7/BgD+//7//v/+//7////8/wMAAwD8/////f/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/f////z/AwADAPz////9//7//v/+//7//v/+//7//v/+//7//v/9/////P8DAAMA/P////3//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+/wYA/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/9/wEACAABAP3//v/+//7//v/+//7//v/+//7//v/+//3////8/wMAAwD8/////f/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7/BgD+//7//v/+/wYA/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7/BgAGAAYA/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//f////z/AwADAPz/
///9//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/BgD+//7//v/+//7//v/+//7//v/+/wYABgAGAP7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v8GAP7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v8GAAYA/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/AwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMA+/8DAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMABAACAAUA/v/+/wUAAgAEAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAPv/+/8DAAMABAAAAPn/AAAEAPv/+/8DAAMA
AwADAAMABAAAAPn/AAAEAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwD7/wMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMABAAAAPn/AAAEAAMAAwADAAMAAwADAAMA
AwADAAMAAwD7/wMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAQA///5////BQD+//7/BAACAAQA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA+/8DAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA+//7/wMA
AwADAAMAAwADAAMAAwAEAAIABQD+//7/BQACAAQAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMABAACAAUA/v/+/wUA
AgAEAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwD7//v/AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwD7//v/AwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAPz/+v8FAP7//v8FAAIABAADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAPv/+/8DAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMA
]=]},
    [10] = {name="Satisfying", data=[=[
UklGRsQfAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YaAfAAAAAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAgAAQAAAAAA
AQAAAAcABwAAAAEAAAABAAEACAABAAAAAQAAAAEAAAAEAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEA//8NAAcA8//w//j/BQATABcACQD8//T/8f/6////
AQAAAAUAAAABAAAA+f/6//r/AQAAAAEAAQAAAAEAAAABAP7//v8BAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAP//+////wEAAAABAAAA
AQAAAAEAAAABAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAP3/AAABAAAAAQAAAAEAAAABAP//+////wEAAAABAAEAAAABAAAAAQD+//7/AQAAAAEAAAABAAAA
AQAAAAEAAAABAAAAAQAEAAEAAAABAAAAAAABAAAAAQAAAAIA+P/x/wAABAABAAAAAQAAAAEAAAAEABcABQDs/wIADwD6/zQATAC1/5H/IQAzABgAXQD0/2b/
9/9nAP//+/8+AMD/vP9eADAAzP/9//D/vP8bAE0A8f/f/w4A+P8DADwAEADU/wAA6f/F/7D/Nf9P/wwBVwKfAfD/fv55/R7+/f8MAZkBzgEUAfr/YP/d/kT+
qv7h//8AqgGJAY8Adv/x/vr+Zf/b/0oAZABtAIwAbgABAKD/ef+H/83/FgAyADAAOQBGADMADgDW/5b/k//K/xUASABfAD8ACQDt/9j/wv/L/+f/BAAlADsA
KQAHAO//5f/c/+X/8f/6/wkAHAAdABkADAD1/9z/1v/l/wAAGgAkABsACgD3/+r/5//u//b/+v8GAA8ACwAHAAkABgD7//D/8P/5/wYACAAIAAgACAAGAPr/
8//5//f//P8FAAMACAAIAAkAAAD1/+z/8f8AAAwADgAIAAEAAgD///z/+v/8//f//P8JAAgABgD7//v/8f/3/wcACAAEAAgABAAFAP7//P/6//n/BwAIAAgA
CAABAP7/+/8CAAUABgD6//n///8EAP//AgAGAPz/AAAIAP3/+P/4//r/AgAJAAYA/P/8/wUACgAEAPv/+f/3//r/AwAEAAQAAwD1//n/AQD9//3/AwAEAAQA
BgAIAP//+f/9//v//v8EAAQABAAEAAQABQD9//n//f8AAAQABAAEAAQABAAEAAQABAAEAP7/+/8CAAUAAgD7/wIABQADAAUA/P/0//P/AAAGAAsACQADAAQA
9P/2//f/9v8BAAUABAAEAAQABAD8//z/+v/7/wIABAAEAAQABAAEAPr/9v/z//z/BQAEAAQABAADAP7/+//6/wIABAAEAAQABAADAPj/+P8FAAMABAAIAAMA
/v8CAPz/+P8FAAQABAAEAAQAAAD9//n/9v8AAAUAAwAFAAIAAQAGAAEAAgAFAAQABAAEAAQAAAAAAAAABAAEAAQABAAEAAAA//8FAAAA/f8DAAQABAAFAAEA
AgAFAAQAAwD//wIABAAEAAQABAAEAAQA/P/7//3//f8CAAUABAAEAAQAAwD1//X/+/8EAAQABAAEAAQABAD8//z/AAAEAAQABQAAAPv//v8CAAQABAAEAAQA
BAAEAAQABAAEAAQABAAAAAAAAAAAAAQABAAEAAUA/v8BAAEAAwAEAAQABAAEAAQABAADAAYA/////wIA//8FAAMAAAAAAAUAAwAFAP//+f/9/wEABQADAAQA
AAAAAAAAAAAAAAAABAAEAAQABAAFAP7//P///wIABAAFAAEAAgACAAEABQAEAAMA+f/8//7/AwAEAAQABAAAAAQABAAEAAIA//8CAAQABAAEAAQABAAEAAQA
BAADAPz/+//9////BQADAAUABAAEAAQABAACAP//AgAEAAQABAAEAAQAAgD//wIABAAEAAQAAAAAAAQABAAEAAQABAAEAAQABAAEAAAAAAAEAAQABAAEAAMA
9f///wUAAwAFAAQABAAEAAMA/f/+//z//v8FAAQABAAEAAAA/P8EAAQABAAEAAQA/P8EAP//+/8CAAQABAAEAAQABAAEAAQAAwAFAP3//v8DAP//AwAEAAQA
BAAEAAAAAAAAAPz/AAAEAAQABAAFAAIA/P/8//7/BQAEAAQABAAEAAQABAAEAAQAAAAAAAQABAAEAAQABQD+//3/BQADAAQABAAEAAQABAADAP3/AAD6/wAA
BQADAAQABAAEAAQA/P/8/wAABAAEAAQABAAEAAUA/f/9/wUABAAEAAQABAADAP3//P/7//7/AAACAAUABAAEAAQAAgABAP7//f8CAAQABAAEAAQABAABAP7/
AAD8//7/BQAEAAQABAACAP///P8AAAAAAgAAAPz/BAAEAAQAAAAEAAQABAAEAAQABAAEAAQAAgD//wIAAAAAAAQAAAAEAAQABAAAAAQABAAEAAQABAAEAAMA
AwAAAP//BAD//wAAAwAEAAMABAADAAQAAwAEAAMABAADAAAAAwAEAAEAAQAEAAMABAADAAQAAwAEAAMAAAADAAMAAAADAAMABAD//wAAAwAEAAMABAABAP3/
BAADAAMABAADAAQAAQD7//v//v8EAAMAAwAEAAMABAABAAEABAADAAQAAwAEAAMABAADAAQAAwAEAAMABAADAAQABAAEAAQABAAEAAQABAAEAAQAAwAEAAMA
BAADAAQAAwAEAAMABAADAAQAAwAEAAMABAABAAEABAADAAQAAwAEAAMABQAAAPr//v8CAAQAAwAEAAMABAACAPv//v8AAAMABAADAAQAAwAEAAIA///8//7/
/v8EAAQAAwAFAPv/8v/0//L/7/8EAB0AJQAWAPn/5f/V/+X/+P8PABwAJgAUAP7/8P/i/+T/7f8EAB0AJAAZAAMA7v/i/+f/9/8IABQAFAAMAP3/9f/0//b/
AAAEAAUABgADAAQAAgD8////BQADAAQAAwAEAAMABAADAAQAAQABAAQAAwAEAAQAAwAEAAEAAQAAAAMABAADAAQAAwAEAAQAAwAEAAEA///7/wEABAADAAMA
BAADAAUA///+/wUAAwAEAAMABAADAAQAAwAEAAMAAAADAAQABAADAAAA//8EAAEAAQAEAAQAAgAAAAEA/f/8////AgAEAAMABAADAAQAAwAEAAMABAADAAQA
//8AAP3//f8EAAMABAADAAQAAwADAPz///8FAAMABAADAAQA///7//z/AwAEAAMABAADAAQAAwAEAAMABAADAAAAAwAEAAMABAADAAQAAwAEAAMABAADAAQA
AwAEAAMABAADAAQAAwAEAAMABAADAAAAAwAEAAMABAADAAMABAADAAQAAwAEAAEAAQAEAAMABAADAAQAAwAEAAMABAADAAQAAwAEAAMABAAEAAQABAAEAAQA
BAAEAAQABAAEAAQABAAEAAQABAAEAAQABAAEAAQAAwAEAAMABAADAAQAAwAEAAMABAADAAQAAwAEAAMABAACAP7/AgAEAAMABAADAAQAAQABAAQAAwAEAAMA
BAADAAQAAQD9/wQAAwAEAAMABAADAAQAAwAEAAMABAD9//3/BAADAAMABAD///z/AwD//wAAAwAAAAMABAAEAAMAAAADAAQAAwAEAAMABAADAAAAAwAEAAMA
BAADAAQAAwAEAAEAAQAEAAMABAADAAQAAwAEAAQAAwAEAAMABAADAAQAAwAAAAMABAADAAQAAwAEAAMABAADAAQAAQABAAQAAwAEAAMAAwAEAAMAAAADAAQA
AwAEAAMAAAADAAQAAwAEAAMABAABAAMA////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//////////////////////////8AAP7/BwAPAPX/5P///xMAAQAAAPr/9v8HABIA/v/x/wEA/v8AAP7/AgABAP7/AAD//wQAAgAAAPv/+P8KAAcA/v//////
//////////8DAP///////wMA////////////////////////////////////////////////////////////////////////////////////////////////
//////////////7/AgACAP7////////////////////////////+/wIAAgD+//////////////////////////////////////////7/BQACAP7/AAD/////
/////////////////////wMA///////////////////////////////////////////////////////////7///////+/wEABAABAP//////////AwD/////
//////7/AQACAP7///////////////////////////////////////////8BAAoABQD1//D//f8AAAoABAD9/wAA/v/8////BwACAPv/9//5/wMABQD9//T/
AgAFAP7//////////f/6//3///////////////////////////////7/AAD+/wQABQD3//3/AAD//wAA/v8AAP3/BAAEAP3/AAD+////////////////////
//////////////////////////8DAP///////////////////////wAA/f8EAAQA/P/x//b/AQD9/wIAAQD+//z//v8AAP7/AgABAP7/////////AAD9/wgA
CAD9/wAA+v/8//7/AgABAP7/////////+////wIACAD7//D//v8JAA0AEAAMAPL/2P/Q//L/LQBCACoA7v/A/8H/6/8iAEUANgDx/7//x//0/yYAOAAiAPb/
1f/P/+z/EAAlACQAEADt/+H//P8AAP7/BgAEAA4AIgACAPn/3f8s/x7/hwCpAT0Bzv+j/qf+pf+lABoBCQHO/1H+y/5bAIABTAGp/2L+d/8UAdoA0v+E/6H/
Yf9r/6oA1wHxAOr+Zv6e/5MAnQCBAJEA5/+u/sT+WABJAecATgCb/wf/RP/o/z0AlADAAD8Aq/+c/7D/t//6/0IAPgAvACkA7P+t/8//HwAvABUA/v/r/9//
6v8cAEQAMADl/7P/yP/8/yYALgAlABAA4//e/ysAPgDd/6v/qP+V//3/0gACAWUAgf/s/hT/9v/BAAQBogB//+H+lv90AKUAgAD//1v/R//a/0UAhQCKABsA
t/++/9r/vv/K/wsASgBoAFIACwCt/47/vv8GAEgAVgAZAM3/z/8CACcALAAWANr/u//m/xEAKwAqABMA+v/r//j////3/+7/9////x4AUAAqAN3/xf/e/+z/
/v8wADwADgDQ/9z/HQAoAPz/9v/+//D/7v8KAAUA3//t/z8AbgAsALr/lv+y/9j/NQCeAHsAy/9y/73/GQAvAEUAJADT/7f/0f8KAEQASgD9/9H/6//r/97/
+v8ZABUADgAOAAYA9//m/9n/6f8MABsACQAIAAsAAADx//L//P/6//r/AgAMAAgA///9//n///8CAP/////+//r/AAAJAAsACQAAAPb/9v/8/wkABgD7//z/
BQAHAAAA///9//r/+//+/wQACgAJAP3/+P/4//3////+////AQD9/wIACQD+//r/+f/3//7/BgAIAAAA+//4//j/AQADAP3/AQD///X//f8DAAEA/v/7//r/
+//6//z/BQADAAEA/P/+/////v////7////6/wAACAAMAAIA+v/2//z///8AAAYA+//9/wIA/f8DAAYAAAD6////AgD8/////v///wUACgADAPr/+f/3////
CAADAPn/AAD4//j/BQD+/+3/7f8IAAoAAwD///j/8P8CABEA/P/s/+3/8v/+/w8ACAD6/woABADx//H/AwD6//j/CwACAP//CgADAPn//f8CAP///v////z/
BAAHAP7/BQAHAAUAAAD6//z/CQAFAP3/CQAKAAsABAD///z//P///wQACwAPAAcA+f/7//z/CQALAAkABAD6//7/DgAQAAsAAwDz//j//f8CAAkACgD7/wIA
DQAHAP///P/9//7/BQAKAAwAAgABAAcA/v8DAAsABQD8//v/+v8CAAwACAACAAkADwALAAoACwAIAAQACwAHAAoACwAJABIAHAAPAAcACAALAAUA/P/8/wEA
DQAOABAAFwAbAA8ACQANAA4AEwANAAsAEwAOAAsAGgAVAA0ADwD8/wkAIgAXABkAHwAbAB4AGwAVABcAKAAoABoAKgAtABwAHgAgABAAHwA4ACAAIAA0ACIA
JAAvABIAFwAqABgAEQAyAEEAOQA9ACQAGwA/AEUAEwAfADIAHQA8AFYALAAvADsA/v8DAE0AHgAOAEAA8P87AJsA5v9XAGIAeP+oAGoAPf/tADQARP9yAX0A
q/6pAc8Avf2CAvsABPwWBFUBkvJc/E8FvvxKA1ID+/L09jb+j+yv8Pr+LeuP9scd7RHGBDgUughv/gwOCgSY84YFjwB28CwKEA0i9Hr8lALe+1ULgw1y9/v8
8QNh7l78UBHn+Rb12QLw+VICRg+C7D/VYPesC3cNTxf3Aq/22xXFEd/yjfqu+/jpPgIFGvYFRQH2BD70qPl5CGn36+9KAUcA9vuiDXoLuvtaAAQBm/h4/0MF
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
IgDv/+3/5v+4/9P//f/U/9T/AADw/+//BQDP/7P/6P/e/8f/9//1/8v/4//v/8//1v/h/8b/2v/z/97/4P/v/87/0P/m/9b/z//X/9P/1f/X/8r/v//a/+T/
6f/q/93/6//v/93/3P/N/8D/2f/e/9D/0P/L/8T/4P/v/8z/zf/i/9j/6P/t/87/wP/W/9H/wv/c/8b/rf/a/+7/0P/d/+v/yv/M/97/yP/A/9//yP+z//z/
BADH/+n/8f+7/+T//v+1/8D/7v/H/9D////N/7D/7v/X/8D/8v/d/7X/7f/z/8j/5v/n/7j/0P/z/9H/3v/0/8v/1P8BAOz/0v/k/9P/y//s/+z/3f/h/9b/
1P/4////2v/g//X/7v/y//H/2//V/+v/6P/m//b/9v/i/+X//f/4/+v/7f/p/9z/9P/+/+D/7v8HAPD/+v8QAOj/7f8MAOb/1P8UAP7/3v8mABYA3v8PAA8A
2v8BABIA5f8PADEA+/8FACcA6P/s/yMAAQDy/yIACQD3/yAAEwD3/w8ADgD+/yIAIgD+/xAAGAD9/w4AGwANABcAHwAPABwAHQAMABQAIAAaACIAMgAiACIA
JgAUABgAGAAIABQAHwAbABsAJQAsACoALAApAB8AHwAqADIAHgAPAB4AHwAcAC4AIwATACwAPAA8AEoAPwAgAC0AMgAaACgAMQAGAP3/AAD+/wAA////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////w==
]=]},
    [11] = {name="Minecraft XP", data=[=[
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
YP+h/+kAYwDQ/+v/gQCk//D+RAB4ALL/GAC0ACwAOP+X/5cAd/+e/74AhgC2/73/agDN///+IgDNAJn/EQCfADIAHP+D/8UAvP+M/+4AeABz/5L/RAD8/+T+
UgAIAYb/vf+PAAoALP9p//4ACwBY//IAgQBZ/3X/RgBFAAL/ZgBCAX7/oP9WACEAPP9u/yABIgBH/60AXgBm/2f/QQB9ABL/XAAzAXv/ff9LABoAe/9U/wIB
GgBF/6oAVQBq/2v/SgCbAFn/JwAfAaH/d/8kACMAoP9+/+IATQAt/3YAVwBt/4v/NQCzAHT/EgDsAJP/S/8nACEA2/+X/+YAeAAt/zEAQACC/6X/LwC0AML/
4f+8AJ7/VP8TACUADwCx/5AAdQAo/wsAJwCx/+D/EgC2ANb/tP+MALn/Z/81ABQAYgCk/1kAdwBC//3/IgDQ/wkAAgCaAA4AUP+AAK7/mv8fAA8AiAC6/x0A
aQBb/8f/HQDu/08Axf+VABUAT/9QAMn/yv8bAAgAoQC7/8H/dgBh/8v/IQAYAGAArP9bADEAMv8yAPL/+f8WAAUAmQDP/5b/YwCh/9v/IgAjAG4Agf8+AEoA
Wv/z/ycADQAfANH/lgDr/2H/awDP/+//+f89AHIAnP/r/3UAcf/Y/ygANgAlAKj/ewD0/zr/PAAYAOb/+/8lAIoAiP+q/5wAkv/V/zkATAAiAHz/WQAyABH/
KwBNAO7/3v8hAJgAr/9o/9AAsf+u/zAAagAdAET/VABuAB//JgCBAPz/xv/d/8YAiv9M/8IA5P+p/yUAcwAxADf/QgCTABH/CgB1AB4AqP/a/9MAk/8b//8A
EQB7/wYAfwAvAAT/OgDRAAX/4f+uACQAl/+8/9cAnf8V/8sAHABz/wUAlgBDAPP+LwDZABP/4/+fADcAjf+t/9IAwP8O/9sAUACG/+n/dQA/APv+JADsAEH/
zv+9ADQAkP+V/8kAv/8c/7UAcgCH/9T/agA8ABX/BAABAUf/yf+eADYAhP+T/7cABgAk/6UAcwCD/9r/PQBZACv/8v/xAIv/uv+OACcAqf+B/2kAKAA//50A
eQCY/9P/IwBjAGz/2//fALX/qP9eABwAxf+G/zwAYgBS/2MAagCf/9P/8/9aAKb/y/+0AOv/qP8+APf/AACC/2UAegCD/zkATgDP/83/4/9RANz/uf+hAPf/
uf8cAO3/GQCZ/y4AggCn//j/PADT//P/u/9FAAwAsv9pAA4Axv/0//D/MgC5/wkAewDb/+D/IwDj/wEArP9UAEEAm/85AB4A0f/h/+X/TQDb/9H/dADt/8L/
DwD3/ygAqv8+AEUArf8DAC8A3//w/83/XgAGAK3/ZAAPAMH/6f8IAD4Ap/8KAHcAuf/N/zIAAQDt/7X/bAAOAIn/QAAuALz/2P8MAGYAp//V/5AA2v+o/yUA
GwD1/57/YABCAIL/JQBLAML/vP8NAHoAtf/I/5gA5P+P/xUAPQD7/5L/aABiAGn//f9uANr/r/8FAJQArP+f/6IABABx/xIAXwD8/3//YgB6AFz/7/+BAOD/
mf8NAKYAtP93/5wAFwBu/wkAawD4/27/SgCKAFr/wP+VAPH/jP8GAJoAsv9m/4YAOQBa/wMAjwDz/3L/PACjAG//uP+ZAAQAhf8MAJoA0P9f/4MAXABE//j/
iAAGAHD/IACZAIH/nv+gABYAeP8FAJAA4f9W/30AZABV/+v/jwAEAIX/GACnAI3/if+bABMAg/8JAHwA9v9o/2cAdwB5//L/dwACAIj///+WALH/l/+OACIA
kf8AAGsA+f9s/0kAbACM/+v/ZwAAAKT/+P+HAMX/k/9oACYAo//6/0YAEQCN/yUAcgCh/97/UQAGAMP/3/9iAPL/lv9UADIAwv/5/ysAIgCp/wUAYgDA/8r/
NwAPAOj/1P9IABIApP8uADIA1//z/wcANADZ/93/WQDZ/9X/IQAMAA4A0v8bAC0Arf8IACYA9//7/9n/OgDx/73/PwAFAN//BQAAADYAv//7/08Axv/0/xoA
DwD8/8b/PgAcAJ3/MAAZAOP/6P8BAFUAwv/X/2gA1//Z/xIAGgAQAKX/SgA4AIr/EQApAAEA1//3/2sAw/+3/2wA6v+0/wUAPwATAJP/MQBSAIb/BABEAA8A
wv/s/3sAxP+T/3AAHAC4//D/SgAqAHX/IAB6AJH/0P9fACkAt//V/4QA4f96/2wALAC2/97/TgA0AHX/8f+QAKP/xf9NADUAsf+7/3oAAwBV/1IAWQDB/9j/
QABTAGv/5v+hALb/pv9YAEoAu/+j/4MALQA8/zsAWQDD/7j/QABoAHT/vP+rALz/mP9KAF4AwP90/3wATAA8/0gAgQDU/6z/HwB7AIL/r//TAOr/jf8+AGIA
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
AwASABMA9f/Z//b/AwDy/wQAJQASAPH/+v8EAOL/5f8ZABoABwAIABUA7//V////DgD9/wcAJAAUAOP/9v8EAOb/8/8XACQAAwD3/wgA9v/Y/wIAFQABAAsA
FQAIAOH/4/8EAPr/9f8ZAB8A///z/wMA9v/k/wgAHgAKAAMAEgAJANj/5/8KAP////8VAB4A9//l/wUA9f/l/wYAHwAQAP3/BQAEAOH/5v8WABEAAwASABMA
9f/h//b/AwDy/wUAJAAPAPb/+f8FAOH/5v8WABEABAAJAAwA9P/i//X/BwADAAkAHwAGAOb/8P////D/8v8YABsACAAEAAYA9//X//v/FAACAAoAFwAGAOb/
6P8DAPr/9v8XABwABAD0//b/8v/h/wEAGQAHAAUADQADAOf/6P8BAAcAAQAXABcA+P/x/+//+P/q/wUAIAAQAAQABgD6/+j/5v8IAAoABwAXABIA9f/i//L/
/v/0/wMAJAAOAPf/9v/y/+L/7P8LABYACgADAAcA9f/h//b/BwADAAkAFgAKAPj/9P/2//T/+f8RABcACAAFAAIA8P/k//P/DQAQAA8AGAAFAPD/4//y//X/
+P8RABcABQDz//b/9f/t//j/EgAXAAgABQACAPH/4//1/wcAAwARABcABgDm//H/9v/0//j/FgAcAAYABgACAOj/5v/+/xcACAAHABgABQDn/+f/AwABAAIA
HgAVAPj/9P/2//H/5v8GAB8AEQADAAcA9f/i/+n/AQAGAAcAGwAYAPH/6f/2//X/8/8FACAACAD8/wcA9v/i//X/EwASAAIAEgATAPX/4f/3/wIA9/8KAB8A
BgDx/wMA+v/n//L/GQAXAAEAFAAHAOb/6P8CAAYA/P8QACAABQDq//r/+//v//L/IAAYAPX/AgACAOj/5v8IABIAAwAQABkA+f/i//H/AwD5/wEAJgAVAPj/
9P/2/+n/5v8GABgABwAJAAwA9P/i//X/CAADAAoAFgATAPP/7//3//P/+f8RAB8ACQD7/wcA9f/i//T/FAAJAAcAGAAFAO//5//7//n/9/8TAB0ACwD3//X/
8v/j//T/FAARAAQABgACAPD/5//6/wUABQAQABgABADz//b/9P/2//b/GAAXAAIABwABAOj/5/8DAA0ABAAIABgABgDm//H/9//z/wMAHQAWAPf/9P/2//H/
7v8GABcACQADAAgA9f/j//H/AgAFAAgAFwARAPj/9P/1//X/8/8EABgAEAAEAAYA+v/p/+7/BwASAAMAEgAMAPT/4//x//b///8KABYAEgD4//X/9f/u//P/
DQAYAAgABAAHAPb/4f/2/wcABAAJABcADgDu//D/9//z//n/EQAYAAQA+//+//X/7f/4/xMAEgACABMABwDm//D/+v8GAAQACAAYAAUA8//2//T/7f/3/xMA
EQAEAAYAAgDn/+j/AgAGAAQACAAYAP3/8//2//X/8/8FABcAEgD//wEAAwDn/+//BwATAAIACwASAPn/6//6/wMA8v8NABcAEgD3//n/+//y//n/CQAXAAkA
AwAHAPb/4f/2/wcAAwAJABcAEQD5//P/AADv//T/EgAXAAUA/v8JAPX/4v/1/w8ABAAJABcABgDn/+f/AQDu//X/HAAsAAIA6P/6/93/4v8FAC8ABAALABIA
9//U/+z/GwD9/xIAFAAXAOP/6v/5//v/9f8PAC0A+f8CAPf/AgDS//3/GQAIAAMAEgAQAOL/7v/3/wUA9/8eABMAAwDy//L/9//h/wYAFwAbAAMACQAFAOX/
5f8EABIA9/8UABoAAwDj//P/+f/x//7/HAAfAPL/AQD4/+b/4/8JACIABQAGABcA///X//T/BQACAP7/IgARAOv/7//+/+z/8/8GACMABgD3/xUA8P/i/+j/
GAATAAQAGQAYAOH/5//5//7/9/8EAC8A9v8AAPf/8//n//D/GgAQAPf/FgAKAOP/4//x/xAA8v8PACQA+f/x//j/AQDt//D/HwAVAPb/EgAEAO7/4P/+/x0A
8f8QACMAAgDk//L/BgD2//T/HgAVAPf/BwD0//7/2v8EABgA/v8QABYA///g/+3/BgAEAPX/JgAQAAQA9f/4//z/4/8NABUADwD5/w4A8v/i/+P/EwAIAP7/
IAAGAPT/4/8DAPX/9/8GACMABwDz/wcA9v/v/+X/GgAFAAEAEgAKAPX/4v8CAAIABAAFACAAAAD3////9v/6//H/IAALAAUACgD+/+7/7f/3/wgABwAFAB8A
+v/6/+v///8AAPT/EQARAPz/AQD+//T/7f/1/yAABAAPAAkA/v/v/+3/+P8EAAEAFAAXAPr/9v/v/wMA8P/1/yAABQADAAQAAADu/+z/BQARAAAAEAARAPX/
9P/x/wEA9v8CAB4AEAD9//f/+P/y//L/AgAfAAUADwAJAPf/5v/x/wcA/f8BACQAEADv//b/8f/2/+7/EgAVAAAAAwAFAPP/5P8AABAAEQAAABkABQDk/+b/
AQAAAPT/FQAbAAEA9f8HAPL/7f8AAA8ACQD4/xEADQDj//P/BQABAAQADAAhAPP/8v8CAPH/8/8CAB4ADgABAAgABgDi//T/AwAQAAgABQAbAPD/5f/4/wQA
+v8HABwAEAD1////AQDo//j/BgAXAAEAAQAUAPD/5f/4/wQAAgAGABgAFwDm//z/+f/y//H/BwAjAAUAAwAEAPT/3//7/wgACQD+/xcAEQDj/+7/+f8AAPP/
FgAYAAgA9f8AAPT/4/8BAA8AEgD//xIABADl/+3/AgD+//b/DwAVAAMA6P8BAPj/8f/+/xAAEAABAAUA///n/+P/DwAHAAcAEwAWAP//4v8CAPj/8P8DABUA
DwD///T/CADw/+n/DgABAAUAAAATAP//4/8BAAMAAgAHABQAEQDx//H/BwDt//b/EAAUAA8A+f8GAPr/5P/5/wMAAwADAA4AEwDv/+r/BgD2//3/EQATAAkA
9P8AAAAA6f8AAAQACwADAAYACwDx/+3/AQADAAQACQARAAUA7//6//f/8v/+/xEADwACAAMAAwD4/+n/AAADAAQAAQARAAQA6P/4/wUA/v/1/xEAEAD+//L/
///5/+//AwAOAAYAAgADAAEA7P/y/wUAAgADAA0AFgADAPD/AAD5//D/BAAVAA8A/v/9/wcA8f/w/xMABgACAAUAGAD+/+T/AAAFAPX/AQAWAAYA9//0/wgA
8P/x/xIACAD9//7/DQD3/+r//v8OAPT/AgAVAAgA8f/w/wgA9P/3/w4AFwABAP3/DQD3/+j/BAASAAAACQALAAoA8P/x/wcA9f/+/w8AFgD6//X/BQD//+j/
BAARAAIAAwAHAAYA4v/z/wUAAgD7/w8AEgD9//L///8CAO//BAAUAAkA/P8AAAAA6f/2/wgACAAAABEAEAD///H/AQD///b/BAAOAAsA8/8AAAAA8v/2/wkA
DwACAAMABAD3/+r//v8GAPz/AgAVAAcA9v/2/wUA9v/1/xEADwACAAMAAwD4//H///8MAAEACAARAP7/8v/2/wYA/v/2/xAAEQD9//b/BQD3//L//v8RAAgA
AgAEAAMA+P/x////BAABABAAEQD+//H/+P8BAPD/AwAVAAcAAgAEAP//8v/2/wkACAAAABAACQD+//L/9/8FAPn/CAAUAAkA/P8AAAAA8f/2/wkACAACAAQA
AwAAAPH/+P8DAAMAAgAQAAkA9v/x/wAAAAD0/woADwACAAMABAAAAPH/9/8EAAIAAwALAAQA+P/w/wEAAAD0/woADwADAPf//f/+//X/9v8RAAgAAQAEAAMA
+P/w/wAAAwADAAIADAD///P/8v8AAAAA9P8SAA8AAgADAAMA+P/x////DAABAAgAEQD+//L/9v8GAP7/9v8QABEA/P/3/wQA+P/w/wMAFQAHAAIABAD///H/
9/8FAP7//f8RABAA9//x/wAAAADw/wIAGAABAP7/BAADAPf/9f8RAAgAAAAJABAA9v/y////BQD1/wEAFwACAPD/AAAAAPH/9v8QABEA+P8IAAgA9v/y////
BAD6/wYAFgADAPH///8FAPb/9f8RAAcA+v8EAAMA+P/w/wQAEgD8/wIAFwACAPH///8FAP7/9f8QAAkA9P///wQA+P/v/wUAEQABAAQACwAAAPH/9/8FAP7/
9f8RABEA9f/3/wUA9//w/wMAFgAGAPr/BAAAAPH/+P8DAAMAAgAHAAoA9P/3/wQAAAD4/wMAFgAGAPr/BAD///L//v8RAAgAAgADAAMA+P/x////BAABAAgA
EQD+//L//v/9//b//f8SAA8AAgADAAQA9v/2//3/AgAEAAIADAAAAPH/+P8DAAMAAgAPABIA/P/2/wUA9v/2/wUACgAEAAIABAD///H/+P8DAAMAAgAIAAkA
9v/x/wEA9//2/wQADwAJAAAABQD+//L/9/8EAAIABAACAAQA///y/////P8CAAQACgAEAPr//P////H/9/8EAAIAAwADAAQA+P/x/wAAAwADAAIABwAKAPX/
9v8GAPX///8DAA8ACQD4/wYA9f/2//z/AgADAAMAAgAEAPb/9v8FAAIABAADAAwAAADw/wEA///y//7/CQAHAAIAAwAEAPb/9f8FAAEABQABAAkABQDv/wEA
///y//7/CAAJAP3//v8GAPX/9v8EAAIABAACAAQAAADx//j/BAD7/wMACgAMAPb/9f8GAPb/9f8JAAcAAgADAAMAAADx/wAABAADAAIABwAKAPT/9v8FAPb/
9f8JABEA/f/2/wUA///x////BAADAAIABwAKAPX/9v8GAP3///8EAAwA///1/wYA/v/y////DAACAAQAAgAFAPb/9v8FAAIABAADAAwAAADw/wEAAADx//7/
CAAJAP3//v8GAPX/9/8EAAMAAgAHAAkA/v/y////BAD7/wIABwAJAPX//v8GAPb//v8FAAIABAACAAQA///x////BAACAAQAAgAFAPb/9f8GAPX//v8FAAIA
BAACAAQA///x////BAACAAQAAgAFAPb/9v8FAP7//P8KAAYABAD+////AQDw/wAABAACAAQAAgAFAPb/9v8FAAIABAACAAQA///x/wAAAAD4/wAABAACAAQA
AgAFAP7/9v8FAAIABAACAAQA///x////BAACAAQAAgAEAP7//f8GAPX/9v8EAAIABAACAAQA///x//f/BAACAAQAAgAFAP7//v8FAAIA/P8CAAQAAgAEAAIA
BAD2//7/BQABAAQAAQAFAP3/9v8EAAIAAwADAAMAAgAEAAIABQD+//b/BQACAAQAAgAEAP//8f///wQAAwADAAMAAwD7//r/BAD+//7/BQACAAQAAgADAAMA
+/8DAAMAAwADAAMAAgD9//b//v8FAAIABAADAAMA+/8EAP//8f///wQAAgAEAAIABQD2//b/BQACAAQAAQAFAP3/9/8DAAQA/v/+/wUAAgAEAAIABQD2//b/
BQACAAQAAgAEAP//8v/+/wYA/f///wMABAD+//7/BQD6//z/AgANAP7//v8EAPz/9//+/wUAAgADAAMAAwD7//r/BQD+//b/BAAMAP7//v8EAAMA9//9/wYA
AQAFAAEABQD+//b/BQACAPz/AgAEAAAA+f8AAAQA+/8DAAMAAwAEAAIABQD2//b/BQACAAQAAgAFAP3/9v8EAAMA///8/woABwD7/wIABAD+//7/BQACAAQA
AgAEAP//+f8AAAQAAwADAAMAAwADAAIABQD+//7/BQACAAQAAgAFAP7/9v/9/wIABAACAAQAAgD8//r/BQD+//7/BQACAAQAAgAEAP//+f///wQAAgAEAAIA
BQD+//b/BAACAAMAAwADAAMABAACAAUA/v/+/wUAAgAEAAIABQD+//7/BQACAAQAAgAEAAIA/P8CAAUA/v/+/wQAAgADAAMAAwD7//v/AwADAAMAAwAEAAAA
+f8AAAMAAwADAAMAAgD8/wIABQD+//7/BAACAAMA+/8EAAAA+f8AAAQAAwADAAIABAD2//X/BgD9//7/BAACAAQAAgADAAMA+/8DAAMAAgAEAAIABQD2//b/
BAACAAMAAwACAAUA/v/+/wQA+/8DAAMAAwAEAAIABQD+//b/BQACAAQAAgAFAP7//v8FAAIABAACAAMAAgAEAAIABQD+//7/BQACAAMAAwADAAQA9v/+/wUA
AgAEAAIABQD+//3/BgD9//7/BAACAAMAAwADAAQA9v/9/wUAAQAEAAEABQD9//b/BAACAAQAAwADAAMA/P8CAAQA9v/+/wUAAgAEAAEABQD+//b/BAACAAQA
AwADAAIA/P8CAAUA/v/+/wUAAgD8/wIABAD///n///8EAAIABAACAAUA9v/+/wUAAgAEAAMAAwADAAIABQD+//7/BAACAAMAAwACAAQA/v/+/wUAAgAEAAIA
BQD+//7/BQACAPz/AgAEAAIA/P8CAAUA9v/2/wUAAgAEAAMAAwADAPv/AwADAAMAAwADAAMAAwADAAMA+/8DAAMAAwADAAIABAD///n///8EAAIABAACAAUA
/v/+/wUA+v8EAAIABQD+//7/BQACAPz/AgAEAAIABAACAAUA/v/+/wUAAgADAAMAAwADAAMABAAAAPn///8EAAIABAACAAUA/v/+/wUAAgAEAAIAAwADAPv/
AwADAAMAAwADAAMAAwACAAUA/v/+/wUAAgAEAAIAAwADAPv/AwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAPv/AwADAAMAAwADAAMAAwADAAMA
AwADAAMAAwADAAMAAgAEAPb//v8FAAIABAADAAMA+//7/wMAAwADAAMAAwACAPz/AgAFAP7//v8EAAIAAwADAAMA+/8DAAMAAwADAAIABAACAPz/AgAFAP7/
/v8EAAIAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAAMAAwADAPv/AwADAAIABAACAAUA/v/+/wUAAgAEAAMA
AwADAAMAAwADAPv/+/8DAAMAAwADAAMAAwD7/wMAAwADAAMAAwADAAMAAwADAAMA+/8DAAMAAwACAAQA/v/+/wUAAgAEAAIAAwAAAP//////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
///////////+/wAA/f8EAAQA/f8AAP7/////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////+/wAA/f8EAAQA/f8AAP7/////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//////////////////////7/AAD9/wQABAD9/wAA/v//////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAA
]=]},
    [12] = {name="Aimbooster", data=[=[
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
4v9q/+7+a/75/aT9Zf1D/S/9Gv0W/Tj9ff3Y/Tf+qf4X/5j/DQB0AOsASAGYAcwB2gHKAaABcgE+Af0AuwB9AEAAAADB/4n/Rf8g//v+8v7U/qf+h/6I/oD+
cv54/m3+WP5I/kz+Z/5y/oH+hv6P/r7+7v5B/5X/1/85AJQA/gBtAfEBWAKpAgEDLwNaA2sDTAMPA8kCTQLjAVABpAD1/yv/iP7y/Wv9/vyo/Gz8Wvxi/LH8
D/1z/fH9gf4E/6b/QQDBAB0BWgF/AZgBkAFmASABuQBFANX/Yv/v/mz+Cf7D/Yr9av1e/Wv9f/2s/fP9QP6J/s/+Df8+/27/o//E/8v/wf/A/8v/uf/A/9T/
4/8GACcAUgCIAM0AEgFPAY4BugHaAegB+gHxAcABhwEoAbgAQAC3/yr/k/4U/p79Nf3f/Jz8cvxf/HT8o/z2/ED9oP0j/qD+KP+p/xYAdgDUACEBZwGnAckB
2gHZAc0BtwGnAYcBYQE/ARwB6wC8AJoAaQArAOr/rP9n/yX/5f6h/lX+FP7e/aj9cP09/Sf9Dv0P/SH9Qf10/bf9BP5p/uH+SP/E/0EAtgAsAaMBCQJTAp0C
1AL9AhMDDgP6AssCkgJHAu0BkwEgAasAPQDQ/13//P6x/mX+J/76/eL9x/3B/dX9+f0t/mr+rP76/jv/kP/l/yMAbQCYALUA2QD0AAEBAgHxAN4A0AC1AI0A
bQBYAEcAMQAZAA0A/f/u/9//4P/m/9z/1f/L/7r/sv+x/5//jv9+/3X/f/+I/5j/sP/K/+7/EAA3AFsAiQC/AO8AGAEwAU0BYwFtAV0BRgEeAeUAnABPAAsA
z/+D/zj/B//W/q7+o/6h/rn+3P4M/0X/i//Y/ywAfgDAAAMBQQF2AZUBsQHCAcEBqQGBAVsBKgHmAK8AdAA4APL/qP9m/yz/+f7H/qH+fP5x/mP+af53/on+
o/7K/vX+Jf9d/53/3P8dAFAAhwC6AOQAEAEtAT0BPQFGATgBKQERAfAAyACRAFwALgDy/7z/kf9s/1D/K/8T/wD/+f70/vn+BP8U/yP/Pf9h/3r/k/+s/7//
xf/M/9r/3f/b/+P/4v/b/8//yv/K/83/1v/h//H/AAAZADUAUQBpAIMAlACrAMEA0gDaANMAyAC6AKsAhwBdADcAEQDp/8X/pf+N/2v/U/9F/z//NP89/1P/
Zf+I/6v/1P/4/xwAPgBYAHEAewB6AHQAaQBJACQABADf/7r/oP+N/3b/bP9n/2//hv+j/8//+/8wAGYAnQDLAOgABwEVARIBBAHiALoAhwBRABsA4P+i/2r/
Nf8U//7+9v79/g//NP9g/5n/0v8TAFsAlwDJAPUAEwEjASQBHQEFAd4AtQB+AEoAEQDh/7r/k/97/3T/df+G/53/xf/4/yAAWACSAMYA6gAHARUBEgEJAe8A
zACfAG0AMAD2/8H/kf9q/0r/Ov82/0D/Vf93/6n/1v8JAD4AZQCVALYAwwDQAMkAuwCcAHgAUQAjAPb/zv+l/4X/cP9l/2X/cf+O/6v/1P/+/y8AWwB8AJkA
sQDCAMEAuQCkAIQAYgBAABYA8v/J/6r/kf+D/4T/h/+c/7T/2//4/yIASQBsAJAApwC3ALwAtwCmAI4AbwBEABoA8v/K/6f/hv9v/2v/bP9y/4z/rP/O//b/
HgBKAG4AlQCvALsAwgC6AKcAjABpAEYAHwD0/8r/of+B/2//Y/9m/2v/fv+a/7v/3v8JADUAXQB8AJYArgC/AMAAuwCvAJkAgQBjAEMAJQADAOr/0v/B/7j/
u/++/8v/4v/1/xoAOwBXAHcAjQCnALIAugC7ALEAqgCLAHgAXQBBACcADgD0/+T/2P/M/9H/0f/d/+r//f8QACYAOABGAFkAagBqAHEAcgBpAFwASgA8ACoA
HAAIAPv/8P/k/+P/4//i/+//+v/+/xAAHQApADYAPwBGAEwATgBKAEYAPQA0ACgAGgAVAAgA+v/z/+//7//v//P/+f8CAAwAFwAmAC4AOABCAEcASwBDAEMA
OgAyACcAIQAQAAcA+P/s/+n/5v/j/+n/6//w//n/BwAOABYAJwAuADYANwA3ADoANQAuACMAFwARAAMA+v/0/+f/5P/d/9r/3P/a/+H/6P/v//7///8HAAkA
EgATABMAFgAaAA8ACwADAPv/9P/o/+H/1//V/8//0f/R/9P/2P/l/+n/8v8EAAsAEAAZACEAKAAnACcAJwAfAB4AFwAIAAEA+f/x/+j/4//h/97/3f/h/+j/
7P/3//r/AAALABEAFwAXACAAHgAiAB0AHQAVAA4ACwADAAAA8v/0//P/7f/q/+v/7//q//f//P/8/wAAAgAGAAUABgAFAAgABQACAAQA/f/3//b/8P/v/+//
6//r/+r/5f/s/+3/8P/0//T//P/6/wEABAACAAQAAgAGAAUAAgAEAP7/AAD7//X/9v/1//L/9P/0//T/+P/2//n/+//8/wIABwAHAAsACwALAAsACwAMAAkA
BgAFAAQAAQD///3/+v/7//v/+//8//n/+P/8//r//f8EAP7/AQAHAAcACQAGAAgABQADAAMAAwADAPv//f8AAP///v/+//3///////////8AAP3//v8AAAIA
AQADAAIA+v/+////BAABAPv////9//////////////8AAP3/+//+/wEAAwAAAP3//P8EAP///////wAA/f/7//v//f8AAP3/////////+//7//v//P8BAPz/
AQABAAAABQAAAP/////9/wAA/f////////////v//v8CAP3//P8FAAAA/f8EAP3///////3/AAACAAQA/f//////+/////v/+//7//v//P8BAPz//f8CAPr/
AAADAPv/+v8BAAQAAQD/////////////+///////+//7/wMAAwD///////////v////7//v/+//7//v/+v/9/wAA//8AAP3//v////7//f8AAP3/+/////v/
/f8AAP3/////////+//7///////7//v////+/wAA/f8AAAAA+f/+/wAA/f/+////+//7//3/AAABAP///////wEABAABAP7//f8AAPz/+/////z//v8CAAAA
/f8CAAIAAwD7////+//7//v/+//7/wEABAABAP/////7///////7//v/+//+//3/AwADAP///f/6//7//v/+/wAA/v////7//v////7////+////AgD///7/
///+/////v////7////+/////v////7////+/////v////7/AAAEAAAA/v////7////+/////v////7////+//7////+/////v////7////+/////v///wIA
AwD+/////v////7/AQABAP7///8CAP///v8DAAIA///+/////v////7////+/////v////7////+/////v////7///8CAAIA///+/////v////7//v////7/
///+/////v8AAAQAAAD+/////v////7////+/////v////7////+/////v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7/
/v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+//7//v8=
]=]},
    [13] = {name="Zelda", data=[=[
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
LgBwAKMA0gDfAO0ADgEMAe0AtwBtAA4Avv91/yz//v7f/sD+w/7S/vD+Av8i/1L/k//V/w0AUACaAN8A+gANAQQB/gDzAL8AgAA0AOP/k/9O/xD/2P67/qn+
rf7Q/u/+D/8y/2z/mv/O/w8ATwCEALsA4QD8AAIBFQEcAQEB0ACPAEwA8v+v/27/Pf8g//3+4/7d/uz+7/7y/g3/Pv9//8D/+/8uAHAApQDNANoA7wAFAQUB
7ACwAGQAEwDO/5D/Tf8f//7+7v7v/vL+Cv8f/z7/bv+l/9r/DgBaAKIA0ADtAO8A8ADrAN0AsgBtADEA4/+e/2D/Kf8A/93+zf7a/u7+D/8v/0//b/+a/87/
EABMAHoArADQAO0A7wDzAAEB8gDAAH8APADt/7D/eP9R/yr/Av/z/u7+7/76/gv/Hv9K/3//v/8AADwAawCcAMAA1ADjAPQA/gDcAKEAWgAPAM7/m/9g/yz/
FP8B/wL/E/8r/zr/Tv95/7D/4P8MAFwAnQDAANQA4ADUAMsAuwChAHAALgDw/67/ev9D/x3/Av/+/gD/CP8r/07/WP9z/6P/1P8KAD8AfACgAL8A1QDfAN8A
5wDaAKoAdQA8AOz/v/+T/27/RP8c/wv//P4M/w7/Hv8//2L/k//P/wQAMwBrAJwAvQDKANQA6wDuAMwAkQBNABQA3/+j/3L/T/8u/x3/H/8q/zz/Sv9e/4L/
tP/i/x8AXACMAK0AugDCALoAsACsAJEAXwAqAPD/uf+E/1L/Lv8a/w7/Ev8k/zr/TP9Z/3L/pP/T/wMAMwBjAJEAqwC8AL8AygDRAMEAmwBsAC8A8v/E/5r/
b/9P/y//Ef8P/w7/Gv8r/z3/a/+b/8v/+/8rAFoAjACtALIAxADQAM0ArAB6AEwADwDa/6P/fv9f/0L/M/8t/zP/Q/9T/27/j/+x/+T/GQBQAIEAlACgAJ8A
nwCgAJQAgABbACMA8//D/5L/bv9P/zn/L/8u/zv/S/9b/2r/fv+p/9X//f8vAGEAfgCWAJ4AqwCwAK8ArQCMAFoAJADx/9D/o/9//1P/Mf8j/x7/H/8q/zP/
Tv9u/53/1v/+/yoAVACAAJQAowCxAK0AsgCcAGsAOgAEANn/sf+J/2P/T/89/z//Sv9U/2L/c/+N/7P/4v8cAD8AXwB8AH8AhwB/AIAAewBsAEQAHQD2/8n/
oP9+/2P/U/9O/1D/Tv9c/1//bf+I/6//zv/7/yAAQgBxAIMAkACOAJMAoQCQAHYAUAAjAP7/1f+p/3//Xv9C/zP/Lf80/0D/Sf9f/3//qv/d//7/KwBQAG8A
jACbAKAAnwCdAH8AXwA1AAkA3/++/6D/ff9k/1n/U/9f/2L/dP+C/57/wv/0/x8AQABaAG8AgQB+AH8AfwB1AF8APwAfAP//4P+7/43/e/9q/1//Xv9r/2//
cv+D/57/wP/f////HwA/AGAAewCDAIgAjwCPAIUAbwBQACsA/f/h/7r/jv9v/1r/Tv9H/0//T/9Z/3D/jf+0/9//AwAwAE8AbAB6AIQAhwCPAIwAbwBPAC8A
DwDk/7z/pf+O/3T/af9j/2//e/9//4z/qf/O//D/DgAwAEsAXABgAF8AXwBfAF8AVQA/AB8A/v/g/73/pP+O/3//c/9x/4H/ff+D/5P/qv+//9////8fAEAA
XABqAHwAgAB9AH0AcwBdAEgALwAIANz/vf+d/33/Z/9d/13/XP9o/3H/jP+j/7r/4v8NAC0ATQBiAHkAfwB8AH4AeQBqAE4ALQANAO3/zf+s/5j/if97/3//
e/+D/4v/nf+w/9n/8v8NACkAPQBOAFAAXgBUAF0AXgBSAD4AGwACAOz/0f+9/6D/kf+M/47/jf+N/5j/ov+v/83/6f/7/x8AOQBMAGMAbQBuAGwAbgBpAFIA
PQApAA4A7f/N/63/jP98/3P/av9z/3z/if+Z/6z/zv/s/w4AIQA9AFIAYgBiAFsAXgBcAFMAPAAhAA8A6//S/73/oP+Z/4v/jv+L/5L/nP+s/8L/3P/y/wAA
GQApADkAQQBPAEEARwBQAEgAMwAcAAIA7f/Y/8H/sv+g/57/kP+Q/57/oP+v/7b/z//o//3/GQAsAEMATABZAF4AXABeAFkASQA5AB8A+//q/8z/sf+d/4v/
g/96/4v/jP+Z/6j/vv/R/+3/CQAcADsASABaAFMAUgBbAFoASQA5ACIADgDs/9j/yf+x/6D/nP+d/53/nP+p/7n/zP/j//D/AgAQACMALAAxAD4APQA9AD4A
OgApABkAAQDw/+L/zP+8/7P/p/+e/5z/qf+t/7D/wf/Z/+j//f8TACAAMgA9AEgATwBLAE8ARwA/AC0AEQD9/+j/zv+3/6r/mP+M/5H/nv+c/6j/sv/A/93/
8v8BABkAKQA6AD0APQA8AEkAQwA4ACoAGQAJAPL/3f/J/7j/rf+h/6f/r/+r/7n/wf/Q/+L/7f/4/wkAGgAdACgALwAsAC4ALAAuACIAEQABAPn/6f/Y/8z/
w/+3/67/q/+y/7z/wv/M/93/7//3/woAGAAqAC0AOAA3ADwAPgA9ADIAIAASAP3/5//a/8f/vv+4/63/rP+y/73/wf/N/9j/6f/5/wkAEgAdACkALgAsAC4A
LAAuACkAHAATAAgA+v/n/97/2f/M/87/zP/O/8v/0v/d/+n/7f/5//3/CAAOABgAHwAcAB4AHQAdAB4AGQANAAIA/P/z/+f/3f/d/9L/yv/S/93/3v/b/+L/
7f/5//3/CQAOABgAHwAcAB4AHQAdAB0AHQATAAcA/v/x/+3/4f/c/9v/yv/S/93/3v/b/+L/7P/x//3/AAAPAAsAEQAeAB0AHQAdAB4AEQALAA8AAAD9//H/
7P/u/+X/4v/b/+L/7v/t/+3/7P/4////+/8CAA4ADQANAA0ADQANAA4ADAAOAAkA/P/9//7/+f/s/+3/7f/t/+3/7P/u/+z/8f/9//3//P8BAA4ADAANAA0A
DQANAA4ADAAOAAkA/P/9//7/+f/s/+3/7f/t/+3/7f/u/+z/8f/+//z//v/8/wEABgAMAA0ADQANAA0ADAAOAAkA/P/9//3//f/9//3//f/9//X//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3/
/f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9//3//f/9/w==
]=]},
[14]={name="Bell",data=[=[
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
Cg6qAjn5
]=]},
[15]={name="COD",data=[=[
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
AwD1/wwA/f/+/wMA+/8IAAgA9v8CAAAABAADAAAAAAABAP//AAD+/wIA/v/9//3//////wIA+f8BAAEA/v8AAAEA//8BAP//AQABAP7///8CAP7/AAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAA=
]=]},
[16]={name="F-Style",data=[=[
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
cwAiAHb/Uv+H/0H+3P0G/gX+SP6W/UH9SP5F/6T/l/9c/j792P3Y/hD++vyN/Sn+r/7R/ZP9oP2//MH9qP6i/vz+agCeAGn/qf7o/o//Sf9n/5f/RwDE/xz+
bP4Q/9//lwCr/57+AgAfATwBKgFy/1T+YP0c/jb/if8PAI3/jQA0AMz+Pf7C/eX9Mf42/7//jv5o/Vj9mP0t/or9zf3//oH+Pf5i/Yf9yf3E/EH+s/1+/en+
vP5l/qP9Z/0//eP7dvzJ/fD9tP7C/q7+3/5h/vb9YP2H/Gf8ef1j/6UAqv+n/xT/Wf7p/rD+LAAcACj/Qv9j/jL/tf7b/oT/mP5i/c39qv6BABkCRQFfADP/
FwCbAFMApf8e/4n/jQC4AR4CWwElAVEBuACwANkB9QKgAnwCWwJAAa4BlwGJAH//SgAIAcwAgAHlATMCUAJdAT4Aff9r/x8ASwFWAeMBVQI4AnEB+QDQAIAA
uwDdAXwCswJQA2cDuwIqAqABTQHdAEIABAAbAKEABAKzAskBcgGWAaMBiwEhABUAKgBYAOkAwf/c/8UACAFqAZQAngBSAbQBAwIKAbUAqwC/ALIAIAFPAYUB
pwH2ABkBwQAUAccAVADx/3r/tACwALkAnQCP/03/6v9uALEA7wALATUBLQEdAWIBUwFvAUQBAwEiAVEBnwEzAfkA7gAQAaIBUwH/ABYBbQHtAdIBFwHXAG4A
LgB4ANP/AgB4/zn/uv/x/8UAmADy//H/igDgALr/s/4V/0//IP+X/1//Gf+q/qr+vf50/cz9nP5P/on9tf1P/i3+u/6f/ov+I/4i/YX9ZP4T/4f+DP5R/pn9
P/7D/tX+0/7t/hD/Nv/N/14Azv8T/9j+4v7r/pb/dwC5AL4A4//o/jD+Pv7v/kT/u/8hAJEArwDVAFoA0v+o/9P/0AD0/y7/QP8aAJMAIQFiAUIAHf/b/pP/
IAAXAfUAiQB6AH0ARgFuAL3/UP9O/wAAHABdALH/Bf+G/wQAAQCj/9D+CP/3/x8ALgAhANn/mv/v/jr/zv9DAPYAtgA2ABoAgADBAGkA6P8h/zH/GP9J/+L/
YAAbAXIAzv9s/03//f8tAB8ASQAqACUATwAd/yX/J//y/jT/Lv+v/3//zP/3/z4AvABeAKIABgDQ/5UAFQFGAQUBUwFzABMAEgCZAGEBlgH3AFUACQCOAHIB
SwGdABIAvP9Y/2r/sP8TALf/+v9R/5r/YwAVAF7/lv8AABUAIgD8/j7/if/x/2AATQB1APf/wv9JAKQAlABVAMf/Jv8c/6j/oAAzAfIANgH8AMz/Sf8u/yAA
YwA0AFUAswBKAfkA0ADOAGAA+f8NABIAUACnAGMBeQEDAZUA1ACIARABPgHE/+n/AgG8AKIAbP+4/zIA2AAqAH4AR//sAfH92gOK/TTzOwdzCc8HPfXr5qQH
vw7mDakG8u6e+3376BDEDVL2Wf1KBFH/DfP6AvgBEwWCAoLp+fN08Gj5xhK7AAPzOf+I/Sn97/9ABHQHRQJdA873DPowBv8FkgSi/wz79v9dCmgKGQoWC48Q
+BUTBhP/Lv1XAln+afTV9dDwRvoVBIUICwfWBUkE3ACf/nn3Vfw6+4XwiO/F8u/7ugXWC74GZP7k+d/81//d/uH63Pg69872x/yhAIMBNAHd/x//Hfxq/Gj9
FP5h/dv5X/ch/GME7QWt/7/6jfnz9uD7oAW9BqwD9v+T+3b7zAGYBnwG0f8j+9r8YAAUAe0ApgM9BssEjv/h/HcAvwJnAYH9I/yj+w3/6AN9AmQAUfwN/NH9
Av/l+1j6/fvg++z9J/8TAar/Jf+4/sz68/lp+iL8DP5u/nL9yf8dBLUGzAaLAzwCMwEi/zr/A//t/90B1AMzBZsFMQVMBhwGRgQaAVEATP8I/rj9YgAfA6sE
LgU3A8UCPQHp/2z/Dv5a/ED9SwGXBMgEEgLWAKwBvgJa/6776fql+sH71f1x/kwA3gEWASABSgA3AZUCtP2e+Wv5tfocANEEawgVB0MDFAG7/+oCewSpBe4C
Yf+c/L3/XQbECPIKtAgwCM0GjwdGBr4CwP4e/ekAowPDBTQDBANlAxcDdwMPAXQBjf7I/oYASgBQA88CzgHe/yr/xADQ/+z9k/tg+/b9BwBm/lv9GwDsARcD
iwNfAu4AnP4u/gD/V/+N/6b9ev3+/ab+GwKXBJsCE/8O/6j+hf52//0A5wCbAHYBtwJRA0IBJQBfANv/OAAPABICmAKNAV0BZgE5AW0BTwD6/hb/sf/+ASQC
OgKBAe//fP4F/hQBRAF4AVEAOP/6/sn+sgBcADcApf69/vL95/vD+1z7uvzy/AD9Rf4r/nr+j//i/2UAvf+5/in9gfvh+8r7t/xh/ZT++v8r/27/Nv9C/5z+
XP64/0QAbf9t/kf/tf+SAbQA7f6p/Jb7N/5l/p3+CP1P/PP8N/xC/tH/Wf8u/hf98vzO/BP8WPzn+4T7M/wn/Nz8yP3h/ev9p/2s/Sf+Y/0t/R/9Ff17/Vj+
pv2H/d79Ef62/o78Gvw7/Gv9rf5S/o3+5/0y/2T/sf47/XL8Sfx4/Jb+N/+A/r79qP0g/jL+Gv5I/pX/LgDU/kL99/yj/X7/6/8c/7D+tf5V/23/3/40/5P/
IgBR/9v/7gB1AVICPgKbARkBZQJrAoAAiABSALX/tf8LAMIAegG3AFEBDgKgAp4DOgPfAiMAFf9UAeUARwFUAXQAxwDLAdkCAAOGATEBrwFZArQCcQE+AXcB
bwFbAsACbwPSA2UDAgM6Aw4DdAFyAToCWwIAApcBtQGkAf4AyQFCAu4BiAGeAUUCBwLgAekCYQJYAUcBrAAuAVYBLAHpAUQBRAGqARkCYgNhAoMBqwHYAh0E
jANgAmICuQFZATIB2ABKAQYBwQF7ArAC6gPtAyUCwv+d/zAAhQBu/6D9t/3x/V3/zv+Z/yYA3f+eAKgAlv8R/3D/m/9P/2v+IP/g/xz/0f/D//f/+wA7AYkB
NgFQAWAB3QGdATcCjQKqASsBPwDFAFkBSgK2AhcBCgG3AXMB5wH5AcIAMgDJ/8EA3wH4Ab8B9QDXABoAAgCAADMAZgDG/87+a/7M/Zf+fP9n/zn/Zf6V/hn+
6P26/u39Bf5d/RL9if3O/bn+j/5T/Wn9TP0c/s/+eP4N/ywAQgCU/0n/3v/B/8j/4v89AP//wP/C/2UA5wBBAAcBgQEeAcEAQwBiANL/lf+X/4D/Xf/U/sX+
rf42/jf+wP4d/7r/bADK/17/8P7l/lb+r/0O/jj+0P67/nv+Zv4Y/of+Qv/O/2r/YP+b/7//x//P/lj+Kv/s/yoAAv+j/jb/f//z/1cAjwAcAMn+j/5+/7kA
JwHsAIAAlgDCAGsAagCPAOAAvAAEADQA6v/O////nQAoAVAB4wCg/8T+h/69//v/Zv85/+r+Bf80AEQA6P92/1z+IP+Z/tn+K//g/ez9pv76/8wAvgAXAIL/
+v5//+AAWQCg/2j/IP8HAd0AiQO4/1UC6gHq9qYCIAcyBzv98OsEAT0JFQqHCdb1qvwe/dgJZA6H+vH6LwL3AjH5hAE0AGv80gDg9YH91vuK/gENMf4z9LD9
u/xHAycE4ANwBc4AxQIT+7P9QgnPCd4Cjf83+LD3IAgeDcAJ8wcsCj4QyAdUADYASf3f+Df4kvpy9j78ZwN/B8///v9VB+8FeQKs9433HPZ98xz63PyfARQG
fAgRBMv7sPk2/jUB5ACO+fL0T/cX/LsApALIAnUClAHL/gv9pvxm+4H+rP1f/Ib8rQHLCP4G6v6d+hr61/iv/eED5AFZ/iL9t/6OASkDrQUwBUL/X/t9+on/
EAJXAJoBlQDx/6f/0/90AoICGwBQ/8z+7vwJ/p4AVwJ8AP/7vPsH/hwABf7m/FH91/tX/jgBvf8J/YD9V/94/Qz66/dD+iz+Nv9i/vf9DAHwBEwG/QO2APD/
jv7W/lD+P//nAS0EzQWKA8ACogTYBBIERgBj/6n+iv46AOkBnAO5A3MD9wEBAU3/HABC/7r9xf3p+zL+bgAXAisCIgK8AysECQJl/q78l/zn/Pz8Zf4/AQ0C
2QC5//D/ewEKAuf+UPzE+xT8j/7Z/3sBEgINAZcB7f/hAIcA/AGVAp0BMgGRAW0EuQN4BIkDfAT4A08DrgO/ARYA2v6DAWsCqQIAAecAiALEAOsBxAHqArIB
VP8Q/zX+dgBgAYEBx/9R/44A7f9R/pT8LP0f/50AsP8w/1EBswJtAgYBvf+R/w/98PxM/Xn9bP95/+3/lf7//a4AbgIsAZn+O/53/i/9rf3u//EAtABfAJ0A
BgDd/mr/FQFxAR0BAQE6AWEBBgIFA8cCcQHDAAMA7v6w/rn+1P/AAEoBOQEnAQ8BmwAeAeIALgDw/if+J/55/hf/Dv+A/jL90fwd/f780vzh/Fv+Ff8i/1D/
eP/N/9z/CP8l/2f+tv1O/fz8wv60/lP+uf6y/2UB0ACZAKwA4gCaANj/2/++/8X/OP+c/83/0QC/AAz/NP2V/MD+lP8bACH/A/8u/3P/uwC9AJz/E/7G/Dz8
MPxS/GH9c/78/if/Jv65/T3+oP5v/oX9Tv24/Zz9Wf2N/OL83/3E/t3+XP4M/x7/q/9c/nL93v6C/5wAyf/Y/wb/4/8/AQ4ByQBq/zX+n/2o/lwA2QCEADUA
hACHAKEAggCVAK//U/7x/Xj+JP84/1b+Yv6X/hj/x//X/63/7v94ADgAyv85ANIA6QBAAXUAq//1/xQB1gEOAe0AnACMAH8ANwCyAIkBWAEYAmYCNwKuAT4A
mACXAIMAPgESAXUBAAFhAI8ATgEeAk8CRgL5AQECWwIiA6kCKwKkAl0CQQL/Ad4C5wPQAzsDwAJiAoYBTQFBAk8CHALfAYMBJgG7AAcCPAJnAYgBUwH4AZoB
GgFwAf4A5wA7AXMBjQFEARUBtgF6ARMB0AAjAXoCJQK8Ab0BSgLpAq4C7QHBAeIBtAGfAe4AKgHTAf8CRQOcAqAC0AHnAOL/tP8dACoADwD8/qL+u/+9AF8A
6/+Q/2T/6v42/6T+af4v/13/m//D/pP/AP/a/goALP/TAp78aPrpBIkFygXE9zz0XgZrBqoL0QFl9pv9Iv48DW0FRfh3/foDLv82+y/+HftwAOL//vio/ez5
1gLYBET5q/xz+W75vAMI/8L/NgGCAkwA1Pkk/mQFjgO6A2r8uPJB/cgI4AioB5wDswZZBwIAcP6m+2f4mfm8+6r4HfiN/5MEcQPX/C0AUAJnAu39yPMQ9Q30
VfqIALb+xAKRA94DsQCC/Dn7If42AJv9HfhM9/X8wQJyCCEHPACR/df9Z/yR+2T8AP7E/zj+J/4o/1IFvgkRBCT8pvi2+FT8GwBGAGb9xvrE/RcEBAb7BbYE
HAGG/Ff6oPxjAVACjACY/7r+g//QAYEEmgQwAUf+Vv6z/pP9+P6HAawCSf/X/Ln+BwE5AqIAZf+7/bP+tAIEA0wB/f6z/9UAxv43/M/76f7MAEj/4P7iANUE
fwbaBEcBGACd//v/5P+q/c/+zwHiA2wE/gA9AMsAoQF5Aef/BwAX/3r/TP8i/7AA8wLcA5IBmf4h/Wb+k/60/oD+I/+NAGMBWwHmAIABJQOeAtv+lvvp+oD9
SP/X/jX/JADKAIgBSgFdAB//5vzk+8n8u/2r/rH/3gCyAj4CPwIdAqkBPwHp/xkAIwBDARYBpwIpBG0EfwVTBK4EZgMPAsQACv8H/n7/RwK3A+ICpQAgAokC
WQKRAZb/pP9Y/gz+Zf6U/5gC7wIVAfj/NQAFAFT+/fym/F79Y/5S/1UACgHyAiQEgQJ2/879P/6b/dT9/f1D/aD9m/6oAHgAbf8zADYA9f7M/b793P0k/Yj9
F//v/3oAxwE8AooAh/81AP0A8ABn/1r/MAAuAdcB/gEzAZEAAgERAJn/Vf8MAEYBaAG6AaMBmQH6ARMCyAG+AMr/KP/f/s7+Zv8cAHUANQAPAMH/GP/H/v3+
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
PAHkASP/M/5g/v8AiAKfAe3/oP/k/+r/0gC4/4v/LACq/iQAPADI/1EAWv/K/9UAkwD9AA8AbP92AHj/Qf6A/2n/i/9uAN//5/49/TP+ZQH3AXIChgH6/+T/
PP+z/9P/MP73/Rj/zv4T/6kACQKeAlMAsf4D/+D+b/5M/UT98P2D/ysBQwJgAsoBOwEAANL/pf9u/1MAuP/Z/ln/0QCnAuwDVwPOAUsARf8c/6P/9f8GAEwA
EwCGALABzwJUA1wCNwH3/5X/RgBgAYgBDgGIARkCDQPiATgBVwKKAa8A3/+E/+8A3wJUBB0DrgAAAJYBrgK8Ah8BUP+y/0gAvf/k/1kAIAEYAcT/2/+7AEEB
KQJYAXQAnwBVADwAygCsAGkB5wEQAf//SP8xARIDewIuAez/PwGKAjkC6gFuAUsALwArAcYApAAVAYABigEKAFj/fP+H/8//6f+4//z/uQAUAXcBdAEGAW0A
c/8j/wz/Of83AKv//v5f/7v/EQENAZb/9P4k/7v/Xf/B/pT+gv9UAF7/9f2p/cH+pf9FAOj/YP7r/bb+6P9+AFMAmf7X/ST/7/+4AGUA/P7b/eH9LADkAVIB
DABt/xX/OP8YAGYALACQ/3X+s/74/nr+Uv4s/kj+fv1d/cD+PP+o/zoA3/9r/z3/a/6C/or/ff/z/s/9QP6X/1v/cf8U//D+B/8e/hL+uP5z/0sAogAfAJL/
jf/r/ycAQv9J/vL9Bf4w/uj9VP1h/av+h//m/ywAZP+u/rr+P/+f/x3/yf6n/sf+Fv+n/2gA0gDMAIz//f0j/a39vv8DAVcBbwC4/u7+FAGaAqABH/8a/qf+
z/5b/zcAnAAuAYEAzP+MADgAUgCFABT/aP5z/jz/pwDyABIBcQEVAcMAyQAvAdQBEwHr/3r/k/8nATgCKAJOAe3/ggBQAXMA6/8IAMf/CQBwAFwA4AB7AcYB
MAETAKL/w/8FACP/If72/br+xv/l/6X/nP9r//T+u/7N/lj/ev9i/0n/Jv8lAPsAEwF0AM//RgCxAAIAx/7u/pP/MQC6AEMAYwDDABcBewHKADcACABnAJUA
MQBVAKUARAAEAPv/yP+J/zX/cf4+/uz+5f/cAKoAbAC1AMYANgF3AAwADACx/y0A+v+1/woAlgBNAUYBkACrANQAkACPAFQAXgBRAPf/SABIAIgASgGRARwB
WgDs/ysA+QCoAYUB8QCXAKoAIwE8AeoAmABwAHQAhwC2ADkB9QFFAgwC4gHWAD4AfwDUAP0AVgCo/5z/3f8UAIMAowBlABIApP/i/w8AVAAIARwB7gDbAK8A
bgBTAJsA/ADfAF8AGQAnAIEABAFCAUMB9ACNALMAswBmAE0AtACbAHwAuwAMAT0B/gC0AHYAIAD2/6H/jv9N/07/2f8fAF8ArgBdAbAB+ABrACoAewAeAWoB
QgGxAKUA1ADPAMAAigBUADwAsf+2/yUAcQDCAOEA+gABAe8AoQDU/3//z/8WAEoAMgD6/zkAqQB9ABcAOAB2AFQA2v9s/3H/p/8ZAEUAyf99/8L/1v/X/zv/
gv5u/qr+NP9l/0v/GP+d/on+s/6m/l/+6P2f/a39/f1j/rv+D/86/zr/Bv/E/tH+8P4c/xn/0f54/mf+wP4e/0X/NP8b/zr/Yv+I/8r/DQD6/yD/yv4m/4X/
rf9Q/+/+Df9q/+3/5f99/yH/Kv93/3L/mv+R/5z/9P/e/9P/sf/u/zQA9/+N/w3/MP+C/57/pf9a/+r+//55/7r/nP8J/83+9f7i/gH/Av9S/+P/hP8h/w//
Uv/W/4v/zP6E/oz+1P4a/zz/qv/0/y8AgQA8APL/EwBIAEgAXAApAAAA9P/P/1MAjgA2ACsAVQCUAJgAYwAIANP/IgCRALoAaAAmAA0AHABYAH8AUQCP/xX/
gP8DACcA1v+X/9n/6//B/67/j/+w/3r/KP8y/5v/AgD1/9X/sP/g/wcAEACp/yH/cv/E/wUA9v++//T/YAC1AKQARgAlAFgAjgCfAIYAggCxANIACgENAeAA
wAC7AHYANgA5ADAADwABAC8AZACGAJ0AZQBiAFEAJgD3/5X/kf/K/9v/qP+C/+D/cgCVAAYAUP8E/0z/sP+2/1j/M/+0/30AqgBXAEIAOwAnAOj/yf+t/8r/
IAA9AFYAXQBcAFwAewBQAP3/AgAgAGkAegBrAIsAnwCnAJcARQAzAB0AFABeADoANwBDAFsAnwBPAAsAIQARAC0AMwADAAYA/v84AHsAVwBNADsANgAfAPT/
AwAMAB0AMAAlAC8AVwCBAJsAWQDy/w4AGAAXAAYA7v8FABsAgQCSAHAAQgARAPz/yf/6/xcAPQATAJ//xv81AKEAtQCIAE4ANQBTAIUApwCFAGwAQgApAAYA
EwBHAEYAEADO/73/uP/z/0kAXABrAH0AqQB0ADsAagCYAG8AAwDL//j/HAA4AJoAnACpALEAngCOAO7/+v9zAG4AOQAdAFsAqADPAIsANwAlABcAEQDe/6X/
w/8TAEcAIgCz/6r/9f8wAAEAbv8u/2r/rf/p/9P/u//X//D/6v+T/5X/0f+e/1j/CP8n/6f/7f/6//b/AQAlAEMARgAwAE8AOwDq/+D/8/8vAI8AkAAQAP7/
PQBGADgA2f+X/6b/8P8OAPn/o/9o/8L/AgDw/6j/g/+X/6L/pv+M/6P/+/83APH/d/82/2r/rv/E/8D/Zf8i/zf/bP+R/8b/7//c/4H/Cf/Y/hH/SP9R/z//
A/8K/yH/+P4S/x//B//x/if/Wf9O/23/ov/S/wAA8//b/+H/vf+8/9H/vP/u/xcAPQBtAEsAJwAvAHQAnwBIABUACgDp/+3/zf+m/63/tf/W/97/vP9r/z//
b/+Y/5b/c/9y/3r/Rv9N/27/rP/+/xYABACn/3D/uv8JACEAKwATALL/mv+5/8z/CwAPAAsAGQANABgALAAKANn/5v8YAEcAKgDv/wwATQBuAFMANwBKAC0A
AwAPABEAFwByAJgAlgBeADYATgA8ACYACgAcACsAFAAdACAANACHANoAugBaABkADAAIAPX/3P/g/yYATwCUAKUAjACBAGcAdAB4AGEAOAAxACAAGwA5AGgA
eABsAEMARQAlAKj/nv/u/zkAaQBXAB4ACwASACMAMwAWAP7/6f8IAOr//v9FAGoAcwAhAAYAHQB0AKcAYAASACgAmwCjAIwAfwBxAJAApgCnAIcAcwCcAMcA
sQCdAIIAhwCIAHgALgABACwAKwApACkAUABnAEgAbgBvAHIAQwD+/6z/uP/7/z0AfABaADIANwCPAKYAWwAJAOD/IwBBAFYAXQCGANEAqABMADcASABhAFEA
8//j/woAgADqAPYAtACtAK4AgwBgAE4AZwBrAE8AMgBCALEA+wAWAcsATgAQAEAAhgBpACgALwBhAJgAdwBRADkAXABhADsAHwAWADgATAA6AAIA9f9AAIgA
eQAvAPP/9f8kAD4ARAAzAC0ANADx/8r/1/8LABsA5v+c/7D/4v/V/47/Xv+J/9H/CQD+/7X/jv+A/7f/3//4/yMAAgDT/8j/4v8YAC0ASgAgABoAAAAaADQA
SABqADwABADX/+v/AAASAAYA6f/x/9//z/+9/8z/oP9u/6j/4//s/8X/l/9j/2j/bf9p/3T/f/+B/2n/Qf9A/23/df9l/03/Mv9t/3T/a/9F/xf/Lf9X/4P/
Vv9D/xb/3/7+/l//aP8//0T/Pf85/yn/Q/9W/1z/gP92/xb/6P40/5L/vf+G/1r/Q/+Q/+z/yf9j/yP/Kf8=
]=]},
[17]={name="Primordial",data=[=[
UklGRmIRAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YT4RAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD//wEA/v8FAAUA/v8BAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA+P8AAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAPj/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//AQD+/wYABQD//wEAAAAAAAEA//8CAAYA+////wYADQADAAQA/P/8//T/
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
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
]=]},
[18]={name="Rust HS",data=[=[
UklGRtZCAABXQVZFZm10IBAAAAABAAEAIlYAAESsAAACABAAZGF0YbJCAACFBBEEeQTtAy8D0wPLA5oDgQSAA9gEGwNJA+IDTgShBHIC7gMMBFwCCgJNAiUB
uwHmAVYBUwP6AVYC9wOkAtAB6wMWA2YBsAO6A4YBRQOmAcgBTgMfAfkBlQGlAIEB6QHqAPoChwJ2AZ0DxALiAmYCWQMaAk8DawO8AR4D8wF8Ab8ALgGdAJsC
FQK+AGMCvgKKAdIBvwIOAZICSAGSAa0BygD/AHYAXQH5AGMBLAFaAGn/qABUANT/vQCx/8r++f77/qr/LP9H/h//P/68/mX+rP1z/tj8QPxN/Y/8Xvzo/LH8
ePx5/Cf8G/tX+8D7t/vn+777Cfsk/NH7XftL+576Wfp9+jP6cPnF+hr6QPtd+976fvsG/BL8svuv/Ev74/tF/GD7g/vC+2L7pfzO/AD8Nvwd/dD9cvsZ/WH9
5vxp/Zj9Ufwx/jT9YfwV/qj98P1a/o/+iv3g/oD+/f4j/4P/iP9OADABWwAyAPr+sv9//w8A5P/L/tj+Bf8X/0sArgABAecB0QKCAxYDSQNRA1QDrQKrAu0B
5wExAZj/LgBwALn/YgClALT/2P+f/0QA/gB5AdkBRQF7AVIBRAKsAaEBJwL1AEwAGQAxAP7/Xf9e/pT+gf3x/Nj9dvzn/Nv8Z/xr/IP8/fzI/Cb9fvyA+xz8
hPu3+4b7vvog+5n79Ppo+ir6dPld+jT6Ovp1+Y75qPkW+hH6B/rj+c/52PqT+YP5l/ky+TH4W/j2+Lv43fmC+d74L/l3+dj4ifmK+Tz6Bfrm+bD6t/qN+vH5
P/oo+gz6OvvG+xj7F/so+2H7LPw1/DH9w/w8/R7+WP7w/m7+zv3G/tP9CP4q/7/+eP/O/wYAdACpAHMALQH6ALUB4wGnAhwDOAPlA7ADKQTmBNoE0AShBJAE
lQVCBisGXwZABt0Gwwf1BmgGTAYAByYHjwZ3BlIGzwazBt8GggdCBxYHsgbSBaUGFwfoBoYGtwXHBbcFWQVrBfYEVQXcBEYEVQSTAzMDhANwA3gDIgOdAk0C
9QHIAWYBoQDgAMIAvwDrAO0AeQDf/y4A5v93/wT/kf7v/kH+n/3u/Xv9sP1M/hr+rv0t/XH93f1w/Rf9Dv2w/T/+5P3O/Yf9m/2R/SP9R/3g/Zz+Lv/N/x4A
xv/1/1wA3ADyAKQAbADTAL4A8ADhAQQC0AGLAQEC+gB8AFMBuQBL/47+CP5h/kT/Ov5X+yf9UP9D/Pf49/g5+3j+lf+B+5P7Wvz2+Iv2gPYr+Vj4Lvba9o71
UfRy81fxPvKU+Vj7y/Ob8RTxS/K079rq6PJ+8y3n7eTc667xROxv6lbsh+uK7PXqY+fQ5Pnnx+mz4S3bTtkQ3DHUKtJH3FrjA9bg1bjo5N3h0CrXMd3D1wHO
l8qexvnG2s5DynHDKsEkwoXBp8asyFrDqMA5wKS45cE0uO+kN7/zs5Ss5aUnpNW0eJ8ilji5qMGlkp+A0pvspb+h/K456WPRLY6Lg1OCaIlOnTmr2Znqpb6Q
XY4PkaiYNcoGrJOAn5WYwE2syZTxo1u4esjRzZex+6EvjMOzbZW9jfWI0qcQxfnm3KbqyOTpAc75rO6N+KiOrkiwN7utuIXCysjE1ZGpxKJa3Yryn8ull3aO
Or6CImj/SdWPp3HFTfKV8X3Bf8o22y78wAGJtxqzvuRpAdvdOJo93xYRcDje7PGGFZDIwWTS1sdR73fPbar40xX6Xy6hMlMYrN74rAG7mQj/Ev4VhQtkAZT7
XuhN4hvbMvBD83DnReM0+hoDwfB26ufsbPNiBwTmW+TA6hTrH/z65HTrk/8wBWT2svU+7/HZPfSbAPAAhN969TQeIAN24k3x1fAL9Kr+hfS49q7hZ/ofDkj/
JAdE/S/0AvnJ+xD5D/7mAzf7fgSu/QMAxAO8C7YI4w6lFEIUPQTX80n7QBacOKJChCNe/RH4CjGbP5JBtwne+y4sVDJaUIo8CDI4V2VIkjAvNEY7tz5kMQ5M
PkdPRIh1bHkYVFwrnFv/f9F8M2zOMylO6GyYdBh/QXtPfDh7kndRaddiMHkNf4l5/38WaFZfkn6jeq59nn0sf2t8/XpHeyx82Hy6fLV84nyEfAl+V32ufNp7
c3yAfUt8FH5ofa173nvifBV9d30Gfkh6PXftfD183nzTX/5oc334e+F4eW4Geod7Um7ZdcF6VGShaBtboW2wbldPfEjraUxeziaURMB3RFamCkIAyBSmOn5N
nBggGYc+jy1O+d0Q/RIgM5Abze3eChThTNEo/QwcK+TaxNX1mvm61mmxFrRPuZrMIcTxrP/YEchNlHSIXreJDG/6V5b/ghaItIJKjhmaBpEAgFWVTJtfi0GN
/4IOhd+DeoQ4hR6F7IRqg9WG6oKSq4G//41uglGEoIXnhBqEv4QYhZyFToUXhQeFhIZhhmWGkIbQhZGFIIT7g6KE94PLhKOENobQhseFV4YbhlOFVoSPhBWF
roUahJKES4XjhX+HmobXhbyF+IXBhV6H+YeLhzCGzYa+g1+JuY9GiFGGSYh6inCcupdxgQCHy4Nwju6GxYrdpA+yzKfdncKRCJfqnAuYw5C5giygO8UKw4i2
w6cmsZrApeh5x+W3mq9ywEnYAN4KANjroN+s42PxsvYIFq8WwfJL3F/TxvFR6wYpxkCnCZoDgD3uSIAVYDiHFNAtIFqfSK5bHz0ENPpOdmRuZvtpW2AoXopY
FFJtXTBy0XykbTFlSnSSffd453UPehR4EHt3eTp5yHvjegN6Zni+eXJ7vXzvegt5pXrrevN5enzPevF633vcex97Fnk1elJ6d3vUe0N8l3pXfb9lo1PMcWd9
FHyNeXJ6OXpBfvpm+i76K4Aj7U29fUB5wXr9enp693wwdudoNk6HF6UK9gZzHGdbC3qre+Ny6kb7XcB81nf6Zu9rVH29S88EX/LXF182Hguj3onTrMR7/Dce
xCN2EajxtPKgBsjdx44WlbwA4gn8kM2aq/5aWxopWZwAgFC3Gybc0ACAjYoAgEK9dSLMwwCAU8Uu6MzMqrHZljXrqwcnzNOiwqibtjylDJcvqCu917akt9XF
tcKWwYfeeN/0wsjG1+7T3Vqli53VgEyWvdOM5VEBgdda2dns2/vo/Qi76alJv93Vr+3a557Rxckqz8zgL/aD9FDjDMPCxgAiDCAX+ccH9eYto9ivPep4+mQQ
KfvJ6gnswPKy8VfuYe8A7SHxt/la/AD22fg0+ZDt5fLs8V3yfvdJ9dn0O/weBsj4SPUH/wL/z/+a/Xj4VPbC+CP7+vsm/O75s/2n+yv8ofzNAq4EuvxO+TX3
RAa6CdL9/vmH7Ir5CwslAe/9ugT4+gAAaBLAF7IGIf2d933yoPrcBSwDB/8J7vjYGeAf+qspUjJtBlbpU+7cDCHy1/WLI9gAk+K2/sMGlwOnBzMEefgc+MH/
iQDT/4UADwA49776Ow5m/9AB9gEJ+XIGowrc/EwDRQR2AIYGgAQ9APkAZgLJ/5MB1AMyBLAEeAY8BmEGPwu4BccBUgroCscIrhHOE9QKMwk/DToCFAAaCoMP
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
pv1i/B78/Pxj/Sv9ov0T/4n+
]=]},
}
-- Embedded user-supplied WAVs. Input files were converted to PCM16, mono,
-- 22050 Hz before embedding. No filesystem or URL is needed to play them.
local MIN_SOUND_MODE,MAX_SOUND_MODE=5,18
local B64_ALPHABET="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_LOOKUP={}
for i=1,#B64_ALPHABET do B64_LOOKUP[B64_ALPHABET:byte(i)]=i-1 end
local function decode_embedded(data)
    local clean=data:gsub("%s","")
    if #clean%4~=0 then return nil end
    local out={}
    for i=1,#clean,4 do
        local a,b,c,d=clean:byte(i,i+3)
        a,b=B64_LOOKUP[a],B64_LOOKUP[b]
        if a==nil or b==nil then return nil end
        local pad3,pad4=c==61,d==61
        c,d=B64_LOOKUP[c] or 0,B64_LOOKUP[d] or 0
        local value=a*262144+b*4096+c*64+d
        local x,y,z=math.floor(value/65536)%256,math.floor(value/256)%256,value%256
        if pad3 then out[#out+1]=string.char(x)
        elseif pad4 then out[#out+1]=string.char(x,y)
        else out[#out+1]=string.char(x,y,z) end
    end
    return table.concat(out)
end
local function play_embedded(mode,force)
    local entry=SOUND_BANK[mode]
    if not entry then return audio_warning("Unknown embedded sound",force) end
    local volume=math.floor(number_setting(UI.volume,CFG.volume,0,100))
    if volume==0 then return audio_warning("Kill sound volume is zero",force) end
    if not init_audio(force) then return false end
    local key="embedded:"..mode..":"..volume
    if AUDIO.key~=key or not AUDIO.buffer then
        local raw=decode_embedded(entry.data)
        if not raw then return audio_warning("Embedded sound decode failed: "..entry.name,force) end
        -- Reuse the validated PCM conversion/volume path. Keep the
        -- buffer alive for PlaySoundA's asynchronous memory playback.
        local wave,info=convert_wav(raw,volume)
        if not wave then return audio_warning("Embedded WAV format: "..tostring(info),force) end
        if not stop_audio() then return audio_warning("Could not stop previous audio",force) end
        local ok,err=pcall(function()
            local buffer=AUDIO.ffi.new("char[?]",#wave)
            AUDIO.ffi.copy(buffer,wave,#wave)
            AUDIO.buffer,AUDIO.key=buffer,key
        end)
        if not ok then return audio_warning("Embedded audio allocation failed: "..tostring(err),force) end
        log("Embedded sound ready | "..entry.name.." | "..info)
    end
    local ok,result=pcall(AUDIO.play,AUDIO.buffer,nil,7)
    if not ok or not tonumber(result) or tonumber(result)==0 then
        return audio_warning("Embedded playback failed: "..entry.name.." | "..tostring(result),force)
    end
    AUDIO.active=true
    AUDIO.last_error=nil
    if force then log("Embedded sound playback accepted: "..entry.name) end
    return true
end
local function play_sound(force)
    return play_embedded(math.floor(clamp(CFG.sound_style,MIN_SOUND_MODE,MAX_SOUND_MODE)),force)
end
local function play_kill_sound(uid,t)
    if not sound_enabled() then return end
    local last=LAST_SOUND[uid]
    if last and t>=last and t-last<.5 then return end
    LAST_SOUND[uid]=t
    if play_sound(false) then log("Kill sound requested | victim uid="..tostring(uid)) end
end

local function color()
    local r,g,b,a=method(UI.color,"GetValue")
    if type(r)=="table" then r,g,b,a=r[1],r[2],r[3],r[4] end
    if finite(r) and finite(g) and finite(b) then
        return channel(r),channel(g),channel(b),channel(finite(a) and a or 255)
    end
    return CFG.r,CFG.g,CFG.b,CFG.a
end
local function screen()
    local w,h=call(fn(draw,"GetScreenSize"))
    if finite(w) and finite(h) and w>0 and h>0 then return w,h end
    return nil
end
local function project(p)
    local v=call(Vector3,p.x,p.y,p.z)
    if not v then return nil end
    local x,y=call(fn(client,"WorldToScreen"),v)
    if finite(x) and finite(y) then return x,y end
end

-- Deterministic, local pseudo-random generator. We never change math.random.
local function rng(seed)
    local state=seed%2147483647
    if state==0 then state=1 end
    return function()
        state=(state*16807)%2147483647
        return state/2147483647
    end
end

local function spawn(anchor,preview)
    local t=clock()
    serial=serial+1
    local seed=(serial*1103515245+math.floor(t*1000)*97)%2147483647
    local random=rng(seed)
    local nodes={}
    local segments=14
    for i=0,segments do
        local q=i/segments
        nodes[i+1]={t=q, jitter=(random()*2-1)*math.sin(math.pi*q)}
    end
    nodes[1].jitter=0
    nodes[#nodes].jitter=0
    local forks={}
    for i=1,4 do
        local dir=random()>.5 and 1 or -1
        forks[i]={at=3+math.floor(random()*9), dir=dir,
            length=.12+random()*.18, width=.15+random()*.22,
            wiggle=random()*2-1}
    end
    local sparks={}
    for i=1,9 do sparks[i]={angle=random()*2*math.pi,size=.55+random()*.65} end
    FX[#FX+1]={anchor=anchor,preview=preview==true,born=t,
        ttl=number_setting(UI.duration,CFG.duration,250,1500)/1000,
        nodes=nodes,forks=forks,sparks=sparks,
        shift=(random()*2-1)*.40,seed=seed%1000}
    while #FX>MAX_EFFECTS do table.remove(FX,1) end
end

-- Independent hearts share the verified kill event and cached victim-head anchor.
local function spawn_hearts(anchor,preview)
    if not anchor and not preview then return end
    local t=clock()
    serial=serial+1
    local random=rng((serial*1664525+math.floor(t*1000)*97)%2147483647)
    local particles={}
    local count=CFG.heart_count
    for i=1,count do
        local side=count==1 and 0 or (i-1)/(count-1)*2-1
        particles[i]={side=side,drift=side*(25+random()*18),delay=random()*.16,
            rise=55+random()*38,phase=random()*math.pi*2,scale=.7+random()*.55}
    end
    HEART_FX[#HEART_FX+1]={anchor=anchor,preview=preview==true,born=t,ttl=CFG.heart_duration/1000,particles=particles}
    while #HEART_FX>MAX_EFFECTS do table.remove(HEART_FX,1) end
end
local function visual_enabled()
    return enabled() or CFG.heart_enabled
end
local function strike(uid,p,source,t)
    local last=LAST_KILL[uid]
    if last and t>=last and t-last<.50 then return end
    LAST_KILL[uid]=t
    if enabled() then spawn(p,false) end
    if CFG.heart_enabled then spawn_hearts(p,false) end
    log("Kill effect spawned | "..source.." | uid="..tostring(uid))
end

local function on_hurt(e)
    if not visual_enabled() and not sound_enabled() then return end
    local uid=method(e,"GetInt","userid")
    local attacker=method(e,"GetInt","attacker")
    local health=method(e,"GetInt","health")
    local damage=method(e,"GetInt","dmg_health")
    if not finite(damage) or damage<=0 then return end
    local t=clock()
    if not is_local_kill(attacker,uid,t) then return end
    if finite(health) and health==0 then play_kill_sound(uid,t) end
    if not visual_enabled() then return end
    -- Acquire the *current* position before the subsequent death event;
    -- avoid substituting the previous shot's old location.
    local ent,ci=event_pawn(uid)
    local p=head(ent)
    local source="player_hurt pawn"
    if not p and ci and fresh(CONTROLLERS[ci],t) then p=CONTROLLERS[ci].p;source="player_hurt controller cache" end
    if not p then p,source=victim_head(uid,t) end
    if p then
        HURT[uid]={p=p,t=t}
        if finite(health) and health==0 then strike(uid,p,source,t) end
    end
end

local function on_death(e)
    if not visual_enabled() and not sound_enabled() then return end
    local uid=method(e,"GetInt","userid")
    local attacker=method(e,"GetInt","attacker")
    local t=clock()
    if not is_local_kill(attacker,uid,t) then
        if t-last_ignored>2 then
            last_ignored=t
            log("Death event received; non-local/unmapped attacker uid="..tostring(attacker))
            log_identity(t)
        end
        return
    end
    play_kill_sound(uid,t)
    if not visual_enabled() then return end
    local last=LAST_KILL[uid]
    if last and t>=last and t-last<.50 then return end
    local p,source=victim_head(uid,t)
    if not p then
        log("Local kill detected; head unavailable (victim uid="..tostring(uid)..")")
        return
    end
    strike(uid,p,source or "player_death",t)
end

-- Render a layered neon line using native draw.Line only.
local function line(x1,y1,x2,y2,r,g,b,a)
    if a<=0 then return end
    draw.Color(channel(r),channel(g),channel(b),channel(a))
    draw.Line(x1,y1,x2,y2)
end
local function energy_line(x1,y1,x2,y2,r,g,b,a,intensity)
    local dx,dy=x2-x1,y2-y1
    local len=math.sqrt(dx*dx+dy*dy)
    if len<.01 or a<=0 then return end
    local nx,ny=-dy/len,dx/len
    local outer=math.floor(intensity+1)
    for i=-outer,outer do
        local attenuation=1-math.abs(i)/(outer+1)
        line(x1+nx*i,y1+ny*i,x2+nx*i,y2+ny*i,r,g,b,a*.11*attenuation)
    end
    for i=-1,1 do
        line(x1+nx*i,y1+ny*i,x2+nx*i,y2+ny*i,r,g,b,a*.60)
    end
    -- Hot core retains the selected hue, rather than replacing it with
    -- an unrelated white bolt.
    line(x1,y1,x2,y2,r+(255-r)*.60,g+(255-g)*.60,b+(255-b)*.60,a)
end
local function bolt_geometry(f,w,h)
    local hx,hy,tx,ty
    if f.preview then
        hx,hy=w*.5,h*.66
    else
        hx,hy=project(f.anchor)
        if not hx then return nil end
    end
    if hx<0 or hx>w or hy<0 or hy>h then return nil end

    -- A world-space point above the head gives the bolt a convincing
    -- sky-to-head direction. If projection fails, use the screen's sky edge.
    if not f.preview then
        local p=f.anchor
        tx,ty=project({x=p.x,y=p.y,z=p.z+600})
    end
    if not tx or ty>=hy-100 then
        tx=hx+f.shift*math.min(h*.25,180)
        ty=math.min(-8,hy-180)
    end
    tx=clamp(tx,-30,w+30)
    ty=clamp(ty,-70,hy-65)
    return hx,hy,tx,ty
end
local function render_bolt(f,t,w,h,r,g,b,a,intensity)
    local age=t-f.born
    if age<0 or age>=f.ttl then return end
    local hx,hy,tx,ty=bolt_geometry(f,w,h)
    if not hx then return end
    f.drawn=true
    local strike=math.min(.09,f.ttl*.23)
    local progress=clamp(age/strike,0,1)
    local tail=1-clamp((age-strike)/(f.ttl-strike),0,1)
    local flicker=.78+.22*math.abs(math.sin(age*75+f.seed))
    local alpha=a*tail*tail*flicker
    local height=hy-ty
    local amplitude=clamp(height*.17,24,90)
    local pts={}
    for i,n in ipairs(f.nodes) do
        local q=n.t
        local jitter=n.jitter*amplitude
        local flutter=math.sin(age*64+i*1.7+f.seed)*math.sin(q*math.pi)*4
        pts[i]={x=tx+(hx-tx)*q+jitter+flutter,y=ty+height*q,t=q}
    end

    -- The leading tip descends over the first few frames.
    for i=1,#pts-1 do
        local p,q=pts[i],pts[i+1]
        if progress>p.t then
            local k=clamp((progress-p.t)/(q.t-p.t),0,1)
            energy_line(p.x,p.y,p.x+(q.x-p.x)*k,p.y+(q.y-p.y)*k,r,g,b,alpha,intensity)
        end
    end

    -- Smaller forked electric arcs extend from already-revealed segments.
    for i=1,math.min(#f.forks,math.floor(intensity)+1) do
        local branch=f.forks[i]
        local p=pts[branch.at]
        if p and progress>=p.t then
            local dx=branch.dir*height*branch.width*.72
            local dy=height*branch.length
            local x1,y1=p.x+dx*.43,p.y+dy*.44
            local x2,y2=p.x+dx*.68+branch.wiggle*18,p.y+dy*.68
            local x3,y3=p.x+dx,p.y+dy
            energy_line(p.x,p.y,x1,y1,r,g,b,alpha*.60,1)
            energy_line(x1,y1,x2,y2,r,g,b,alpha*.43,1)
            energy_line(x2,y2,x3,y3,r,g,b,alpha*.27,1)
        end
    end

    -- Impact spark and expanding screen-space ring, pinned to the head.
    if progress>=1 then
        local impact_age=age-strike
        local impact_fade=1-clamp(impact_age/.30,0,1)
        if impact_fade>0 then
            local radius=6+impact_age*72
            local prevx,prevy=hx+radius,hy
            for i=1,24 do
                local ang=(i/24)*2*math.pi
                local x,y=hx+math.cos(ang)*radius,hy+math.sin(ang)*radius
                line(prevx,prevy,x,y,r,g,b,a*impact_fade*.70)
                prevx,prevy=x,y
            end
            for _,spark in ipairs(f.sparks) do
                local length=(11+impact_age*65)*spark.size
                local cx,cy=math.cos(spark.angle),math.sin(spark.angle)
                energy_line(hx+cx*4,hy+cy*4,hx+cx*length,hy+cy*length,
                    r,g,b,a*impact_fade*.78,1)
            end
            line(hx-5,hy,hx+5,hy,r+(255-r)*.65,g+(255-g)*.65,b+(255-b)*.65,a*impact_fade)
            line(hx,hy-5,hx,hy+5,r+(255-r)*.65,g+(255-g)*.65,b+(255-b)*.65,a*impact_fade)
        end
    end
end

-- Filled heart silhouette from a parametric polygon; uses the same native
-- drawing primitives as the existing China Hat and lightning effects.
local HEART_SHAPE={}
for i=0,31 do
    local a=i*math.pi*2/32
    HEART_SHAPE[i+1]={x=math.sin(a)^3,y=-(13*math.cos(a)-5*math.cos(2*a)-2*math.cos(3*a)-math.cos(4*a))/17}
end
local function heart_shape(x,y,size,r,g,b,alpha)
    if alpha<1 or size<1 then return end
    if fn(draw,"Triangle") then
        draw.Color(channel(r),channel(g),channel(b),channel(alpha))
        for i,v in ipairs(HEART_SHAPE) do
            local n=HEART_SHAPE[i%#HEART_SHAPE+1]
            draw.Triangle(x,y,x+v.x*size,y+v.y*size,x+n.x*size,y+n.y*size)
        end
    end
    local outline_r,outline_g,outline_b=r+(255-r)*.38,g+(255-g)*.38,b+(255-b)*.38
    for i,v in ipairs(HEART_SHAPE) do
        local n=HEART_SHAPE[i%#HEART_SHAPE+1]
        line(x+v.x*(size+2),y+v.y*(size+2),x+n.x*(size+2),y+n.y*(size+2),r,g,b,alpha*.19)
        line(x+v.x*size,y+v.y*size,x+n.x*size,y+n.y*size,outline_r,outline_g,outline_b,alpha*.92)
    end
end
local function render_hearts(f,t,w,h)
    local age=t-f.born
    if age<0 or age>=f.ttl then return end
    local hx,hy
    if f.preview then hx,hy=w*.5,h*.62
    else
        local p=f.anchor
        if not p then return end
        hx,hy=project({x=p.x,y=p.y,z=p.z+8})
    end
    if not hx or hx<0 or hx>=w or hy<0 or hy>=h then return end
    local r,g,b,a=CFG.heart_r,CFG.heart_g,CFG.heart_b,CFG.heart_a
    if a==0 then return end
    local scale=clamp(h/1080,.65,1.6)
    for _,q in ipairs(f.particles) do
        local delay=q.delay*f.ttl
        local u=(age-delay)/math.max(.05,f.ttl-delay)
        if u>=0 and u<1 then
            local pop=.45+.55*clamp(u/.12,0,1)
            local fade=1-clamp((u-.43)/.57,0,1)
            local size=CFG.heart_size*q.scale*scale*pop*(1+.07*math.sin(u*10+q.phase))
            local cx=hx+(q.side*10+q.drift*u+math.sin(u*5+q.phase)*5*u)*scale
            local cy=hy-(12+q.rise*u+math.abs(q.side)*10)*scale
            heart_shape(cx,cy,size,r,g,b,a*fade)
        end
    end
end

-- Local-player movement trail. Positions are copied from GetAbsOrigin into
-- short-lived world-space samples. No other player's position is queried here.
local TRAIL={points={},owner=nil,last_pos=nil,last_time=nil,last_sample=-1,warned=false}
local TRAIL_CAP=352
local function clear_trail()
    TRAIL.points={};TRAIL.owner=nil;TRAIL.last_pos=nil;TRAIL.last_time=nil;TRAIL.last_sample=-1
end
local function trail_distance2(a,b)
    local x,y,z=a.x-b.x,a.y-b.y,a.z-b.z
    return x*x+y*y+z*z
end
local function trail_origin(lp)
    -- GetAbsOrigin was previously verified by the user's V6 trace diagnostic.
    local a,b,c=method(lp,"GetAbsOrigin")
    local p=point(a,b,c)
    if not p then return nil end
    -- Lift a little above the feet to avoid sitting exactly on the floor.
    p.z=p.z+1.5
    return p
end
local function trail_add(p,t)
    local points=TRAIL.points
    points[#points+1]={x=p.x,y=p.y,z=p.z,t=t}
    TRAIL.last_sample=t
    while #points>TRAIL_CAP do table.remove(points,1) end
end
local function update_trail(t)
    if not CFG.trail_enabled then
        if TRAIL.last_pos or #TRAIL.points>0 then clear_trail() end
        return nil
    end
    local lp=local_player()
    if not lp or bool_value(method(lp,"IsAlive"))~=true then clear_trail();return nil end
    local p=trail_origin(lp)
    if not p then
        clear_trail()
        if not TRAIL.warned then TRAIL.warned=true;log("Foot Trail: waiting for local GetAbsOrigin") end
        return nil
    end
    if TRAIL.warned then TRAIL.warned=false;log("Foot Trail: local origin available") end
    local owner=index(lp)
    local dt=TRAIL.last_time and t-TRAIL.last_time or 0
    local lost=TRAIL.last_time and (dt<0 or dt>.75)
    local moved_owner=TRAIL.owner and owner and TRAIL.owner~=owner
    -- Reset on discontinuities; never connect a previous spawn/teleport to the new one.
    local jump_limit=math.max(128,900*math.max(0,dt))
    local jumped=TRAIL.last_pos and trail_distance2(p,TRAIL.last_pos)>jump_limit*jump_limit
    if lost or moved_owner or jumped then clear_trail() end
    TRAIL.owner=owner;TRAIL.last_pos=p;TRAIL.last_time=t
    local points=TRAIL.points
    local ttl=CFG.trail_time
    while #points>0 and t-points[1].t>=ttl do table.remove(points,1) end
    if #points==0 then trail_add(p,t);return p end
    local last=points[#points]
    if trail_distance2(p,last)>=9 and t-TRAIL.last_sample>=.025 then
        trail_add(p,t)
    end
    return p
end
-- Clip screen-space endpoints to the viewport; don't send extreme W2S
-- coordinates to the drawing API or bridge an invalid projection.
local function clip_trail_line(x1,y1,x2,y2,w,h)
    local dx,dy=x2-x1,y2-y1
    local lo,hi=0,1
    local function edge(p,q)
        if p==0 then return q>=0 end
        local r=q/p
        if p<0 then if r>hi then return false end;lo=math.max(lo,r)
        else if r<lo then return false end;hi=math.min(hi,r) end
        return true
    end
    if not edge(-dx,x1) or not edge(dx,w-1-x1) or not edge(-dy,y1) or not edge(dy,h-1-y1) then return nil end
    return x1+lo*dx,y1+lo*dy,x1+hi*dx,y1+hi*dy
end
local function trail_segment(a,b,t,w,h)
    local x1,y1=project(a)
    local x2,y2=project(b)
    if not x1 or not x2 then return end
    x1,y1,x2,y2=clip_trail_line(x1,y1,x2,y2,w,h)
    if not x1 then return end
    local dx,dy=x2-x1,y2-y1
    local len=math.sqrt(dx*dx+dy*dy)
    if len<.35 then return end
    local fade=1
    if CFG.trail_fade then fade=clamp(1-(t-(a.t+b.t)*.5)/CFG.trail_time,0,1) end
    local alpha=CFG.trail_a*fade
    if alpha<1 then return end
    local r,g,b=CFG.trail_r,CFG.trail_g,CFG.trail_b
    local width=CFG.trail_width
    local nx,ny=-dy/len,dx/len
    if CFG.trail_glow then
        local reach=math.floor(width*.5)+2
        for i=-reach,reach do
            if math.abs(i)>width*.5 then
                line(x1+nx*i,y1+ny*i,x2+nx*i,y2+ny*i,r,g,b,alpha*.18)
            end
        end
    end
    for i=0,width-1 do
        local off=i-(width-1)*.5
        line(x1+nx*off,y1+ny*off,x2+nx*off,y2+ny*off,r,g,b,alpha)
    end
end
local function draw_trail(t)
    local current=update_trail(t)
    if not current or not fn(draw,"Line") or CFG.trail_a==0 then return end
    local w,h=screen()
    if not w then return end
    local points=TRAIL.points
    for i=2,#points do
        trail_segment(points[i-1],points[i],t,w,h)
    end
    -- Join the freshest historical sample to the actual feet between samples.
    local last=points[#points]
    if last and t-last.t<CFG.trail_time and trail_distance2(last,current)>.09 then
        current.t=t
        trail_segment(last,current,t,w,h)
    end
end

-- A cosmetic, head-anchored conical hat for the local player only.
-- The mesh is projected each frame; no model or game state is modified.
local HAT_SEGMENTS=36
local HAT_UNIT={}
for i=0,HAT_SEGMENTS-1 do
    local a=i*2*math.pi/HAT_SEGMENTS
    HAT_UNIT[i+1]={math.cos(a),math.sin(a)}
end
local function draw_china_hat()
    if not CFG.hat_enabled or not fn(draw,"Line") then return end
    local lp=local_player()
    if not lp or bool_value(method(lp,"IsAlive"))~=true then return end
    local p=head(lp)
    if not p then return end
    local w,h=screen()
    if not w then return end
    local bz=p.z+CFG.hat_offset
    local function projected(x,y,z)
        local sx,sy=project({x=x,y=y,z=z})
        if not finite(sx) or not finite(sy) then return nil end
        -- Reject near-camera projection artefacts. The hat is intended for third person.
        if sx < -w*.25 or sx>w*1.25 or sy < -h*.25 or sy>h*1.25 then return nil end
        return {x=sx,y=sy}
    end
    local tip=projected(p.x,p.y,bz+CFG.hat_height)
    local center=projected(p.x,p.y,bz)
    if not tip or not center then return end
    local outer,inner={},{}
    local minx,maxx,miny,maxy=tip.x,tip.x,tip.y,tip.y
    for i,u in ipairs(HAT_UNIT) do
        local q=projected(p.x+u[1]*CFG.hat_radius,p.y+u[2]*CFG.hat_radius,bz)
        if not q then return end
        outer[i]=q
        minx,maxx=math.min(minx,q.x),math.max(maxx,q.x)
        miny,maxy=math.min(miny,q.y),math.max(maxy,q.y)
        if CFG.hat_wire then
            local z=bz+CFG.hat_height*.48
            local r=CFG.hat_radius*.52
            inner[i]=projected(p.x+u[1]*r,p.y+u[2]*r,z)
            if not inner[i] then return end
        end
    end
    local span=math.max(maxx-minx,maxy-miny)
    if span<2 or span>math.min(w,h)*.57 or maxx<0 or minx>=w or maxy<0 or miny>=h then return end
    local fr,fg,fb,fa=CFG.hat_fill_r,CFG.hat_fill_g,CFG.hat_fill_b,CFG.hat_fill_a
    local r,g,b,a=CFG.hat_rim_r,CFG.hat_rim_g,CFG.hat_rim_b,CFG.hat_rim_a
    if CFG.hat_fill and fa>0 and fn(draw,"Triangle") then
        -- The cone is translucent, with a soft radial division from tip to rim.
        draw.Color(fr,fg,fb,channel(fa*.65))
        for i=1,HAT_SEGMENTS do
            local v,n=outer[i],outer[i%HAT_SEGMENTS+1]
            draw.Triangle(tip.x,tip.y,v.x,v.y,n.x,n.y)
        end
    end
    if a<=0 then return end
    for i=1,HAT_SEGMENTS do
        local v,n=outer[i],outer[i%HAT_SEGMENTS+1]
        if CFG.hat_glow then
            local dx,dy=n.x-v.x,n.y-v.y
            local len=math.sqrt(dx*dx+dy*dy)
            if len>.1 then
                local nx,ny=-dy/len,dx/len
                for k=-2,2 do
                    if k~=0 then line(v.x+nx*k,v.y+ny*k,n.x+nx*k,n.y+ny*k,r,g,b,a*(3-math.abs(k))*.12) end
                end
            end
        end
        line(v.x,v.y,n.x,n.y,r,g,b,a)
        if CFG.hat_wire then
            local iv,inn=inner[i],inner[i%HAT_SEGMENTS+1]
            line(iv.x,iv.y,inn.x,inn.y,r,g,b,a*.55)
            if (i-1)%3==0 then line(tip.x,tip.y,v.x,v.y,r,g,b,a*.75) end
        end
    end
end

local function clear_round()
    clear_trail()
    HEART_FX={}
    FX,HEADS,NAMES,CONTROLLERS,HURT={},{},{},{},{}
    LAST_KILL,LAST_SOUND={},{}
    LOCAL_CONTROLLER=nil
    identity_logged=nil
    last_cache=-1
    last_ignored=-1000
end
local function on_event(e)
    local name=method(e,"GetName")
    if name=="round_start" or name=="round_prestart" then clear_round();return end
    if name=="player_hurt" then on_hurt(e)
    elseif name=="player_death" then on_death(e) end
end
-- Immediate-mode settings panel: after callback suspension there is no GUI
-- object to remain on screen. All drawing and clicks happen inside Draw.
local PANEL={x=24,y=118,tab=1,drag=nil,menu=nil,menu_retry=-1000,shown=false,
    font=nil,title_font=nil,dirty=false,saved_at=0,notice="",notice_until=0}
local SETTINGS_FILE="KekokomandO Private.txt"
local LEGACY_SETTINGS_FILES={"KekokomandO_KillLightning_Settings_v24.txt","KekokomandO_KillLightning_Settings_v23.txt","KekokomandO_KillLightning_Settings_v22.txt","KekokomandO_KillLightning_Settings_v21.txt","KekokomandO_KillLightning_Settings_v20.txt","KekokomandO_KillLightning_Settings_v19.txt","KekokomandO_KillLightning_Settings_v18.txt"}
local CFG_KEYS={"enabled","r","g","b","a","duration","intensity","local_uid","sound","volume","sound_style","theme_mode","ind_enabled","ind_md","ind_hc","ind_arrows","ind_dist","ind_size","ind_font","ind_offset","ind_spacing","md_r","md_g","md_b","md_a","hc_r","hc_g","hc_b","hc_a","arrow_on_r","arrow_on_g","arrow_on_b","arrow_on_a","arrow_off_r","arrow_off_g","arrow_off_b","arrow_off_a","trail_enabled","trail_r","trail_g","trail_b","trail_a","trail_time","trail_width","trail_fade","trail_glow","hat_enabled","hat_radius","hat_height","hat_offset","hat_fill","hat_wire","hat_glow","hat_rim_r","hat_rim_g","hat_rim_b","hat_rim_a","hat_fill_r","hat_fill_g","hat_fill_b","hat_fill_a","menu_accent_custom","menu_accent_r","menu_accent_g","menu_accent_b","menu_accent_a","menu_opacity","menu_scale","heart_enabled","heart_r","heart_g","heart_b","heart_a","heart_duration","heart_size","heart_count","aa_enabled","aa_toggle","aa_left","aa_right","aa_reset","aa_front","ind_front","ind_front_idle","ind_front_dist","ind_front_size","front_on_r","front_on_g","front_on_b","front_on_a","front_off_r","front_off_g","front_off_b","front_off_a"}
local boolean_keys={enabled=true,sound=true,ind_enabled=true,ind_md=true,ind_hc=true,ind_arrows=true,trail_enabled=true,trail_fade=true,trail_glow=true,hat_enabled=true,hat_fill=true,hat_wire=true,hat_glow=true,menu_accent_custom=true,heart_enabled=true,aa_enabled=true,aa_toggle=true,ind_front=true,ind_front_idle=true}
local limits={r={0,255},g={0,255},b={0,255},a={0,255},duration={250,1500},
    intensity={1,5},local_uid={-1,127},volume={0,100},sound_style={MIN_SOUND_MODE,MAX_SOUND_MODE},
    theme_mode={1,4},ind_dist={10,90},ind_size={3,15},ind_font={8,18},ind_offset={10,60},ind_spacing={8,24},trail_time={1,8},trail_width={1,7},hat_radius={10,30},hat_height={5,25},hat_offset={1,20},menu_opacity={30,100},menu_scale={75,150},heart_duration={500,2500},heart_size={6,26},heart_count={1,8},aa_left={0,255},aa_right={0,255},aa_reset={0,255},aa_front={0,255},ind_front_dist={10,90},ind_front_size={3,15}}
for _,prefix in ipairs({"md","hc","arrow_on","arrow_off","front_on","front_off","trail","hat_rim","hat_fill","menu_accent","heart"}) do
    for _,suffix in ipairs({"r","g","b","a"}) do limits[prefix.."_"..suffix]={0,255} end
end
local function notice(message)
    PANEL.notice=message;PANEL.notice_until=clock()+3
end
local function settings_text()
    local lines={}
    for _,key in ipairs(CFG_KEYS) do
        local value=CFG[key]
        lines[#lines+1]=key.."="..tostring(value)
    end
    return table.concat(lines,"\n").."\n"
end
local function save_settings(quiet)
    local writer=fn(file,"Write")
    if not writer then
        if not quiet then notice("Save unavailable");log("Settings file.Write unavailable") end
        return false
    end
    local content=settings_text()
    local ok,result=pcall(writer,SETTINGS_FILE,content)
    if not ok or result==false then
        if not quiet then notice("Save failed");log("Settings save failed: "..tostring(result)) end
        return false
    end
    local reader=fn(file,"Read")
    if reader then
        local check=call(reader,SETTINGS_FILE)
        if check~=content then
            if not quiet then notice("Save not verified");log("Settings could not be read back") end
            return false
        end
    end
    PANEL.dirty=false;PANEL.saved_at=clock()
    if not quiet then notice("Settings saved");log("Settings saved: "..SETTINGS_FILE) end
    return true
end
local function load_settings(quiet)
    local content=call(fn(file,"Read"),SETTINGS_FILE)
    local imported=false
    if type(content)~="string" or #content==0 then
        for _,path in ipairs(LEGACY_SETTINGS_FILES) do
            content=call(fn(file,"Read"),path)
            if type(content)=="string" and #content>0 then imported=true;break end
        end
    end
    if type(content)~="string" or #content==0 or #content>8192 then
        if not quiet then notice("No saved settings") end
        return false
    end
    local values_read={}
    for key,value in content:gmatch("([%w_]+)=([^\r\n]*)") do
        local range=limits[key]
        if range then
            local number=tonumber(value)
            if finite(number) then
                CFG[key]=math.floor(clamp(number,range[1],range[2])+.5);values_read[key]=true
            end
        elseif boolean_keys[key] then
            local boolean=bool_value(value)
            if boolean~=nil then CFG[key]=boolean;values_read[key]=true end
        end
    end
    -- Older versions used the same colors and dimensions on all AA arrows.
    -- Seed the new independent controls from the user's previous values once.
    if not values_read.ind_front_dist then CFG.ind_front_dist=CFG.ind_dist;imported=true end
    if not values_read.ind_front_size then CFG.ind_front_size=CFG.ind_size;imported=true end
    for _,suffix in ipairs({"r","g","b","a"}) do
        for _,state in ipairs({"on","off"}) do
            local key="front_"..state.."_"..suffix
            if not values_read[key] then CFG[key]=CFG["arrow_"..state.."_"..suffix];imported=true end
        end
    end
    local seen={}
    for _,key in ipairs({"aa_left","aa_right","aa_reset","aa_front"}) do
        local v=CFG[key]
        if v~=0 and seen[v] then CFG[key]=0 else seen[v]=true end
    end
    PANEL.picker=nil;PANEL.dirty=imported;identity_logged=nil
    if not quiet then notice("Settings restored");log("Settings restored") end
    return true
end
local function change_setting(key,value)
    if CFG[key]~=value then
        CFG[key]=value;PANEL.dirty=true
        if key=="local_uid" then identity_logged=nil end
    end
end
local function resolve_menu(t)
    local active=bool_value(method(PANEL.menu,"IsActive"))
    if active~=nil then return active end
    if t<PANEL.menu_retry or t-PANEL.menu_retry>=.5 then
        PANEL.menu_retry=t
        for _,name in ipairs({"Menu","MENU"}) do
            local obj=call(fn(gui,"Reference"),name)
            local state=bool_value(method(obj,"IsActive"))
            if state~=nil then PANEL.menu=obj;return state end
        end
    end
    return false
end
-- Manual Anti-Aim: key controls for the existing native yaw offset only.
local AA_PATH="rbot.antiaim.yaw.yawoffset"
local AA={original=nil,last_applied=nil,status="Disabled",capture=nil,armed_at=0,held={},capture_held={}}
local AA_KEYS={4,5,6,32,33,34,35,36,37,38,39,40,45,46}
for k=48,57 do AA_KEYS[#AA_KEYS+1]=k end
for k=65,90 do AA_KEYS[#AA_KEYS+1]=k end
for k=96,105 do AA_KEYS[#AA_KEYS+1]=k end
for k=112,123 do AA_KEYS[#AA_KEYS+1]=k end
table.sort(AA_KEYS)
local AA_KEY_NAMES={[0]="None",[4]="Mouse3",[5]="Mouse4",[6]="Mouse5",[32]="Space",[33]="PgUp",[34]="PgDn",
    [35]="End",[36]="Home",[37]="Left",[38]="Up",[39]="Right",[40]="Down",[45]="Insert",[46]="Delete"}
for k=48,57 do AA_KEY_NAMES[k]=string.char(k) end
for k=65,90 do AA_KEY_NAMES[k]=string.char(k) end
for k=96,105 do AA_KEY_NAMES[k]="Num "..(k-96) end
for k=112,123 do AA_KEY_NAMES[k]="F"..(k-111) end
local function aa_keyname(k) return AA_KEY_NAMES[k] or "None" end
local function aa_offset()
    local v=call(fn(gui,"GetValue"),AA_PATH)
    if type(v)=="string" then v=v:gsub('"','') end
    v=numeric_value(v)
    if finite(v) and v>=-180 and v<=180 then return v end
end
local function aa_is_front(v)
    return v==180 or v==-180
end
local function aa_same(a,b)
    return a==b or (aa_is_front(a) and aa_is_front(b))
end
local function aa_direction(v)
    if v==-90 then return "Left (-90)" end
    if v==90 then return "Right (+90)" end
    if aa_is_front(v) then return "Front (180)" end
    if v==0 then return "Neutral (0)" end
    return "Native yaw: "..tostring(v)
end
local function aa_write(v)
    if aa_same(aa_offset(),v) then return true end
    local setter=fn(gui,"SetValue")
    local command=fn(gui,"Command")
    -- Some builds normalize an exact 180-degree offset to -180.
    local choices=aa_is_front(v) and {v,-v} or {v}
    for _,value in ipairs(choices) do
        if setter then
            pcall(setter,AA_PATH,value)
            if aa_same(aa_offset(),v) then return true end
            pcall(setter,AA_PATH,tostring(value))
            if aa_same(aa_offset(),v) then return true end
        end
        if command then
            pcall(command,AA_PATH.." "..tostring(value))
            if aa_same(aa_offset(),v) then return true end
        end
    end
    return false
end
local function aa_status(s)
    if AA.status~=s then AA.status=s;log("Manual AA: "..s) end
end
local function aa_release()
    if AA.original==nil then return true end
    local current=aa_offset()
    -- A deliberate external change takes precedence over our old snapshot.
    if current~=nil and not aa_same(current,AA.last_applied) then
        AA.original=nil;AA.last_applied=nil;return true
    end
    if current~=nil and aa_write(AA.original) then
        AA.original=nil;AA.last_applied=nil;return true
    end
    aa_status("Restore unavailable - check yaw");return false
end
local function aa_select(direction)
    if not CFG.aa_enabled then return false end
    local current=aa_offset()
    if current==nil then aa_status("Native yaw unavailable");return false end
    if bool_value(call(fn(gui,"GetValue"),"rbot.antiaim.enabled"))==false then
        aa_status("Enable native Anti-Aim first");return false
    end
    local wanted=direction*90
    if direction~=0 and CFG.aa_toggle and aa_same(current,wanted) then wanted=0 end
    if aa_same(current,wanted) then
        aa_status(aa_direction(wanted))
        return true
    end
    if AA.original==nil then AA.original=current end
    if not aa_write(wanted) then
        -- If the API altered anything, attempt to roll back immediately.
        local after=aa_offset()
        if after~=nil and after~=current then
            aa_write(current)
            after=aa_offset()
            if after~=nil and after~=current then AA.last_applied=after end
        end
        if AA.last_applied==nil and aa_offset()==current then AA.original=nil end
        aa_status("Yaw write failed - see console")
        return false
    end
    AA.last_applied=aa_offset() or wanted
    aa_status(aa_direction(wanted))
    return true
end
local function aa_set_key(field,k)
    if field~="aa_left" and field~="aa_right" and field~="aa_reset" and field~="aa_front" then return false end
    if not AA_KEY_NAMES[k] then return false end
    if k~=0 then
        for _,other in ipairs({"aa_left","aa_right","aa_reset","aa_front"}) do
            if other~=field and CFG[other]==k then notice("Key already assigned");return false end
        end
    end
    change_setting(field,k);return true
end
local function aa_keyedge(k,held)
    if k==0 or not AA_KEY_NAMES[k] then return false end
    local down=bool_value(call(fn(input,"IsButtonDown"),k))
    local pressed=bool_value(call(fn(input,"IsButtonPressed"),k))
    local edge
    if down~=nil then
        edge=(down and not held[k]) or (pressed==true and not held[k])
        held[k]=down or pressed==true
    else
        edge=pressed==true and not held[k];held[k]=pressed==true
    end
    return edge
end
local function aa_poll(t,menu_open)
    local l=aa_keyedge(CFG.aa_left,AA.held)
    local r=aa_keyedge(CFG.aa_right,AA.held)
    local n=aa_keyedge(CFG.aa_reset,AA.held)
    local f=aa_keyedge(CFG.aa_front,AA.held)
    if not CFG.aa_enabled then
        if AA.original~=nil then
            if aa_release() then aa_status("Disabled / yaw restored") end
        elseif AA.status~="Disabled / yaw restored" then aa_status("Disabled") end
    end
    if not menu_open then AA.capture=nil end
    if menu_open and AA.capture then
        if t-AA.armed_at<.15 then return end
        if bool_value(call(fn(input,"IsButtonPressed"),27))==true then AA.capture=nil;return end
        if bool_value(call(fn(input,"IsButtonPressed"),8))==true then aa_set_key(AA.capture,0);AA.capture=nil;return end
        for _,k in ipairs(AA_KEYS) do
            if aa_keyedge(k,AA.capture_held) then
                aa_set_key(AA.capture,k);AA.capture=nil;return
            end
        end
    end
    if not CFG.aa_enabled or menu_open then return end
    local lp=local_player()
    if not lp or bool_value(method(lp,"IsAlive"))~=true then return end
    -- All input is user-triggered, one transition per keypress; no per-tick forcing.
    if n then aa_select(0)
    elseif f then aa_select(2)
    elseif l and not r then aa_select(-1)
    elseif r and not l then aa_select(1) end
end
local function aa_display()
    if not CFG.aa_enabled then return AA.status end
    if bool_value(call(fn(gui,"GetValue"),"rbot.antiaim.enabled"))==false then return "Native Anti-Aim disabled" end
    local v=aa_offset()
    if v==nil then return "Native yaw unavailable" end
    if AA.status:find("failed",1,true) or AA.status:find("unavailable",1,true) then return AA.status end
    return aa_direction(v)
end

-- Original panel layout. Four manually selected themes.
local THEMES={
    {name="Dark",bg={24,26,31},surface={36,39,46},header={29,32,38},accent={226,85,90},text={239,240,244},muted={161,166,179},track={58,62,72}},
    {name="Light",bg={240,242,246},surface={222,226,233},header={250,251,253},accent={185,52,65},text={30,34,42},muted={86,95,108},track={188,195,207}},
    {name="Blue",bg={18,32,53},surface={29,49,75},header={24,41,64},accent={83,153,239},text={234,242,255},muted={159,184,213},track={54,76,105}},
    {name="KekokomandO",bg={15,13,13,213},surface={31,29,29,226},header={24,20,20,232},accent={218,27,36},text={240,238,237},muted={171,163,162},track={61,53,54,235}}
}
local function luma(c) return c[1]*.2126+c[2]*.7152+c[3]*.0722 end
local function mix(a,b,t)
    return {channel(a[1]+(b[1]-a[1])*t),channel(a[2]+(b[2]-a[2])*t),channel(a[3]+(b[3]-a[3])*t)}
end
local function refresh_theme(t)
    local sig=table.concat({CFG.theme_mode,CFG.menu_opacity,tostring(CFG.menu_accent_custom),CFG.menu_accent_r,CFG.menu_accent_g,CFG.menu_accent_b,CFG.menu_accent_a},":")
    if PANEL.theme_signature==sig and PANEL.palette then return end
    PANEL.theme_signature=sig
    local changed=PANEL.theme_mode~=CFG.theme_mode
    PANEL.theme_mode=CFG.theme_mode
    local preset=THEMES[CFG.theme_mode] or THEMES[4]
    local p={}
    for k,v in pairs(preset) do p[k]=v end
    if CFG.menu_accent_custom then p.accent={CFG.menu_accent_r,CFG.menu_accent_g,CFG.menu_accent_b,CFG.menu_accent_a} end
    p.selected=mix(p.surface,p.accent,.35*(p.accent[4] or 255)/255)
    p.hover=mix(p.surface,p.text,.08)
    p.border=mix(p.bg,p.text,.16)
    if CFG.theme_mode==4 then
        p.selected[4]=224;p.hover[4]=230;p.border[4]=188
    end
    p.knob=luma(p.accent)<135 and {255,255,255} or {22,25,30}
    -- Apply opacity to backgrounds and controls, not labels or color previews.
    for _,key in ipairs({"bg","surface","header","track","selected","hover","border"}) do
        local c=p[key]
        p[key]={c[1],c[2],c[3],channel((c[4] or 255)*CFG.menu_opacity/100)}
    end
    PANEL.palette=p
    if changed then log("Theme: "..p.name) end
end
local function panel_rect(x,y,w,h,c)
    if w<=0 or h<=0 then return end
    local z=PANEL.ui_scale or 1
    local x1,y1,x2,y2=math.floor(x*z),math.floor(y*z),math.floor((x+w)*z),math.floor((y+h)*z)
    if x2<=x1 or y2<=y1 then return end
    draw.Color(c[1],c[2],c[3],c[4] or 255)
    draw.FilledRect(x1,y1,x2,y2)
end
local function panel_text(x,y,text,c,heading)
    local font=heading and PANEL.title_font or PANEL.font
    if font then draw.SetFont(font) end
    local z=PANEL.ui_scale or 1
    draw.Color(c[1],c[2],c[3],c[4] or 255)
    draw.Text(math.floor(x*z),math.floor(y*z),tostring(text))
end
-- Visual HSV/RGBA picker drawn with the same reliable primitive calls as
-- the menu. No native GUI object persists after the Draw callback stops.
local COLOR_FIELDS={
    lightning={label="Lightning",keys={"r","g","b","a"}},
    heart={label="Hearts",keys={"heart_r","heart_g","heart_b","heart_a"}},
    md={label="Minimum Damage",keys={"md_r","md_g","md_b","md_a"}},
    hc={label="Hit Chance",keys={"hc_r","hc_g","hc_b","hc_a"}},
    arrow_on={label="Active arrows",keys={"arrow_on_r","arrow_on_g","arrow_on_b","arrow_on_a"}},
    arrow_off={label="Inactive arrows",keys={"arrow_off_r","arrow_off_g","arrow_off_b","arrow_off_a"}},
    front_on={label="Front active",keys={"front_on_r","front_on_g","front_on_b","front_on_a"}},
    front_off={label="Front inactive",keys={"front_off_r","front_off_g","front_off_b","front_off_a"}},
    trail={label="Foot Trail",keys={"trail_r","trail_g","trail_b","trail_a"}},
    hat_rim={label="Hat outline",keys={"hat_rim_r","hat_rim_g","hat_rim_b","hat_rim_a"}},
    hat_fill={label="Hat surface",keys={"hat_fill_r","hat_fill_g","hat_fill_b","hat_fill_a"}},
    menu_accent={label="Menu accent",keys={"menu_accent_r","menu_accent_g","menu_accent_b","menu_accent_a"}}
}
local function config_color(id)
    if id=="menu_accent" and not CFG.menu_accent_custom then
        local c=THEMES[CFG.theme_mode].accent
        return {c[1],c[2],c[3],c[4] or 255}
    end
    local k=COLOR_FIELDS[id].keys
    return {CFG[k[1]],CFG[k[2]],CFG[k[3]],CFG[k[4]]}
end
local function rgb_to_hsv(c)
    local r,g,b=c[1]/255,c[2]/255,c[3]/255
    local hi,lo=math.max(r,g,b),math.min(r,g,b)
    local d=hi-lo
    local h=0
    if d>0 then
        if hi==r then h=((g-b)/d)%6
        elseif hi==g then h=(b-r)/d+2
        else h=(r-g)/d+4 end
        h=h/6
    end
    return h,hi>0 and d/hi or 0,hi
end
local function hsv_to_rgb(h,s,v)
    h=(h%1)*6
    local c=v*s
    local x=c*(1-math.abs(h%2-1))
    local m=v-c
    local r,g,b
    if h<1 then r,g,b=c,x,0
    elseif h<2 then r,g,b=x,c,0
    elseif h<3 then r,g,b=0,c,x
    elseif h<4 then r,g,b=0,x,c
    elseif h<5 then r,g,b=x,0,c
    else r,g,b=c,0,x end
    return {channel((r+m)*255),channel((g+m)*255),channel((b+m)*255)}
end
local function checker(x,y,w,h,cell)
    for iy=0,math.ceil(h/cell)-1 do
        for ix=0,math.ceil(w/cell)-1 do
            local q=(ix+iy)%2==0 and 185 or 100
            panel_rect(x+ix*cell,y+iy*cell,math.min(cell,w-ix*cell),math.min(cell,h-iy*cell),{q,q,q})
        end
    end
end
local function color_swatch(x,y,w,h,c)
    panel_rect(x-1,y-1,w+2,h+2,{88,88,94})
    checker(x,y,w,h,6)
    panel_rect(x,y,w,h,c)
end
local function open_picker(id,x,y)
    local c=config_color(id)
    local h,s,v=rgb_to_hsv(c)
    PANEL.picker={id=id,x=x,y=y,h=h,s=s,v=v,a=c[4],grab=nil}
end
local function picker_apply(p)
    local c=hsv_to_rgb(p.h,p.s,p.v)
    local k=COLOR_FIELDS[p.id].keys
    for i=1,3 do change_setting(k[i],c[i]) end
    change_setting(k[4],p.a)
    if p.id=="menu_accent" then change_setting("menu_accent_custom",true) end
end
local function draw_color_picker(mx,my,pressed,down,sw,sh)
    local cp=PANEL.picker
    if not cp then return end
    local W,H=258,252
    local x,y=clamp(cp.x,0,math.max(0,sw-W)),clamp(cp.y,0,math.max(0,sh-H))
    local sx,sy,ww,hh=x+14,y+36,184,126
    local hx,hyw=x+211,18
    local ax,ay,aw,ah=x+14,y+185,215,14
    local function hit(a,b,w,h) return mx>=a and mx<a+w and my>=b and my<b+h end
    if pressed then
        if not hit(x,y,W,H) or hit(x+184,y+218,60,24) then PANEL.picker=nil;return end
        if hit(sx,sy,ww,hh) then cp.grab="sv"
        elseif hit(hx,sy,hyw,hh) then cp.grab="h"
        elseif hit(ax,ay,aw,ah) then cp.grab="a" end
    end
    if cp.grab and (down or pressed) then
        if cp.grab=="sv" then
            cp.s=clamp((mx-sx)/ww,0,1);cp.v=1-clamp((my-sy)/hh,0,1)
        elseif cp.grab=="h" then cp.h=clamp((my-sy)/hh,0,.999999)
        else cp.a=channel(clamp((mx-ax)/aw,0,1)*255) end
        picker_apply(cp)
    elseif not down then cp.grab=nil end
    -- Opaque popup keeps the spectrum readable in every translucent theme.
    local p=PANEL.palette
    local popupbg=luma(p.bg)<145 and {25,25,29} or {245,246,249}
    local popuptext=luma(popupbg)<145 and {242,242,245} or {24,25,30}
    local subtle=mix(popupbg,popuptext,.65)
    panel_rect(x+3,y+4,W,H,{0,0,0,100})
    panel_rect(x-1,y-1,W+2,H+2,p.border)
    panel_rect(x,y,W,H,popupbg)
    panel_rect(x,y,W,3,p.accent)
    panel_text(x+14,y+12,COLOR_FIELDS[cp.id].label,popuptext,true)
    -- Grid samples are independent of the cursor; selection itself is full precision.
    local nx,ny=28,21
    if cp.cache_h~=cp.h then
        cp.cache_h=cp.h;cp.grid={}
        for row=0,ny-1 do
            for col=0,nx-1 do cp.grid[#cp.grid+1]=hsv_to_rgb(cp.h,col/(nx-1),1-row/(ny-1)) end
        end
    end
    local n=0
    for row=0,ny-1 do
        local y0=math.floor(sy+row*hh/ny)
        local y1=math.floor(sy+(row+1)*hh/ny)
        for col=0,nx-1 do
            local x0=math.floor(sx+col*ww/nx)
            local x1=math.floor(sx+(col+1)*ww/nx)
            n=n+1;panel_rect(x0,y0,x1-x0,y1-y0,cp.grid[n])
        end
    end
    for i=0,41 do
        local y0=math.floor(sy+i*hh/42)
        local y1=math.floor(sy+(i+1)*hh/42)
        panel_rect(hx,y0,hyw,y1-y0,hsv_to_rgb(i/42,1,1))
    end
    -- Bordered handles contrast with both bright and dark colors.
    local cx=clamp(sx+cp.s*ww,sx+3,sx+ww-3)
    local cy=clamp(sy+(1-cp.v)*hh,sy+3,sy+hh-3)
    panel_rect(cx-4,cy-4,8,8,{0,0,0})
    panel_rect(cx-3,cy-3,6,6,{255,255,255})
    panel_rect(cx-2,cy-2,4,4,config_color(cp.id))
    local hy=clamp(sy+cp.h*hh,sy+2,sy+hh-2)
    panel_rect(hx-2,hy-2,hyw+4,4,{0,0,0})
    panel_rect(hx-1,hy-1,hyw+2,2,{255,255,255})
    panel_text(ax,y+168,"Opacity",subtle)
    panel_text(x+194,y+168,tostring(math.floor(cp.a/255*100+.5)).."%",subtle)
    checker(ax,ay,aw,ah,5)
    local c=config_color(cp.id)
    for i=0,31 do
        local x0=math.floor(ax+i*aw/32)
        local x1=math.floor(ax+(i+1)*aw/32)
        panel_rect(x0,ay,x1-x0,ah,{c[1],c[2],c[3],channel(i/31*255)})
    end
    local ap=clamp(ax+cp.a/255*aw,ax+2,ax+aw-2)
    panel_rect(ap-2,ay-2,4,ah+4,{0,0,0})
    panel_rect(ap-1,ay-1,2,ah+2,{255,255,255})
    color_swatch(x+14,y+219,28,20,c)
    panel_text(x+49,y+222,string.format("#%02X%02X%02X",c[1],c[2],c[3]),popuptext)
    local btn=hit(x+184,y+218,60,24) and mix(p.accent,popuptext,.14) or p.accent
    panel_rect(x+184,y+218,60,24,btn)
    panel_text(x+198,y+223,"Done",luma(btn)<145 and {255,255,255} or {20,20,22})
end

local function draw_panel(t)
    if not resolve_menu(t) then
        if PANEL.shown and PANEL.dirty then save_settings(true) end
        PANEL.shown=false;PANEL.drag=nil;PANEL.down=false;PANEL.picker=nil
        return
    end
    if not PANEL.shown then
        PANEL.shown=true
        if not PANEL.reported then log("Draw-only settings panel visible");PANEL.reported=true end
    end
    local pixels_w,pixels_h=screen()
    if not pixels_w then return end
    -- Work in logical UI units; scale every primitive, font, mouse hit-test and popup.
    -- Keep the full panel visible on smaller displays.
    local scale=math.min(CFG.menu_scale/100,pixels_w/390,pixels_h/665)
    local old_scale=PANEL.ui_scale or 1
    if math.abs(old_scale-scale)>.0001 then
        PANEL.x=PANEL.x*old_scale/scale;PANEL.y=PANEL.y*old_scale/scale
        PANEL.drag=nil;PANEL.picker=nil
    end
    PANEL.ui_scale=scale
    local sw,sh=pixels_w/scale,pixels_h/scale
    local font_size=math.max(7,math.floor(12*scale+.5))
    if PANEL.font_size~=font_size or not PANEL.font then
        PANEL.font=call(fn(draw,"CreateFont"),"Verdana",font_size,500)
        PANEL.title_font=call(fn(draw,"CreateFont"),"Verdana",math.max(9,math.floor(14*scale+.5)),700)
        PANEL.font_size=font_size
    end
    refresh_theme(t)
    local p=PANEL.palette
    local mx,my=call(fn(input,"GetMousePos"))
    if not finite(mx) or not finite(my) then mx,my=-10000,-10000 else mx,my=mx/scale,my/scale end
    local down=bool_value(call(fn(input,"IsButtonDown"),1))
    local pressed=bool_value(call(fn(input,"IsButtonPressed"),1))
    if down==nil then down=pressed==true end
    if pressed==nil then pressed=down and not PANEL.down end
    PANEL.down=down
    if PANEL.pending_tab then PANEL.tab=PANEL.pending_tab;PANEL.pending_tab=nil end
    local W,bodyH=382,({515,442,632,347,435,325,402})[PANEL.tab]
    local H=bodyH+32
    local had_picker=PANEL.picker~=nil
    local function inside(x,y,w,h)
        return mx>=x and mx<x+w and my>=y and my<y+h
    end
    if pressed and not had_picker and inside(PANEL.x,PANEL.y,W-138,39) then
        PANEL.drag="window";PANEL.dx=mx-PANEL.x;PANEL.dy=my-PANEL.y
    end
    if PANEL.drag=="window" and down then
        PANEL.x=mx-PANEL.dx;PANEL.y=my-PANEL.dy
    elseif not down then PANEL.drag=nil end
    PANEL.x=clamp(PANEL.x,0,math.max(0,sw-W));PANEL.y=clamp(PANEL.y,0,math.max(0,sh-H))
    local x,y=PANEL.x,PANEL.y
    local bx=x+14
    local bw=W-28
    panel_rect(x-1,y-1,W+2,H+2,p.border)
    panel_rect(x,y,W,H,p.bg)
    panel_rect(x,y,W,39,p.header)
    panel_rect(x,y,3,39,p.accent)
    panel_text(x+13,y+12,"KekokomandO | Private",p.text,true)
    local function button(label,xx,yy,ww,hh,action,selected)
        local hover=inside(xx,yy,ww,hh)
        panel_rect(xx,yy,ww,hh,selected and p.selected or (hover and p.hover or p.surface))
        if selected then panel_rect(xx,yy+hh-2,ww,2,p.accent) end
        panel_text(xx+8,yy+math.floor((hh-14)/2),label,p.text)
        if pressed and hover and not PANEL.drag and not had_picker and not PANEL.picker then action() end
    end
    local theme_label=p.name
    button(theme_label,x+W-136,y+8,124,24,function()
        change_setting("theme_mode",(CFG.theme_mode%4)+1);refresh_theme(t)
    end)
    local tabs={{1,"Kill Effect"},{2,"Kill sound"},{3,"Indicators"},{7,"Manual AA"},
        {4,"Foot Trail"},{5,"China Hat"},{6,"Menu Settings"}}
    for i,item in ipairs(tabs) do
        local id,label=item[1],item[2]
        local function select_tab() PANEL.pending_tab=id;AA.capture=nil end
        if i<=4 then button(label,bx+(i-1)*90,y+48,84,28,select_tab,PANEL.tab==id)
        else button(label,bx+(i-5)*120,y+80,114,28,select_tab,PANEL.tab==id) end
    end
    y=y+32
    panel_rect(bx,y+83,bw,1,p.border)
    local function toggle(label,key,yy)
        local hover=inside(bx,yy,bw,24)
        panel_text(bx,yy+4,label,p.text)
        local on=CFG[key]
        panel_rect(x+W-56,yy+3,42,18,on and p.accent or p.track)
        panel_rect(x+W-(on and 33 or 53),yy+6,16,12,on and p.knob or p.muted)
        if pressed and hover and not PANEL.drag and not had_picker and not PANEL.picker then change_setting(key,not on) end
    end
    local function slider(label,key,yy,lo,hi,step,accent)
        local sx,swidth=x+182,138
        panel_text(bx,yy+3,label,p.text)
        panel_rect(sx,yy+9,swidth,5,p.track)
        local f=clamp((CFG[key]-lo)/(hi-lo),0,1)
        panel_rect(sx,yy+9,swidth*f,5,accent or p.accent)
        panel_rect(sx+swidth*f-2,yy+5,4,13,p.text)
        panel_text(sx+swidth+9,yy+2,tostring(CFG[key]),p.muted)
        if pressed and inside(sx-5,yy,swidth+10,23) and not PANEL.drag and not had_picker and not PANEL.picker then PANEL.drag=key end
        if PANEL.drag==key and (down or pressed) then
            local v=lo+math.floor(clamp((mx-sx)/swidth,0,1)*(hi-lo)/step+.5)*step
            change_setting(key,math.floor(clamp(v,lo,hi)+.5))
        end
    end
    local function color_control(id,label,xx,yy,ww)
        local swatch_x=xx+ww-48
        panel_text(xx,yy+4,label,p.text)
        color_swatch(swatch_x,yy+2,46,19,config_color(id))
        if pressed and not had_picker and not PANEL.picker and not PANEL.drag and inside(xx,yy,ww,24) then
            open_picker(id,swatch_x-178,yy+26)
        end
    end
    if PANEL.tab==1 then
        toggle("Kill lightning","enabled",y+92)
        color_control("lightning","Lightning color",bx,y+120,bw)
        slider("Duration (ms)","duration",y+151,250,1500,50)
        slider("Glow intensity","intensity",y+178,1,5,1)
        button("Preview lightning",bx,y+207,bw,26,function() spawn(nil,true) end)
        panel_rect(bx,y+241,bw,1,p.border)
        toggle("Kill hearts","heart_enabled",y+247)
        color_control("heart","Heart color",bx,y+275,bw)
        slider("Duration (ms)","heart_duration",y+306,500,2500,100)
        slider("Heart size","heart_size",y+333,6,26,1)
        slider("Heart count","heart_count",y+360,1,8,1)
        button("Preview hearts",bx,y+389,bw,26,function() spawn_hearts(nil,true) end)
        slider("Local UID (-1 Auto)","local_uid",y+427,-1,127,1)
    elseif PANEL.tab==2 then
        toggle("Enable kill sound","sound",y+92)
        panel_text(bx,y+123,"Sound type",p.muted)
        panel_text(x+138,y+123,SOUND_BANK[CFG.sound_style].name,p.text,true)
        slider("Volume (%)","volume",y+146,0,100,1)
        panel_text(bx,y+176,"Embedded sounds (14)",p.muted)
        for mode=MIN_SOUND_MODE,MAX_SOUND_MODE do
            local id=mode
            local i=mode-MIN_SOUND_MODE
            button(SOUND_BANK[mode].name,bx+(i%3)*120,y+194+math.floor(i/3)*29,114,25,
                function() change_setting("sound_style",id) end,CFG.sound_style==mode)
        end
        button("Test kill sound",bx,y+345,bw,28,function()
            if play_sound(true) then notice("Sound requested") else notice("Sound failed - see console") end
        end)
    elseif PANEL.tab==3 then
        toggle("Enable indicators","ind_enabled",y+92)
        toggle("Minimum Damage (MD)","ind_md",y+119)
        toggle("Hit Chance (HC)","ind_hc",y+146)
        toggle("Manual AA arrows","ind_arrows",y+173)
        toggle("Front AA arrow","ind_front",y+200)
        toggle("Show inactive front","ind_front_idle",y+227)
        panel_rect(bx,y+257,bw,1,p.border)
        color_control("md","MD text",bx,y+267,170)
        color_control("hc","HC text",bx+184,y+267,170)
        color_control("arrow_on","Side active",bx,y+297,170)
        color_control("arrow_off","Side inactive",bx+184,y+297,170)
        color_control("front_on","Front active",bx,y+327,170)
        color_control("front_off","Front inactive",bx+184,y+327,170)
        panel_rect(bx,y+357,bw,1,p.border)
        slider("Arrow distance","ind_dist",y+369,10,90,1)
        slider("Arrow size","ind_size",y+397,3,15,1)
        slider("Front distance","ind_front_dist",y+425,10,90,1)
        slider("Front size","ind_front_size",y+453,3,15,1)
        slider("Font size","ind_font",y+481,8,18,1)
        slider("Text offset","ind_offset",y+509,10,60,1)
        slider("Line spacing","ind_spacing",y+537,8,24,1)
    elseif PANEL.tab==4 then
        toggle("Enable foot trail","trail_enabled",y+92)
        color_control("trail","Trail color",bx,y+124,bw)
        panel_rect(bx,y+155,bw,1,p.border)
        slider("Duration (seconds)","trail_time",y+169,1,8,1)
        slider("Line width","trail_width",y+196,1,7,1)
        toggle("Fade out","trail_fade",y+225)
        toggle("Glow","trail_glow",y+252)
    elseif PANEL.tab==5 then
        toggle("Enable China Hat","hat_enabled",y+92)
        color_control("hat_rim","Outline / glow",bx,y+124,bw)
        color_control("hat_fill","Surface color",bx,y+152,bw)
        panel_rect(bx,y+181,bw,1,p.border)
        slider("Radius","hat_radius",y+192,10,30,1)
        slider("Cone height","hat_height",y+220,5,25,1)
        slider("Head offset","hat_offset",y+248,1,20,1)
        toggle("Fill surface","hat_fill",y+280)
        toggle("Wireframe","hat_wire",y+307)
        toggle("Glow","hat_glow",y+334)
    elseif PANEL.tab==7 then
        toggle("Enable Manual AA","aa_enabled",y+92)
        toggle("Press again to reset","aa_toggle",y+119)
        panel_rect(bx,y+147,bw,1,p.border)
        local function key_row(label,key,yy)
            panel_text(bx,yy+5,label,p.text)
            local capturing=AA.capture==key
            button(capturing and "Press key..." or aa_keyname(CFG[key]),x+W-150,yy,136,24,function()
                AA.capture=key;AA.armed_at=t;AA.capture_held={}
                for _,k in ipairs(AA_KEYS) do
                    AA.capture_held[k]=bool_value(call(fn(input,"IsButtonDown"),k))==true
                end
            end,capturing)
        end
        key_row("Left (-90)", "aa_left",y+156)
        key_row("Right (+90)", "aa_right",y+184)
        key_row("Front (180)", "aa_front",y+212)
        key_row("Reset (0)", "aa_reset",y+240)
        panel_text(bx,y+273,AA.capture and "Esc: cancel | Backspace: clear" or "State: "..aa_display(),p.muted)
        panel_text(bx,y+297,"Native Anti-Aim must be enabled.",p.muted)
        panel_text(bx,y+317,"Remove conflicting native yaw binds.",p.muted)
    else
        panel_text(bx,y+92,"Theme",p.text,true)
        for i,preset in ipairs(THEMES) do
            local mode=i
            local widths={72,72,72,120}
            local starts={0,78,156,234}
            button(preset.name,bx+starts[i],y+112,widths[i],26,function() change_setting("theme_mode",mode) end,CFG.theme_mode==i)
        end
        color_control("menu_accent","Accent color",bx,y+150,bw)
        toggle("Custom accent","menu_accent_custom",y+180)
        slider("UI opacity (%)","menu_opacity",y+211,30,100,1)
        panel_text(bx,y+244,"DPI scale",p.text)
        for i,v in ipairs({75,100,125,150}) do
            local value=v
            button(tostring(value).."%",x+126+(i-1)*59,y+239,55,25,function() change_setting("menu_scale",value) end,CFG.menu_scale==value)
        end
    end
    local footer=y+bodyH-49
    panel_rect(bx,footer-7,bw,1,p.border)
    button("Save settings",bx,footer,173,26,function() save_settings(false) end)
    button("Reload settings",bx+181,footer,173,26,function() load_settings(false) end)
    if t<PANEL.notice_until then panel_text(bx,footer+29,PANEL.notice,p.muted) end
    if PANEL.picker then draw_color_picker(mx,my,pressed and had_picker,down,sw,sh) end
    if PANEL.dirty and not down and t-PANEL.saved_at>=.75 then
        PANEL.saved_at=t;save_settings(true)
    end
end

load_settings(true)

-- Integrated from the user's original KekokomandO Indicators.
-- All indicator settings are read-only with respect to the game.
local weapon_groups = {
    [1]  = "hpistol",
    [2]  = "pistol",
    [3]  = "pistol",
    [4]  = "pistol",
    [7]  = "rifle",
    [8]  = "rifle",
    [9]  = "sniper",
    [10] = "rifle",
    [11] = "asniper",
    [13] = "rifle",
    [14] = "lmg",
    [16] = "rifle",
    [17] = "smg",
    [19] = "smg",
    [23] = "smg",
    [24] = "smg",
    [25] = "shotgun",
    [26] = "smg",
    [27] = "shotgun",
    [28] = "lmg",
    [29] = "shotgun",
    [30] = "pistol",
    [31] = "zeus",
    [32] = "pistol",
    [33] = "smg",
    [34] = "smg",
    [35] = "shotgun",
    [36] = "pistol",
    [38] = "asniper",
    [39] = "rifle",
    [40] = "scout",
    [60] = "rifle",
    [61] = "pistol",
    [63] = "pistol",
    [64] = "hpistol"
}
local IND={font=nil,size=nil}
local function indicator_value(path)
    local v=numeric_value(call(fn(gui,"GetValue"),path))
    if finite(v) then return v end
end
local function indicator_text(x,y,text,c)
    local tw=call(fn(draw,"GetTextSize"),text)
    if not finite(tw) then return end
    local tx=math.floor(x-tw/2)
    draw.Color(0,0,0,c[4]);draw.Text(tx+1,y+1,text)
    draw.Color(c[1],c[2],c[3],c[4]);draw.Text(tx,y,text)
end
local function draw_indicators()
    if not CFG.ind_enabled then return end
    local lp=local_player()
    if not lp or bool_value(method(lp,"IsAlive"))~=true then return end
    local w,h=screen()
    if not w then return end
    local x,y=math.floor(w/2),math.floor(h/2)
    if CFG.ind_arrows and fn(draw,"Triangle") then
        local yaw=aa_offset()
        if bool_value(call(fn(gui,"GetValue"),"rbot.antiaim.enabled"))==false then yaw=nil end
        local d,s=CFG.ind_dist,CFG.ind_size
        local c=config_color(yaw==-90 and "arrow_on" or "arrow_off")
        draw.Color(c[1],c[2],c[3],c[4])
        draw.Triangle(x-d-s,y,x-d+s,y-s,x-d+s,y+s)
        c=config_color(yaw==90 and "arrow_on" or "arrow_off")
        draw.Color(c[1],c[2],c[3],c[4])
        draw.Triangle(x+d+s,y,x+d-s,y-s,x+d-s,y+s)
        local front_active=aa_is_front(yaw)
        if CFG.ind_front and (front_active or CFG.ind_front_idle) then
            local fd,fs=CFG.ind_front_dist,CFG.ind_front_size
            c=config_color(front_active and "front_on" or "front_off")
            draw.Color(c[1],c[2],c[3],c[4])
            draw.Triangle(x,y-fd-fs,x-fs,y-fd+fs,x+fs,y-fd+fs)
        end
    end
    if not CFG.ind_md and not CFG.ind_hc then return end
    local group=weapon_groups[method(lp,"GetWeaponID")]
    if not group then return end
    if not IND.font or IND.size~=CFG.ind_font then
        local font=call(fn(draw,"CreateFont"),"Verdana",CFG.ind_font,600)
        if font then IND.font,IND.size=font,CFG.ind_font end
    end
    if IND.font then draw.SetFont(IND.font) end
    local yy=y+CFG.ind_offset
    if CFG.ind_md then
        indicator_text(x,yy,"MD "..tostring(indicator_value("rbot.target."..group..".mindamage") or "--"),config_color("md"))
        yy=yy+CFG.ind_spacing
    end
    if CFG.ind_hc then
        indicator_text(x,yy,"HC "..tostring(indicator_value("rbot.accuracy."..group..".hitchance") or "--"),config_color("hc"))
    end
end

local last_error=nil
local last_panel_error=nil
local last_indicator_error=nil
local last_trail_error=nil
local last_hat_error=nil
local function on_draw()
    if STOPPED then return end
    local ok,err=pcall(function()
        local t=clock()
        if t<last_time then clear_round() end
        last_time=t
        local trail_ok,trail_err=pcall(draw_trail,t)
        if not trail_ok and tostring(trail_err)~=last_trail_error then
            last_trail_error=tostring(trail_err);log("Foot Trail: "..last_trail_error)
        end
        local hat_ok,hat_err=pcall(draw_china_hat)
        if not hat_ok and tostring(hat_err)~=last_hat_error then
            last_hat_error=tostring(hat_err);log("China Hat: "..last_hat_error)
        end
        local panel_ok,panel_err=pcall(draw_panel,t)
        if not panel_ok and tostring(panel_err)~=last_panel_error then
            last_panel_error=tostring(panel_err);log("Panel: "..last_panel_error)
        end
        local aa_ok,aa_err=pcall(aa_poll,t,PANEL.shown)
        if not aa_ok and AA.status~="Manual AA runtime error" then
            aa_status("Manual AA runtime error");log(tostring(aa_err))
        end
        local indicator_ok,indicator_err=pcall(draw_indicators)
        if not indicator_ok and tostring(indicator_err)~=last_indicator_error then
            last_indicator_error=tostring(indicator_err);log("Indicators: "..last_indicator_error)
        end
        if visual_enabled() or sound_enabled() then cache_heads(t) end
        if #FX==0 and #HEART_FX==0 then return end
        local w,h=screen()
        if not w then return end
        local r,g,b,a=color()
        local intensity=number_setting(UI.intensity,CFG.intensity,1,5)
        for i=#FX,1,-1 do
            local f=FX[i]
            if t-f.born>=f.ttl or t<f.born or (not enabled() and not f.preview) then
                table.remove(FX,i)
            else render_bolt(f,t,w,h,r,g,b,a,intensity) end
        end
        for i=#HEART_FX,1,-1 do
            local f=HEART_FX[i]
            if t-f.born>=f.ttl or t<f.born or (not CFG.heart_enabled and not f.preview) then
                table.remove(HEART_FX,i)
            else render_hearts(f,t,w,h) end
        end
    end)
    if not ok and tostring(err)~=last_error then
        last_error=tostring(err);log("Draw error: "..last_error)
    end
end
local function event_guard(e)
    if STOPPED then return end
    local ok,err=pcall(on_event,e)
    if not ok and tostring(err)~=last_error then last_error=tostring(err);log("Event error: "..last_error) end
end

local function cleanup()
    if STOPPED then return end
    STOPPED=true
    pcall(aa_release)
    if PANEL.dirty then save_settings(true) end
    stop_audio()
    clear_round()
    log("Unloaded: draw-only panel and effects stopped")
end

-- Optional console helpers; these update the same local settings as the panel.
_G.KekokomandO_KillLightning = {
    SetColor=function(r,g,b,a)
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        change_setting("r",channel(r));change_setting("g",channel(g))
        change_setting("b",channel(b));change_setting("a",channel(a or 255))
        return true
    end,
    SetLocalUID=function(uid)
        if not finite(uid) or uid< -1 or uid>127 or uid%1~=0 then return false end
        change_setting("local_uid",uid)
        return true
    end,
    Preview=function() if not STOPPED then spawn(nil,true) end end,
    PreviewHearts=function() if not STOPPED then spawn_hearts(nil,true) end end,
    SetHeartEnabled=function(v)
        local b=bool_value(v);if b==nil then return false end
        change_setting("heart_enabled",b);return true
    end,
    SetHeartColor=function(r,g,b,a)
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        change_setting("heart_r",channel(r));change_setting("heart_g",channel(g))
        change_setting("heart_b",channel(b));change_setting("heart_a",channel(a or 255));return true
    end,
    ResyncMenu=function() PANEL.menu=nil;PANEL.menu_retry=-1000 end,
    SaveSettings=function() return save_settings(false) end,
    LoadSettings=function() return load_settings(false) end,
    Cleanup=cleanup,
    TestSound=function() if not STOPPED then return play_sound(true) end end,
    SetSoundEnabled=function(v)
        change_setting("sound",v==true or v==1)
    end,
    SetSoundVolume=function(v)
        if not finite(v) then return false end
        change_setting("volume",math.floor(clamp(v,0,100)))
        return true
    end,
    SetManualAAEnabled=function(v)
        local b=bool_value(v);if b==nil then return false end
        change_setting("aa_enabled",b);return true
    end,
    SetManualAAKey=function(field,k) return aa_set_key(field,k) end,
    SetTheme=function(v)
        if not finite(v) or v<1 or v>4 or v%1~=0 then return false end
        change_setting("theme_mode",v);return true
    end,
    SetTrailEnabled=function(v)
        local b=bool_value(v);if b==nil then return false end
        change_setting("trail_enabled",b);if not b then clear_trail() end;return true
    end,
    SetTrailColor=function(r,g,b,a)
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        change_setting("trail_r",channel(r));change_setting("trail_g",channel(g))
        change_setting("trail_b",channel(b));change_setting("trail_a",channel(a or 255));return true
    end,
    SetHatEnabled=function(v)
        local b=bool_value(v);if b==nil then return false end
        change_setting("hat_enabled",b);return true
    end,
    SetHatColor=function(id,r,g,b,a)
        if id~="hat_rim" and id~="hat_fill" then return false end
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        local k=COLOR_FIELDS[id].keys
        change_setting(k[1],channel(r));change_setting(k[2],channel(g))
        change_setting(k[3],channel(b));change_setting(k[4],channel(a or 255));return true
    end,
    SetMenuAccent=function(r,g,b,a)
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        change_setting("menu_accent_r",channel(r));change_setting("menu_accent_g",channel(g))
        change_setting("menu_accent_b",channel(b));change_setting("menu_accent_a",channel(a or 255))
        change_setting("menu_accent_custom",true);return true
    end,
    SetIndicatorColor=function(id,r,g,b,a)
        if id~="md" and id~="hc" and id~="arrow_on" and id~="arrow_off" and id~="front_on" and id~="front_off" then return false end
        if not finite(r) or not finite(g) or not finite(b) or (a~=nil and not finite(a)) then return false end
        local k=COLOR_FIELDS[id].keys
        change_setting(k[1],channel(r));change_setting(k[2],channel(g))
        change_setting(k[3],channel(b));change_setting(k[4],channel(a or 255))
        return true
    end,
    SetIndicator=function(key,v)
        if key~="ind_enabled" and key~="ind_md" and key~="ind_hc" and key~="ind_arrows" and key~="ind_front" and key~="ind_front_idle" then return false end
        local b=bool_value(v);if b==nil then return false end
        change_setting(key,b);return true
    end,
    SetSoundStyle=function(v)
        if not finite(v) or v<MIN_SOUND_MODE or v>MAX_SOUND_MODE or v%1~=0 then return false end
        change_setting("sound_style",v)
        return true
    end
}

local register=fn(callbacks,"Register")
if not register then log("callbacks.Register unavailable");return end
local listener=fn(client,"AllowListener")
if listener then
    for _,name in ipairs({"player_hurt","player_death","round_start","round_prestart"}) do
        pcall(listener,name)
    end
else log("client.AllowListener unavailable; kill events may not be delivered") end
local event_ok,event_result=pcall(register,"FireGameEvent","KekokomandO_KillLightning_Event",event_guard)
local draw_ok,draw_result=pcall(register,"Draw","KekokomandO_KillLightning_Draw",on_draw)
-- The documented unnamed and named callback overloads are tried; the
-- cleanup guard makes duplicate callback delivery harmless.
local unload_ok,unload_result=pcall(register,"Unload",cleanup)
local named_ok,named_result=pcall(register,"Unload","KekokomandO_KillLightning_Unload",cleanup)
if (not unload_ok or unload_result==false) and (not named_ok or named_result==false) then
    log("Unload callback unavailable; Draw-only panel still stops with callback")
end
if event_ok and event_result~=false and draw_ok and draw_result~=false then
    log("Loaded v2.9 | Private | Front AA Indicators | Lightning + Hearts | 14 sounds")
else log("Callback registration failed") end

<!-- pass2-complete -->
# Animations, Particles & Visual FX

> **The one idea:** in WotLK, *visuals are almost entirely client-side data* — animation ids, particle
> emitters baked into `.m2` models, and a chain of small DBC tables. The server only knows the **ids** and
> trusts the client to draw them. Learn the chain (id → DBC → `.m2` → `.blp`) and you can reskin a fireball,
> make a zone feel cursed, or attach a glow to any NPC — often with **zero model work**.

![How an effect travels from DBC ids and M2 emitters through the patch MPQ into what the player sees](assets/36-animations-fx.svg)

This is the polish lesson — the difference between a custom zone that feels *flat* and one that feels
*atmospheric*. We'll cover the **four FX systems** of 3.3.5a (animations/emotes, spell visuals/particles,
water/liquid, and lighting/weather/sky), every DBC field that matters, the real tools, and concrete things
to try. Read [Engine Setup](#01-engine) for where files live, [Texture Editing](#02-texture) for `.blp`
reskins, and [Spells](#09-spells) for the spell-visual chain this lesson completes.

> 💡 **The golden mental split:** the **server** (worldserver) reads only the DBCs it needs to make game
> decisions — `Spell.dbc`, `AnimationData.dbc`, a few others — from its `data/dbc/` folder. The **client**
> reads *every* visual DBC from the patch MPQ. So a fireball reskin or a skybox is a **client-only patch** you
> ship to players; an animation id you trigger from script must exist in **both**. Get this wrong and you see
> "works on my machine" bugs where the GM sees the effect and players don't (or vice-versa).

---

## The big picture: how a visual reaches the screen

Every visual effect in WotLK resolves through a short chain of tiny lookup tables. Memorise this and the rest
of the lesson is just "which table for which effect":

| Want to change… | The chain you follow | Client / Server |
|---|---|---|
| A creature's *movement* pose (walk/attack/cast) | `.m2` sequences ← named in `AnimationData.dbc` | both (server triggers by id) |
| A `/emote` or scripted gesture | `Emotes.dbc` (id → anim) + `EmotesText.dbc` (text) | both |
| A spell's whole look (cast → impact) | `Spell.dbc`.SpellVisualID → `SpellVisual.dbc` → `SpellVisualKit.dbc` → `SpellVisualEffectName.dbc` → `.m2` emitter + `.blp` | client draws; server stores id |
| A particle's colour/texture | the emitter `.m2` + its `.blp` texture | client only |
| Water look (colour/shader) | `LiquidType.dbc` → `.blp` textures; placement per-ADT | client (ADT both) |
| Zone mood (ambient/fog/sky tint) | `Light.dbc` → `LightParams.dbc` → `LightIntBand`/`LightFloatBand` | client only |
| Skybox model | `LightSkybox.dbc` → sky `.m2` | client only |
| Rain/snow chance | `game_weather` DB table | server only (client renders) |

> ⚠️ **Build lock:** all of this is for **WoW 3.3.5a, build 12340**. DBC field *layouts* differ between
> expansions — a Cata `Light.dbc` will crash a WotLK client. Always edit the 12340 version of a file, and
> always test with a clean client copy before shipping.

---

## 1 · Animations & emotes (M2 sequences)

A model's animations are **sequences baked inside its `.m2`** — a skeleton with keyframed bones. You rarely
*author* new ones; you **trigger existing sequences by id**. `AnimationData.dbc` is the master list of
animation *types* (Stand, Walk, Attack1H, SpellCast, EmoteRoar…); `Emotes.dbc` maps a usable emote id to one
of those sequences, and `EmotesText.dbc` maps a `/command` to text + that emote.

### AnimationData.dbc — fields

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | animation id | referenced by models and other DBCs; e.g. `0` = Stand |
| `Name` | internal name | `"Run"`, `"AttackUnarmed"`, `"EmoteRoar"` — what the sequence *is* |
| `WeaponFlags` | how weapons behave during it | sheath/unsheath visual during the anim |
| `BodyFlags` | body movement flags | affects blending |
| `Flags` | playback flags | looping vs one-shot behaviour hints |
| `Fallback` | anim to use if missing | model with no Special2 falls back to Stand |
| `BehaviorID` | linked behaviour anim | chained animation behaviour |
| `BehaviorTier` | tier for the behaviour | rarely touched |

You usually only **read** this DBC to find the id of an animation you want, then trigger it from script or
reference it from a model. You add a row only when authoring a genuinely new animation type (advanced).

**Common AnimationData ids worth knowing** (these are *animation* ids, not emote ids — used by models and by
`creature_template_movement`/`SetUInt32Value(UNIT_NPC_EMOTESTATE,...)` style fields):

| Id | Name | Why / example |
|---|---|---|
| 0 | Stand | the default idle pose every model has |
| 4 | Walk | used when a creature paths slowly |
| 5 | Run | the move animation at full speed |
| 13 | Death | the fall-over on death |
| 14 | Dead | the lying-still corpse pose |
| 37 | Kneel / SitGround | a downed/submissive pose for cutscenes |
| 60 | EmoteTalk | mouth-moving for dialogue |
| 64 | EmoteRoar | the big creature roar source for emote 10 |
| 69 | EmoteWave | the wave source for emote 5 |
| 113–115 | SpellCast variants | cast poses borrowed by SpellVisualKit `AnimID` |

> 💡 Not every model implements every sequence. If an animation looks like a "T-pose" or a snap-back, the
> model lacks that sequence and falls back via the `Fallback` field — pick a sequence the model actually has
> (preview it in WoW Model Viewer first).

### Emotes.dbc — fields

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | emote id | what you pass to `PlayEmote(id)` / `Emote(id)` |
| `EmoteSlashCommand` | the `/command` text | the word a player types (`/wave`) |
| `AnimID` | → `AnimationData.dbc` | which sequence actually plays |
| `EmoteFlags` | behaviour flags | e.g. talk/sound flags |
| `EmoteSpecProc` | 0=one-shot, 1=loop/state, 2=state w/ no loop | one-shot wave vs held kneel |
| `EmoteSpecProcParam` | param for the proc | timing for state emotes |
| `EventSoundID` | → `SoundEntries.dbc` | the grunt/laugh that plays with it |

### The two flavours of emote (this trips everyone up)

| Type | Behaviour | Eluna call | Example ids |
|---|---|---|---|
| **One-shot** (`EMOTE_ONESHOT_*`) | plays once, returns to idle | `unit:PerformEmote(id)` / `player:Emote(id)` | 4 Bow, 5 Wave, 6 Cheer, 11 Laugh, 10 Roar |
| **State** (`EMOTE_STATE_*`) | held loop until cleared | `creature:SetEmoteState(id)` (0 = stand) | 8 Dead, 68 Kneel, 233 Eat, 69 ReadyMelee |

### Handy emote ids (verified 3.3.5a) — copy/paste targets

These are the ids people reach for constantly. **One-shot** ids go to `PerformEmote`/`player:Emote`; **state**
ids go to `creature:SetEmoteState` (and persist until you set state `0`).

| Id | Name | Kind | Why / example |
|---|---|---|---|
| 0 | OneShotNone / clear | both | passing `0` to `SetEmoteState` returns an NPC to its default stand |
| 1 | Talk | one-shot | the generic "speaking" gesture for chatter NPCs |
| 4 | Bow | one-shot | a greeter NPC bowing to approaching players |
| 5 | Wave | one-shot | the friendliest free polish there is |
| 6 | Cheer | one-shot | crowd/event NPCs reacting to a win |
| 10 | Roar | one-shot | boss pull dramatics (pair with `SetSheath`) |
| 11 | Laugh | one-shot | villain NPC taunting the player |
| 16 | Beg | one-shot | beggar/quest-giver flavour |
| 65 | Stand (state) | state | force-reset an NPC that got stuck mid-emote |
| 68 | Kneel | state | a praying/worshipping NPC held in pose |
| 69 | ReadyUnarmed | state | NPC braced for a fight without a weapon drawn |
| 173 | ReadyMelee / Combat | state | guards or duelists permanently "on guard" |
| 233 | EatNoSheathe | state | a tavern patron eating on a loop |
| 234 | Use Standing (loop) | state | "working" NPCs (blacksmith, cook) |
| 53 | Dance | state | the classic city-fountain dancer |
| 13 | Dead / Lay | state | a "corpse" prop NPC that is actually alive |

> ⚠️ **Two id namespaces, easy to confuse.** `Emotes.dbc` ids (above, e.g. Kneel = 68) are NOT the same as
> the small "text emote" ids in `EmotesText.dbc` / the `TextEmote` opcode. Eluna's `Emote()`/`SetEmoteState()`
> take **`Emotes.dbc` ids**. If a number does nothing, you probably grabbed an `EmotesText` id by mistake.

> 💡 **You do not need to touch any DBC to play an animation a model already has.** Every humanoid/creature
> `.m2` ships with stand/walk/attack/cast/special sequences. Triggering them by id from [Eluna](#05-lua) is the
> single highest-value, lowest-effort FX technique in the whole game. Authoring *new* sequences (Blender) is a
> rabbit hole — exhaust the existing ones first.

**Download:** [files/36-animations-fx-emotes.lua](files/36-animations-fx-emotes.lua) — a greeter NPC that
waves, a praying NPC that holds a kneel pose, a player `.roar` command, and a boss that draws its weapon and
roars on engage.

> 📸 *Screenshot slot: an NPC mid-`Wave` emote next to a player, with the Eluna console line "emote demo
> loaded" visible → save as assets/shots/36-animations-fx-emote.png*

---

## 2 · Spell visuals & particles (the SpellVisual chain)

This is the deepest FX system and the one with the biggest payoff. A spell's *entire look* — the glow as it
casts, the missile that flies, the burst on impact, the lingering aura — is driven by a four-table chain off
`Spell.dbc`. The good news: **you can borrow any existing spell's whole visual just by casting it** (or
applying its aura) on a unit, with no DBC editing at all.

### The chain, table by table

| Table | Holds | Why it matters |
|---|---|---|
| `Spell.dbc` (`SpellVisualID`) | which visual a spell uses | change this column to reskin a spell's look without touching its mechanics |
| `SpellVisual.dbc` | named visual "slots": Precast, Cast, Impact, State, Channel, Aura, Persistent… | the master record tying the moments of a spell together |
| `SpellVisualKit.dbc` | the **timed bundle** for one slot: which effects, sounds, camera, anim, at what offset | a "kit" = "play THIS emitter + THIS sound + shake camera, starting at 200ms" |
| `SpellVisualEffectName.dbc` | the actual `.m2` emitter model + scale | the file on disk that draws the particles |
| `SpellEffectCameraShakes.dbc` | screen shake recipe | the rumble on a big impact |

### SpellVisual.dbc — the slots (each points at a SpellVisualKit)

| Field | When it plays | Example |
|---|---|---|
| `PrecastKit` | while the cast bar fills | gathering swirl before Pyroblast |
| `CastKit` | at the moment of release | the hand flash on cast |
| `ImpactKit` | when it hits the target | fireball explosion |
| `StateKit` / `StateDoneKit` | while an effect persists / when it ends | a ground rune appearing/fading |
| `ChannelKit` | during a channel | the beam of Mind Flay |
| `MissileTargetingKit` | the projectile in flight | the fireball traveling |
| `InstantAreaKit` / `PersistentAreaKit` | AoE burst / lingering ground effect | Blizzard's falling ice |

### SpellVisualKit.dbc — the timing bundle (key fields)

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | kit id | referenced by SpellVisual slots |
| `StartAnimID` / `AnimID` | caster animation to play | makes the caster do the cast pose |
| `HeadEffect` / `ChestEffect` / `BaseEffect` / `LeftHandEffect` / `RightHandEffect` … (attach points) | → `SpellVisualEffectName` per body slot | "spawn the emitter at the right hand" |
| `SoundID` | → `SoundEntries.dbc` | the *whoosh*/boom |
| `ShakeID` | → `SpellEffectCameraShakes.dbc` | screen shake |
| `StartAnimDelay` / various delays | ms offsets | sequence the layers |

### Two ways to use spell visuals

| Approach | Effort | Use when |
|---|---|---|
| **Borrow at runtime** (script) | none | attach an existing effect to a creature/player/ground — glow auras, telegraphs, channels |
| **Reskin the DBC chain** | medium | you want a *new* permanent look (green fireball for everyone) — clone the visual chain, repoint the emitter `.m2`/`.blp` |

**Borrow approach (no DBC):** download
[files/36-animations-fx-spellvisual.lua](files/36-animations-fx-spellvisual.lua) — a glowing NPC, a boss
ground-impact telegraph, a player `.glow on/off` cosmetic aura toggle, and a continuous channel beam. Every
one of these uses an existing spell's visual; nothing is added to a DBC.

**Reskin approach (DBC):** the lowest-risk pattern is **clone an existing working visual row to a new id**,
then change only the emitter or texture it points at — never hand-build a row. The included
[files/36-animations-fx-patch-dbc.py](files/36-animations-fx-patch-dbc.py) does exactly this for any 12340
DBC (`info` / `row` / `clone` commands), so you can script a clone in a pipeline before repacking the MPQ.

> 💡 **The fastest particle reskin of all needs no model and no DBC clone:** find the `.blp` texture a
> fireball's emitter uses, recolour it green in your image editor ([Texture Editing](#02-texture)), and ship
> it in your patch. Same emitter, same emit rate, new colour. The HD spell packs are mostly this.

> ⚠️ Never edit the *original* `Spell.dbc`/`SpellVisual.dbc` rows that retail content depends on — you'll
> recolour the Mage's fireball for every player and break expectations. **Clone to a free id** (≥ a high
> range like 90000) and point your custom spell at the clone.

---

## 3 · Water & liquid (LiquidType.dbc)

Water, lava, slime and "ocean" are all **liquid types**. Their *look* (textures, shader, colour, whether it
deals fatigue/damage) is `LiquidType.dbc`; their *placement* is per-ADT and painted in Noggit
([World Editing](#15-world-editing)).

### LiquidType.dbc — fields

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | liquid type id | referenced by ADT liquid chunks |
| `Name` | internal name | `"Water"`, `"Lava"`, `"Slime"`, `"Ocean"` |
| `Flags` | behaviour flags | fishable, deals damage, etc. |
| `Type` / `SoundBank` | category (0 water,1 ocean,2 magma,3 slime) | drives default behaviour + sounds |
| `SpellID` | aura applied while in it | lava → burning damage aura |
| `MaxDarkenDepth` / `FogDarkenIntensity` / `AmbDarkenIntensity` | underwater darkening | how murky the depths look |
| `DirDarkenIntensity` | directional darkening | light falloff underwater |
| `LightID` | → `Light.dbc` | the underwater lighting set |
| `ParticleScale` / `ParticleMovement` / `ParticleTexSlots` | bubbles/foam particles | surface foam, rising bubbles |
| `Texture[1..6]` | the `.blp` frames | the animated water/lava surface textures |
| `Color[1..2]` | tint | fast water-colour change |
| `Float[1..18]` / `Int[1..4]` | shader params | wave height, scroll speed, fresnel |

### LiquidType `Type`/`SoundBank` values & `Flags` bits

The `Type` (a.k.a. `SoundBank`) value picks the engine's built-in liquid *category* — get this wrong and your
"water" makes lava bubble sounds or applies fatigue incorrectly:

| `Type` | Category | Default behaviour |
|---|---|---|
| 0 | Water | swimmable, fishable, breath timer applies |
| 1 | Ocean | as water, but uses the Ocean alpha/colour channels in `LightParams` |
| 2 | Magma (lava) | applies the `SpellID` damage aura, no swim |
| 3 | Slime | damage/animation like sludge |

| `Flags` bit | Meaning | Why / example |
|---|---|---|
| 0x1 | (fishable) | a rod can be used on this surface |
| 0x10 | hidden / no surface render | "invisible" volumes used for triggers |
| 0x40 | deals damage on contact | pair with `SpellID` for a lava/acid pit |
| high bits | UV/scroll/animation hints | leave as cloned-from-source unless you know the model |

> ⚠️ **`Type` vs `SpellID` are independent.** Setting `Type = 2` does *not* automatically hurt the player on
> some cores — the damage comes from the `SpellID` aura. For a guaranteed toxic pool, set **both** a harmful
> `Type` and a damage `SpellID`.

### What you can actually do

| Goal | How |
|---|---|
| HD water across the realm | replace the `Texture[]` `.blp`s a vanilla liquid uses (HD water pack approach) |
| A custom-coloured pool in *your* zone | clone a `LiquidType` row to a new id, change `Color`/`Texture`, paint it in Noggit |
| Toxic/lava pit that hurts players | set the liquid's `SpellID` to a damage aura + flag it as harmful |
| Murkier/clearer depths | tune `MaxDarkenDepth` + the `*DarkenIntensity` fields |

> 💡 Water is one of the most-noticed upgrades players see — a single `.blp` swap can modernise an entire
> realm. It's pure client patch, so it's safe and reversible.

---

## 4 · Lighting, weather & sky (Light.dbc + game_weather)

This is how you make a zone *feel* like something — golden-hour warmth, cursed green murk, oppressive storm.
`Light.dbc` defines, per geographic position and time of day, the ambient/diffuse colours, fog, sun, and
water/sky tints. It's deep but enormously high-impact: change a zone's light set and you've changed its soul.

### Light.dbc — fields

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | light record id | the light "zone bubble" |
| `ContinentID` | → `Map.dbc` | which map this applies to |
| `X` / `Y` / `Z` | world position of the light's centre | where the bubble sits |
| `FalloffStart` / `FalloffEnd` | inner/outer radius (yards) | how the light blends with neighbours |
| `LightParamsID[0..7]` | → `LightParams.dbc` for 8 states | normal / underwater / sunset / death / etc. |

**The 8 `LightParamsID` state slots (which index does what):**

| Index | State | When the client uses it |
|---|---|---|
| 0 | Clear (default) | normal weather, above water — the slot you edit 90% of the time |
| 1 | Clear underwater | camera submerged in this light's water |
| 2 | Storm | while `game_weather` rolls rain/snow/storm in this zone |
| 3 | Storm underwater | submerged during a storm |
| 4 | Death | the grey "ghost" tint after you die |
| 5–7 | (unused / special) | reserved; usually copies of slot 0 |

> 💡 If your cursed fog shows in clear weather but vanishes in rain, you only edited slot **0** — copy your
> params id into slot **2** (Storm) as well so the mood survives weather.

### LightParams.dbc — fields (the per-state knobs)

| Field | Meaning | Why / example |
|---|---|---|
| `ID` | params id | referenced by `Light.dbc` |
| `HighlightSky` | use the skybox highlight | sun glow on sky |
| `LightSkyboxID` | → `LightSkybox.dbc` | which sky model this state shows |
| `Glow` | bloom/glow amount | hazy, dreamy zones |
| `WaterShallowAlpha` / `WaterDeepAlpha` | water transparency | clear vs opaque water |
| `OceanShallowAlpha` / `OceanDeepAlpha` | ocean transparency | shoreline clarity |
| `Flags` | misc | state behaviour |

The *actual colours and fog* are time-of-day curves stored in two band tables that `LightParams` points at:

| Table | Holds | Why / example |
|---|---|---|
| `LightIntBand.dbc` | colour values (ARGB) across 16 time-of-day keyframes, for ~18 channels | ambient, diffuse, sky top/middle/horizon, fog, sun, cloud, shadow colours by hour |
| `LightFloatBand.dbc` | float values across time-of-day | **fog distance/density**, fog end, sun size, cloud density, etc. |
| `LightSkybox.dbc` | id → skybox `.m2` path + flags | swap in a custom sky model |

### The 18-ish colour channels in a light set (LightIntBand)

| Channel (typical order) | Controls |
|---|---|
| Global diffuse / ambient | overall scene brightness & shadow fill |
| Sky top / middle / band / smog / fog | the gradient of the sky and the fog colour |
| Sun / sun halo / cloud / cloud edge | the sun disc, its glow, cloud tint |
| Shadow / water (shallow/deep) / ocean (shallow/deep) | shadow colour and the tint of water bodies |

> 💡 **Cursed-zone recipe:** clone a `LightParams` row, set its `LightIntBand` fog + ambient channels to a
> sickly green, push `LightFloatBand` fog distance *in* (short, claustrophobic fog), and point a new `Light`
> bubble at your zone's coordinates. Instant haunted swamp — no terrain or model work.

### Weather — the only server-side piece

Lighting/sky/water are client DBCs, but **weather chance** is a server DB table. The server rolls per-zone
chances and broadcasts the state; the client renders the rain/snow/storm using that zone's `Light.dbc` fog
and precipitation settings.

| `game_weather` column | Meaning | Values |
|---|---|---|
| `zone` | → `AreaTable.dbc` zone id | e.g. 12 = Elwynn, 1 = Dun Morogh |
| `spring/summer/fall/winter _rain_chance` | rain % that season | 0–100 |
| `*_snow_chance` | snow % | 0–100 |
| `*_storm_chance` | storm/sandstorm % | 0–100 |
| `ScriptName` | optional C++ weather hook | usually empty |

**Download & apply:** [files/36-animations-fx-weather.sql](files/36-animations-fx-weather.sql) — makes Elwynn
permanently stormy and Dun Morogh a year-round blizzard. Test instantly without a restart using the GM
command `.wchange <type> <intensity>` (type 1 rain / 2 snow / 3 storm; intensity 0–1).

> 📸 *Screenshot slot: your custom zone under a custom green-fog Light set with `.wchange 2 1.0` snow falling
> → save as assets/shots/36-animations-fx-weather.png*

> ⚠️ `Light.dbc`, `LightParams`, the band tables, `LightSkybox`, and `LiquidType` are **client-only**. If you
> edit them you must ship the patched DBCs in your players' MPQ — the server doesn't read them and won't tell
> you they're missing. A mismatch shows up as "the zone looks normal for players, weird for me."

---

## Worked example: ship an "Emerald Fireball" end-to-end

Everything above is theory until you carry one effect all the way to a player's screen. Here is the single
most instructive walkthrough for this topic: a **green recolour of the Mage Fireball**, applied to a **new
custom spell** so the retail Fireball is never altered. It exercises every system in the lesson — the
SpellVisual chain, a `.blp` texture swap, the clone-don't-edit rule, the shared-vs-client DBC split, and the
restart-not-reload rule. The full scripted version is
[files/36-animations-fx-green-fireball.sh](files/36-animations-fx-green-fireball.sh); the steps below explain
*why* each line exists.

**Goal:** casting custom spell `900100` produces a green fireball; the Mage's normal red Fireball (spell
`133`) is untouched for everyone.

**1 — Find the chain before you touch anything.** Never guess ids. Read them out of clean 12340 DBCs:

```bash
python 36-animations-fx-patch-dbc.py row Spell.dbc 133                 # -> SpellVisualID (e.g. 211)
python 36-animations-fx-patch-dbc.py row SpellVisual.dbc 211           # -> ImpactKit (e.g. 1842)
python 36-animations-fx-patch-dbc.py row SpellVisualKit.dbc 1842       # -> the impact effect (e.g. 555)
python 36-animations-fx-patch-dbc.py row SpellVisualEffectName.dbc 555 # -> the .m2 model + its .blp
```

*Expected result:* you now have the exact id at every link of the chain, ending at a `.m2` and the `.blp`
texture it emits.

**2 — Recolour the texture (no model edit).** Extract the `.blp` the emitter uses from the client MPQs,
convert it to PNG, hue-shift the red toward green in your image editor ([Texture Editing](#02-texture)), and
convert it back to a DXT `.blp` with mipmaps:

```bash
BLPConverter FireBall.blp      # -> FireBall.png  (recolour this)
BLPConverter FireBall.png      # -> FireBall.blp  (DXT5, mips regenerated)
```

*Expected result:* same emitter, same emit rate, green particles. Ship it at the **exact path** the `.m2`
expects (e.g. `Spells\FireBall.blp`) or the client falls back to the original.

**3 — Clone the visual chain to ids you own (≥ 90000).** Clone, then repoint each clone at the previous one:

```bash
python 36-animations-fx-patch-dbc.py clone SpellVisualEffectName.dbc 555  90012 out/SpellVisualEffectName.dbc
python 36-animations-fx-patch-dbc.py clone SpellVisualKit.dbc        1842 90011 out/SpellVisualKit.dbc
python 36-animations-fx-patch-dbc.py clone SpellVisual.dbc           211  90010 out/SpellVisual.dbc
```

Then in WDBX Editor set: kit `90011` impact-effect column → `90012`; visual `90010` `ImpactKit` → `90011`.
*Expected result:* a fully self-contained custom visual chain that shares nothing with retail row 211.

**4 — Clone the spell and point it at your visual.** `Spell.dbc` is **shared**, so the patched copy goes in
*both* the client MPQ **and** the server's `data/dbc/`:

```bash
python 36-animations-fx-patch-dbc.py clone Spell.dbc 133 900100 out/Spell.dbc
# In WDBX: set Spell 900100  SpellVisualID -> 90010, rename to "Emerald Fireball".
cp out/Spell.dbc /path/to/server/data/dbc/Spell.dbc
```

**5 — Pack the client patch.** With Ladik's MPQ Editor, build `patch-W.MPQ` containing:

```
DBFilesClient\SpellVisualEffectName.dbc
DBFilesClient\SpellVisualKit.dbc
DBFilesClient\SpellVisual.dbc
DBFilesClient\Spell.dbc
Spells\FireBall.blp
```

**6 — Restart, don't reload.** `Spell.dbc` is read once at startup, so a `.reload` will *not* pick up the new
spell — fully **restart worldserver**. Then in-game:

```
.learn 900100
```

…and cast it. *Expected final result:* a green fireball flies and bursts; the Mage's red Fireball is
completely unchanged. If the missile is red but the impact is green (or vice-versa), you only repointed one
kit slot — go back and clone/repoint `MissileTargetingKit` too (step 3 covers `ImpactKit`; the missile is a
separate kit slot in `SpellVisual.dbc`).

> 💡 **Why this is the canonical exercise:** it is the smallest project that forces you to get the
> client-vs-server split, the clone-to-free-id rule, the texture-path-must-match rule, and restart-vs-reload
> all correct at once. Master this and the lighting/liquid/emote tasks are the same pattern with a different
> DBC.

---

## Where the files live (client vs server)

| File | Client path (inside patch MPQ) | Server path | Notes |
|---|---|---|---|
| Visual DBCs (`Light`, `LiquidType`, `SpellVisual*`, `Emotes`, `LightSkybox`, band tables) | `DBFilesClient\*.dbc` | — (client only) | ship in `patch-W.MPQ` |
| Shared DBCs (`Spell`, `AnimationData`) | `DBFilesClient\*.dbc` | `data/dbc/*.dbc` | must match on both sides |
| Emitter / sky / liquid models | `Spells\*.m2`, `Environments\Stars\*.m2` | — | client only |
| Particle / water textures | `*.blp` (alongside their `.m2`) | — | client only |
| Weather chances | — | `game_weather` (world DB) | server only |

> 💡 **Naming convention:** WotLK loads MPQs in alphabetical order and later letters win. Name your patch
> high, e.g. `patch-W.MPQ` / `patch-Z.MPQ`, so it overrides Blizzard's `patch-3.MPQ`. (Covered in
> [Packaging & Patch MPQs](#18-packaging).)

---

## AzerothCore vs TrinityCore — what differs

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| DBC folder | `env/dist/etc` build → `data/dbc/` | `data/dbc/` | identical concept; both read 12340 DBCs |
| Eluna availability | module **mod-eluna** (add-on) | Eluna is a supported branch | the FX scripts here run on both with mod-eluna installed |
| Eluna combat event id | `1` ON_ENTER_COMBAT (creature) | check your build's enum | event-number drift between forks — verify the id |
| `game_weather` table | present, identical schema | present, identical schema | same SQL applies |
| `.wchange` GM command | yes | yes | same syntax: `.wchange <type 1-3> <intensity 0-1>` |
| DBC extract on first run | `dbc/`, `maps/`, `vmaps/` extracted from client | same extractors | both need client data to build server DBCs |
| Eluna `RegisterCreatureEvent` ids | mod-eluna enum (verify `ON_ENTER_COMBAT`) | Eluna-branch enum | numbers can drift between forks — print and confirm |
| Forced-emote on spawn (no Eluna) | `creature_template_movement` / `creature_addon.emote` | `creature_template_addon.emote` (older builds) / `creature_addon` | **AC and some TC builds use different addon tables** — check which exists |
| Server-side animation hook | `SendPlaySpellVisual` / `unit:SendUnitText` via mod-eluna | same via Eluna | both rely on the client owning the DBC the id resolves to |
| DBC location after build | `acore`/build copies DBCs to `data/dbc/` automatically | `dbc/` from extractor, copied to `data/dbc/` | path differs by config — set `DataDir` in `worldserver.conf` |
| GM command to test emote | `.npc set emote <id>` (on a selected creature) | `.npc set emote <id>` | live emote-state preview without scripts |

> 💡 **Custom-id ranges that won't collide with either core's content updates:** keep custom **spell** ids in
> the 6–7 digit range (e.g. `900000+`), custom **SpellVisual/Kit/EffectName** rows ≥ `90000`, custom
> **LiquidType/LightParams/Light** rows ≥ `10000`, and custom **creature** entries ≥ `200000` (see
> [Creatures](#04-creature)). AzerothCore module SQL conventionally lives ≥ `9000000` for items — mirror that
> spirit and stay high.

> ⚠️ **Eluna event-number caution:** the numeric event ids (`ON_ENTER_COMBAT`, `ON_AIUPDATE`, …) can differ
> between Eluna forks/versions. The downloadable scripts comment the ids inline — if an event never fires,
> print the event arg and confirm the number against *your* `ElunaEngine` headers.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **WDBX Editor** | the standard GUI DBC editor — knows each 12340 DBC's column types (essential for `Light.dbc` floats/colours) | github.com/WowDevTools / wowdev community |
| **DBC patcher script** (included) | scripted `info`/`row`/`clone` of any WDBC file in a pipeline | [files/36-animations-fx-patch-dbc.py](files/36-animations-fx-patch-dbc.py) |
| **Noggit (Red/SDL)** | place & paint water, set ADT liquid types, preview lighting in-zone | github.com/wowdev / noggit community builds |
| **WoW Blender Studio** (or WoW Model Viewer + M2Mod) | author/edit `.m2` emitters & animation sequences; preview models | github.com/WowDevTools/WoWBlenderStudio |
| **BLPConverter / BLP Lab** | convert `.blp` ↔ `.png` to recolour particle/water textures | wowdev community |
| **Ladik's MPQ Editor** | open/repack `patch-W.MPQ` to ship your DBCs/models/textures | zezula.net |
| **WoW Model Viewer** | preview animations & spell visuals to find the id/sequence you want | wowmodelviewer.net |
| **WoW.tools / spell DBs (wowhead 3.3.5 mirrors)** | look up SpellVisual ids and existing spell looks to borrow | wow.tools, wotlk databases |
| **Eluna (mod-eluna)** | trigger emotes, auras, and spell visuals at runtime with no DBC edits | github.com/azerothcore/mod-eluna |
| **wowdev.wiki / WoTLK Modding Wiki** | the field-by-field reference for every DBC above | wowdev.wiki/DB, wotlkdev.github.io/wiki |

---

## Things to try

- **Wave-on-approach greeter** — drop [files/36-animations-fx-emotes.lua](files/36-animations-fx-emotes.lua),
  set the entry to one of your NPCs, walk up. *Why it's useful:* free life and personality for towns with zero
  art work.
- **Borrowed glow aura** — use the `.glow on` toggle in
  [files/36-animations-fx-spellvisual.lua](files/36-animations-fx-spellvisual.lua) to confirm you can attach
  any existing spell visual to a unit. *Why:* this is how you make "epic" bosses and rare NPCs visually pop.
- **Green-fire reskin** — pull a fireball emitter's `.blp`, recolour it green, ship it in `patch-W.MPQ`. *Why:*
  proves the texture-swap path, the lowest-effort particle change there is.
- **Clone a SpellVisual** — `python 36-animations-fx-patch-dbc.py clone SpellVisualEffectName.dbc <src> 90001
  out.dbc`, repoint a custom spell at it, repack. *Why:* a permanent, player-wide custom effect without
  touching retail rows.
- **Full Emerald Fireball walkthrough** — run
  [files/36-animations-fx-green-fireball.sh](files/36-animations-fx-green-fireball.sh) step by step (see the
  worked example above). *Why:* it forces the client/server split, clone-to-free-id, texture-path, and
  restart-vs-reload rules to all be correct at once — the canonical FX exercise.
- **Cursed-zone lighting** — clone a `LightParams` row, tint its `LightIntBand` fog green, shorten
  `LightFloatBand` fog distance, point a `Light` bubble at your zone. *Why:* mood is 80% lighting; this single
  change transforms a zone.
- **Permanent storm** — apply [files/36-animations-fx-weather.sql](files/36-animations-fx-weather.sql), then
  `.wchange 3 1.0`. *Why:* instant atmosphere, server-side, no client patch needed.
- **Custom toxic pool** — clone a `LiquidType`, set its `SpellID` to a damage aura, paint it in Noggit. *Why:*
  hazard terrain for dungeons/events.
- **Boss engage cinematic** — combine `SetSheath` + `PerformEmote` + a borrowed cast visual on
  ON_ENTER_COMBAT for a dramatic pull. *Why:* makes encounters memorable with pure script.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Effect shows for GM, not players | edited a DBC server-side only (or vice-versa) | ship the client DBC in the patch MPQ; players must download it |
| Client crashes on login after DBC edit | wrong build (not 12340), or corrupted/wrong record size | re-clone from a clean 12340 DBC; verify with `python 36-animations-fx-patch-dbc.py info <file>` |
| Custom spell still uses the OLD (red) visual | restarted nothing — `Spell.dbc` is read at startup | **fully restart worldserver**; `.reload spell_*` does not re-read `Spell.dbc` |
| Green texture but missile still red | only repointed `ImpactKit`, not `MissileTargetingKit` | clone/repoint the missile kit slot too (it's a separate slot in `SpellVisual.dbc`) |
| Recoloured `.blp` shows the original colour | wrong in-MPQ path, or client cached the old MPQ | match the exact path the `.m2` expects; delete `Cache/`, bump patch letter |
| Emote does nothing | passed a *state* id to a one-shot call, an `EmotesText` id, or wrong event id | match call to type; use an `Emotes.dbc` id; verify the Eluna event number |
| Emote plays then snaps to T-pose | the model lacks that sequence; `Fallback` kicked in | choose a sequence the model has (preview in WoW Model Viewer) |
| Custom spell recolours a retail spell too | edited a shared retail row | clone to a free high id (≥ 90000) and point your spell at the clone |
| Weather never appears | zone id wrong, all chances 0, or weather disabled in conf | use the `AreaTable.dbc` zone id; set chances > 0; check `ActivateWeather`/weather config; test with `.wchange` |
| `.wchange` works but natural weather never rolls | only `.wchange` (manual) was tested; `game_weather` row missing | add the `game_weather` row and restart; `.wchange` bypasses the table |
| Water looks default in your zone | painted ADT but no custom `LiquidType`, or DBC not shipped | clone the type, repaint in Noggit, ship the DBC in the MPQ |
| Cursed fog vanishes during rain/snow | only `LightParamsID[0]` (Clear) was set | copy your params id into slot `[2]` (Storm) too |
| Light bubble has no effect in-zone | `ContinentID` wrong, or coords/`FalloffEnd` don't cover the area | match `Map.dbc` id; widen `FalloffEnd`; confirm X/Y/Z are the zone centre |
| Underwater tint never changes | edited slot `[0]`, not slot `[1]` (Clear underwater) | edit the underwater state slot, not the surface one |

---

## Common mistakes & gotchas

- **Reload vs restart.** Eluna scripts hot-reload with `.reload eluna`; **DBCs do not**. The server reads
  `Spell.dbc`/`AnimationData.dbc` once at boot — changing them needs a full **worldserver restart**. Client
  DBCs need the player to **re-launch with the new MPQ** (and often a `Cache/` clear).
- **Client + server both needed for shared DBCs.** `Spell` and `AnimationData` must be byte-identical on the
  server's `data/dbc/` and in the client's patch MPQ. Edit one, forget the other, and you get "works for me"
  desyncs.
- **Editing retail rows instead of cloning.** Touching Fireball's real `SpellVisual` row recolours every
  Mage's fireball server-wide. **Always clone to a free high id** and point your custom content at the clone.
- **Two emote namespaces.** `Emotes.dbc` ids (Kneel 68, Dance 53) ≠ `EmotesText.dbc`/`TextEmote` ids. Eluna's
  `Emote()`/`SetEmoteState()` want **`Emotes.dbc`** ids.
- **One-shot vs state mismatch.** A one-shot id sent to `SetEmoteState` snaps back instantly; a state id sent
  to `PerformEmote` may do nothing. Match the id *kind* to the call.
- **`Flags` are a bitmask, not a value.** LiquidType/Emote/Light flags combine with OR (`0x40 | 0x1`). Don't
  overwrite the whole field with a single bit — read, then set/clear bits.
- **Signed vs unsigned columns.** Some DBC fields (and `game_weather` chances) are unsigned; writing `-1`
  becomes a huge positive number and crashes the client. WDBX shows the column type — respect it.
- **Texture path must match the `.m2`.** A recoloured `.blp` only applies if it sits at the *exact* path the
  emitter model references. Wrong folder = silent fallback to the original.
- **MPQ load order.** Later letters win. A `patch-A.MPQ` will be overridden by Blizzard's `patch-3.MPQ`;
  name yours `patch-W`/`patch-Z` (see [Packaging & Patch MPQs](#18-packaging)).
- **Build lock.** A DBC layout from Cata/MoP will crash a 12340 client even if the data "looks" fine. Only
  ever edit the **12340** version.
- **Client cache.** WotLK caches DBC/MPQ data in `Cache/`. After shipping a DBC change, delete `Cache/` (or
  bump the patch letter) or the client may keep the stale copy.
- **Particle scale is per-EffectName.** If your reskinned effect is comically huge/tiny, the `Scale` field in
  `SpellVisualEffectName.dbc` came along in the clone — adjust it on your clone, not the original.

---

## FAQ

**Q: Can I make a *brand-new* animation, or only reuse existing ones?**
You *can* author new `.m2` sequences in WoW Blender Studio, but it's a deep, error-prone rabbit hole and the
new sequence must be baked into every model that uses it. For 99% of needs, trigger an **existing** sequence
by id — every creature/humanoid model already ships with stand/walk/attack/cast/special animations. Exhaust
those first.

**Q: Do players need to download anything for an emote or borrowed spell visual?**
No — if you trigger an animation or borrow an *existing* spell's visual at runtime via Eluna, you change **no
DBCs**, so there's nothing to ship. Players need a patch MPQ only when you **clone/edit a client DBC** (custom
SpellVisual, Light, LiquidType) or **add/recolour a `.blp`/`.m2`**.

**Q: My green fireball works but the *light* it casts is still orange. Why?**
Particle colour (the `.blp`) and dynamic point-light colour are separate. The light tint lives in the
emitter's `.m2` (or an attached light record), not the texture. Recolouring the `.blp` alone leaves the cast
glow unchanged — editing that means editing the model, which is why most "recolour" packs accept the original
glow as good enough.

**Q: How do I find which `SpellVisualID` a spell uses without WDBX?**
Use `python 36-animations-fx-patch-dbc.py row Spell.dbc <spellid>` to dump the row (the included patcher), or
look the spell up on a 3.3.5a database mirror / wow.tools and read its visual chain. Always verify against the
**12340** data, since visual ids shifted between patches.

**Q: Can I change a whole zone's lighting without touching terrain or models?**
Yes — that's the entire point of `Light.dbc`. Clone a `LightParams` row, retint its `LightIntBand` (ambient,
fog, sky) and `LightFloatBand` (fog distance) channels, then point a new `Light` bubble at your zone's
coordinates with a `FalloffEnd` large enough to cover it. No Noggit, no `.m2`. It's a **client-only** patch.

**Q: Why does my weather work with `.wchange` but never happen on its own?**
`.wchange` forces weather manually and bypasses the database. Natural weather comes from a `game_weather` row
whose seasonal chances are > 0; the server rolls them periodically. Add/verify the row, restart the server,
and make sure weather isn't disabled in `worldserver.conf`.

**Q: Is editing `LiquidType` enough to make a lava pool hurt players?**
Not by itself reliably — set the liquid's **`SpellID`** to a periodic-damage aura *and* an appropriate
harmful `Type`. The `Type`/`SoundBank` gives the right look and sounds; the `SpellID` aura is what actually
deals the damage. See [Spells](#09-spells) for building the damage aura.

---

## Your animations & FX checklist
- [ ] I understand the chain: id → DBC → `.m2` → `.blp`, and **client vs server** for each system
- [ ] I can trigger one-shot **and** state emotes from Eluna (matched call to type)
- [ ] I attached a **borrowed** spell visual (glow/channel/impact) to a unit with no DBC edit
- [ ] I reskinned a particle by recolouring its `.blp` and shipping it in `patch-W.MPQ`
- [ ] I cloned (never edited) a `SpellVisual`/`LiquidType`/`LightParams` row to a free high id
- [ ] I shipped every **client-only** visual DBC in the patch MPQ (Light, LiquidType, SpellVisual*, Emotes…)
- [ ] I set per-zone weather in `game_weather` and tested it live with `.wchange`
- [ ] I verified everything on a **clean 12340 client copy** before shipping
- [ ] Shared DBCs (`Spell`, `AnimationData`) match on client **and** server

---

## ✅ You learned
- The **unifying chain** behind every visual (id → DBC → `.m2` → `.blp`) and the critical **client-vs-server**
  split that decides what you ship where.
- **Animations & emotes** — `AnimationData.dbc`/`Emotes.dbc` fields, one-shot vs state emotes, and triggering
  existing sequences from [Eluna](#05-lua) with zero model work.
- **Spell visuals & particles** — the full `Spell → SpellVisual → SpellVisualKit → SpellVisualEffectName`
  chain, plus the two strategies: **borrow at runtime** vs **clone-and-reskin the DBC**.
- **Water** (`LiquidType.dbc` fields, Noggit placement) and **lighting/weather/sky** (`Light.dbc`,
  `LightParams`, `LightIntBand`/`LightFloatBand`, `LightSkybox`, and the server-side `game_weather`).
- The real **tools**, concrete **things to try**, AzerothCore vs TrinityCore differences, and a checklist.

Next: **[Reference & Cheat-Sheets](#37-reference)** — your one-page map of every id, table, and command on
the platform.

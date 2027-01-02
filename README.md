# Dragons Gate Player HUD

The independently versioned Player edition of the bronze-and-jade Mudlet 5 HUD for Dragons Gate. It displays confirmed `Char.Status`, `Char.Vitals`, and `Room` GMCP values, including `weapon_readied` and `shield_readied`.

Documentation covers **DGHUD v0.4.82** including the [quiet character refresh](#quiet-character-refresh).

## Quick start

1. Open the Dragons Gate profile you want to use in Mudlet 5.0 or newer.
2. For a fresh installation, paste this into Mudlet's command line:

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/latest/download/DragonsGateHUD.mpackage")
```

3. Log into a character. If the HUD does not appear, close and reopen that profile once.
4. Use **OPTIONS** for settings, or enter `dghud help`.

For an existing installation:

```text
dghud check
dghud update
```

`dghud check` reports your installed version without installing. `dghud update` installs only when a newer release exists; an already-current result is normal. Use `dghud refresh` for stale character information, not an update. Automatic updates start **OFF** and your saved choice survives updates. For versions 0.3.15 or older, or a safe-upgrade warning, read [Updates and Recovery](docs/UPDATES_AND_RECOVERY.md) before replacing the package.

## Guides

[**Complete DGHUD Guide — start here**](docs/DGHUD_GUIDE.md)

| Guide | Find help with |
| --- | --- |
| [Installation](docs/INSTALLATION_AND_FIRST_START.md) | First setup and character login. |
| [Screen and character data](docs/HUD_SCREEN_AND_CHARACTER_DATA.md) | Combat, vitals, needs, inventory, runes, skills, and time. |
| [Shopping and rune renewals](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#shopping-and-rune-renewals) | Track receipts, check renewals and look up prices with `dghud shop`. |
| [Options and display](docs/OPTIONS_AND_DISPLAY.md) | Text size, wrap, input alignment, keybindings, and responsive layouts. |
| [Chatbox](docs/CHATBOX.md) | Tabs, Show in ALL, hiding chat, sounds, and saved history. |
| [Color highlighting](docs/COLOR_HIGHLIGHTING.md) | Built-in styles and up to 1,000 custom words or phrases. |
| [Automapper and map library](docs/AUTOMAPPER_AND_MAP_LIBRARY.md) | Explore, name areas, back up, share, download, combine, and clean maps. |
| [Autoroller](docs/AUTOROLLER.md) | Both rolling methods, [Roll Insights](docs/AUTOROLLER.md#roll-insights), saved builds, target previews and safety alerts. |
| [Updates and recovery](docs/UPDATES_AND_RECOVERY.md) | Manual/automatic updates, safe upgrade, and emergency repair. |
| [Command reference](docs/COMMAND_REFERENCE.md) | Searchable commands with an explanation beside each one. |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Clear next steps for common problems. |
| [Support, privacy, and saved files](docs/SUPPORT_PRIVACY_AND_FILES.md) | Feedback, debug reports, local files, and backups. |

## Latest changes — v0.4.82

- The Combat panel displays **Berserk** for the Barbarian stance `BERSERK!`. Customize its bright pink text under **Options → Color Settings → Text Styles → Combat**. Combat and Skills Insights track Berserk separately from Frenzied.

## v0.4.81 — Account Info and DGCore training

- **Account Info** shows names above color-coded race and class. Training details stay together above the countdown and local return time. The same layout and colors carry through the tabs.
- **Training** hands the shortcut to DGCore when its TrainAll feature is available. Use `trainall order` in DGCore to switch between lowest and highest level first. Automatic HUD checks wait until the queue finishes.

## v0.4.80 — Five searches per hidden passage

- **Five searches per hidden passage.** The map shows each attempt from **1/5** through **5/5**. As soon as you find the passage, autowalk waits for the delay to clear and continues. Each new passage gets its own five attempts.

## v0.4.79 — Autowalk through hidden passages

- **Hidden paths and trails.** If the mapper misses a movement command on a known hidden crossing, autowalk can still search for it. At the Thicket and Brambles, it waits out the search delay and resumes the same trip.

## v0.4.78 — Live language updates

- **Current language.** The label under your name updates when the game confirms a language switch or identifies the language in your own speech, including replies and questions directed at another character. An older refresh can no longer undo a newer switch.

## v0.4.77 — Refresh queue and manual skills

- **Refresh during busy sessions.** Repeated queue warnings no longer restart a minute-long wait. When the game has room again, DGHUD checks one report first and gives delayed reports a turn.
- **Manual skills.** A complete `skill` or `skills` reply can now update the sidebar for up to 15 seconds after you ask, even if the first wait ended or another report started. Your list stays visible in the main window.

## v0.4.76 — World Map favorites recovery

- **World Map favorites follow your character.** Stars now stay with each character in this Mudlet profile when the bundled World Map changes. Walk totals and personal maps remain separate.
- **Already updated?** Open the current World Map while logged in. DGHUD looks for that character’s previous stars in saved World Maps, keeps current picks first and restores matching rooms up to 32 favorites. Check the star filter on the Large Map or type `dghud map favorite list`.

## v0.4.75 — TAC and login refresh fixes

- **Refresh after a blank TAC.** If you type `tac` and see only a prompt, you can use **Refresh Character Data** immediately. A late rank list can still update the sidebar if you stay in the same room without starting another action.
- **No ranks while hidden.** When the HUD confirms you’re hidden and no rank list arrives, it updates the other reports and skips the immediate TAC retry. Earlier ranks stay marked stale.

## v0.4.74 — Chat filters

- **Keep arrivals and departures in chat.** Open **OPTIONS → Chat Settings → Hide From Main Window** and turn **WORLD** on. Leave **Show in ALL → WORLD** on to keep seeing those notices in ALL.
- **Choose which messages to hide.** ROOM, PRIVATE, LINK, STAFF, COMBAT and GAINS also have separate switches. All start off. Chat history and sound settings stay the same.

## v0.4.73 — World Map and autowalk

- **The World Map now has 6,552 rooms in 32 areas.** Explore Sky Lake, the Wolf Trap tunnels, Pirate Island and the revised Rathan streets. Tanga Jungle is mapped but closed beyond Barren Beach.
- **Right-click a room to avoid it.** A red slash marks it on both maps. Right-click again to clear it. These choices belong to your character and the selected map.
- **Standard routes prefer easier crossings.** The walker looks for alternatives to Town Square Center, sewers, one-way area changes, hidden passages and flights. Wings mark confirmed flights.
- **Falls and searches** now keep better records. Losing balance clears the intended direction. Finding and crossing a hidden passage teaches the walker that it may need a search.

## v0.4.72 — Character creation

- **Character creation now pauses background refreshes.** DGHUD stops automatic commands such as `skills` and `tac` so they can't fill in your character's name.
- **The pause lasts through both name prompts.** It stays in place after a match, after `rr stop`, and if you reload the HUD. The autoroller can still reroll normally.
- **Your saved settings resume automatically** when the game welcomes you into the world. No timer changes are needed.

[Read the autoroller guide](docs/AUTOROLLER.md)

## v0.4.71 — New Options windows and quieter hidden refreshes

- **Options is easier to navigate.** Open **Display & Input** for text size, line wrapping, input alignment, visibility and the Mudlet starter panel. **Skill Display**, **Movement & Routes** and **HUD Updates** each have their own settings window.
- **List Order & Pins** opens in a centered window. You can scroll through skills, runes and spells while keeping Back and Close within reach.
- **Skills & Runes** keeps Save and Cancel visible while you scroll. Chat Settings, Keybindings and the Autoroller have a new close button in the top corner.
- **Quieter refreshes while hidden.** If TAC returns just a prompt, the HUD can hide that extra prompt and wait for the next scheduled check. Typing `tac` yourself still shows the reply.
- **Less work when opening Options.** The menu and color controls now redraw separately. Your saved settings carry over.

[Find a setting](docs/OPTIONS_AND_DISPLAY.md#finding-a-setting)

## v0.4.70 — Autowalk recovery and quieter refreshes

- **Autowalk gets you back on your feet.** If you slip and fall in place, DGHUD waits for any delay, sends `stand` once and waits for the game to confirm you are standing. It retries the same step and keeps your destination. After three retries or a drop into a different room, the walk stops so you can check your position. Use `walkstop` to cancel at any time.
- **Quieter automatic refreshes.** DGHUD now recognizes delayed groups of matching health and fatigue prompts and the “You last fed” line in background status checks. Changed health or fatigue, manually requested results and game messages stay visible.

## v0.4.69 — Refresh Settings and manual-only mode

- **Refresh Settings has its own window.** Open **Options → Refresh Settings** to choose a schedule, select individual reports or review your last 20 checks in History.
- **Turn all off** puts the HUD in **Manual only** mode. It stops the timer, Smart refresh, login and reload checks, automatic retries and the login roster. You can still type `dghud refresh` or request a single report. To restart, select an interval and turn **Login** back on.
- **Fewer stray prompts.** Timed checks handle extra blank lines and overlapping TAC or rune requests more reliably. Your typed results stay visible.
- **Clearer TAC warnings.** If a login or manual refresh misses only TAC, the HUD explains what happened and whether it will retry.

## v0.4.68 — Autowalk resumes after casting

- **Autowalk now waits for spell delays.** Cast Vigor or another spell while walking and DGHUD continues toward the same destination when the delay clears. You can use a spell name or number.
- **No repeated steps.** If you cast while the game is still confirming a move, DGHUD keeps track of that step. If a spell gives no delay, walking resumes after a short pause.
- Use `walkstop` to cancel the route. Taking a different direction yourself still stops autowalk.

## v0.4.67 — Smoother chat and lower map memory use

- **Large Map** now releases its room data when you close it. Reopening it repeatedly used to keep a copy of the map in memory each time.
- **Chat** adds new messages without redrawing the whole conversation. When a tab fills up, the oldest message rolls off, including its wrapped lines. Combat stays available in COMBAT when you hide it from ALL.
- **HUD refreshes** reuse the current layout when the panels still fit. Resizing or changing the display still adjusts the layout.
- **Map rendering** skips image reloads when the drawing is unchanged. Zoom, centering and room selection still work.
- **Cleanup** releases search and text fields when DGHUD removes their windows.

## v0.4.66 — Account readiness, shore escapes and combat cues

- **Account Info** highlights characters in bright green with **READY TO PLAY** when their timers end. The heading counts ready characters. Repairs show **Ready for pickup** separately.
- **Trained on another device?** If the old timer expired and the game still denies entry, Account Info shows **Out until** with the new local date and time. It clears the old skill, level and duration. A correction to a running timer keeps its details.
- **Emergency Shore** gives you a way back to land with Avoid swimming on. Open **Map Settings → Travel → Find shore** to preview the trip. Confirm within 30 seconds to allow just that crossing. Your route preference stays saved.
- **Smarter travel** favors land below 25% fatigue. Travel estimates learn your walking and swimming pace for each character and map. Shallow steps and named exits like `go shore` use ordinary travel time.
- **Combat cues** show **ADVANCE**, **RETREAT** or **IN RANGE** beside roundtime. Combat Insights counts paired move-closer and advance warnings once.

## v0.4.65 — Automatic swimming from marked rooms

- **Autowalk swims on the first move** when leaving a marked swimming room in any compass direction. You can still use regular directions in shallow water and named exits like `go shore`.
- **New South Lake** now marks room 1089 with an aqua wave (≋) on both maps. Search for `swim` or `aqua` on the Large Map to see all 23 confirmed swimming rooms. Your existing map picks up the change automatically.

## v0.4.64 — Adaptive refresh and smoother HUD updates

- **Adaptive refresh** is available under **Options → Refresh Settings → Profile**. It prioritizes reports during combat, training, shopping and travel, checks less often while idle and pauses while resting. Your current profile, interval and report switches stay as you set them.
- **Refresh Settings** shows the last reading and estimated next check for each report, plus recent command volume, completion rate, response time, retries and queue warnings. Sidebar indicators follow your refresh schedule.
- **Queue protection** pauses background checks when the game reports a full queue, then resumes in small groups. Commands you type keep their visible replies.
- **Backpack** reuses a confirmed, unchanged bag check for up to two minutes with Smart refresh or Adaptive. A full refresh checks again. Looking in a bag manually leaves the saved contents alone.
- **Smoother updates** redraw only the gauges that changed when possible. During slowdowns, DGHUD combines rapid map and health redraws and waits to draw hidden lists until you open them. Healing tracking still receives each health reading.

## v0.4.63 — Quieter backpack and inventory refreshes

- **Backpack** now updates quietly when the game sends a bell before the item list, including lists that wrap across lines. Looking inside a bag yourself still shows its contents and leaves the Backpack tab alone.
- **Inventory** keeps the background list and extra prompts out of the main window when you request your own inventory during an ordered automatic refresh. If the replies are ambiguous, the HUD leaves them visible.

## v0.4.62 — Reset to World Map

If your map is blank or looks wrong after an update, open **Options → Map Settings → Map → Reset to World Map** or type `dghud map world reset`. Choose **Reset Map** to confirm.

DGHUD saves and verifies your current map, turns mapping on and opens a fresh copy of the included World Map. Your edits stay on the previous copy under **Options → Change Map → My Maps**. To reopen your existing World Map without creating another copy, choose **Use World Map**.

[Reset and restore a map](docs/AUTOMAPPER_AND_MAP_LIBRARY.md#reset-to-world-map)

## v0.4.61 — Travel preferences and walk recovery

- **Map Settings → Travel** gives each character a choice of Standard, Shortest, Fastest or Avoid swimming. Previews estimate travel and swimming time. The map learns new deep-water locations and warns about low fatigue.
- **Autowalk** can try one detour after a confirmed obstruction or unexpected arrival. Use **Resume walk** after a creature blocks you.
- **Travel shortcuts** let you set home, return to your previous starting point, visit multiple rooms, find services, flag dangerous rooms and revisit recent destinations.
- **Trip history** shows the last ten routes with average and best times. Travel also tracks walking, swimming and map coverage.
- **Refresh Settings** shows the last successful refresh and gives more detail when TAC or INFO MAGICK is incomplete.
- **Equipment** uses **RH**, **LH** and **BA** to leave more room for item names. Hover over the card to read the full names.

[Travel commands and settings](docs/AUTOMAPPER_AND_MAP_LIBRARY.md#travel-settings-and-shortcuts)

## Swimming on the World Map

- **Aqua waves (≋)** mark 23 swimming rooms. Autowalk uses `swim` for compass moves out of these rooms. Search for `swim` or `aqua` on the Large Map to find them.
- **Autowalk in deep water** — If the game asks you to swim in an unmarked room, DGHUD retries the same direction once. For example, a blocked `sw` becomes `swim sw`. After you cross, the walk continues toward your original destination when the delay ends.

## Previous changes — v0.4.59

- **Rune renewals** now work for Dragons without a class. After a confirmed renewal and a fresh rune count, `shoprenewmissing` skips full runes and renews only those below their known maximum.
- **Map controls** — Double-click a room on either map or in the Large Map results to start walking. This accepts the displayed return or fall warning for that walk. A single click still previews the route.

## Previous changes — v0.4.58

- **Map Insights** ranks completed autowalk destinations. Each walk adds one to its final room. Intermediate rooms, manual movement, teleports and stops don't count.
- **Favorites** and walk counts save separately for each character on each map. To copy your old shared stars to the character you're playing, type `dghud map favorite import`. Old room visits stay out of the new rankings.

## Previous changes — v0.4.57

- Open **Options → Map Insights** or type `dghud map insights` to see your most visited rooms, visit counts and mapped steps from your current room. Click a room to preview it.
- Click **☆** in Insights or **Large Map** to pin a favorite. Matching favorites appear first in one continuous list. Double-click a room in the results to start walking.
- When a route has no confirmed way back, you can check **Remember** before choosing **Walk anyway?**. This applies only to that exact route. The HUD never saves permission to cross a marked fall.
- **Map Settings** now groups everyday controls under **Map**, editing and cleanup under **Tools**, and visit history under **Insights**.

## Previous changes — v0.4.56

- The **Practice** panel stays above chat tabs when they redraw. Close it with the larger **×** or type `dghud practice close`. Your pinned skills and practice timer stay intact.
- **Repair** clears stale reminders when `shop claim` confirms this character has nothing at that shop. Other shops, characters and past repair fees stay intact.

## Previous changes — v0.4.55

- **Equipment** now shows **RH** (right hand), **LH** (left hand) and **BA** (body armor). Empty slots show **None**. Hover over the card to read long names.
- The HUD checks a newly equipped light once and counts down its remaining minutes. Changing or removing the light clears its timer.
- The game clock shows **Day** from 6:00 AM through 7:59 PM and **Night** from 8:00 PM through 5:59 AM.

## Previous changes — v0.4.54

- Background refreshes now keep winged Dragon descriptions quiet even when the game wraps a line early or capitalizes **Stage**. Typing `info` still shows the full report. Standalone combat warnings stay visible.
- The name panel shows the stage for winged Dragons. Character details keep Elf race names together and separate profession titles from the race. Stat history recognizes winged Dragon biographies.

## Previous changes — v0.4.53

- **Combat** shows **Sitting** as soon as you trip while stepping back or fall down. It returns to **Standing** when the game confirms you stood up. In compact mode, check the HP bar for the same status.
- The HUD keeps the `sitting` and `standing` script variables in sync when another trigger clears both during a fall. A knockback by itself leaves your posture unchanged.

## Previous changes — v0.4.52

- Auto-walk can search for a hidden passage again after rapid movement and an intervening command such as `focus on`.
- At the overgrown path, the walker searches up to five times, waits for the search delay and continues toward your original destination when it finds the path.

## Previous changes — v0.4.51

- **Backpack** now refreshes during sustained combat. Repeated hits no longer keep the tab waiting.
- If you or a script inspect another bag before the HUD checks yours, DGHUD waits for the other reply to pass. Only its own check updates **Backpack** and its entries in **Damaged**.

## Previous changes — v0.4.50

- **Inventory → Backpack** shows the contents of your first backpack after login or a HUD inventory refresh if it is an open large leather backpack. DGHUD never opens a closed bag or searches a second bag.
- **Damaged** also shows damaged and broken gear inside the bag, marked **[Backpack]**. Identical items appear separately.
- Your own `look in backpack` and `look in 2 backpack` remain visible. Only DGHUD's own `look in backpack` updates the tabs.

## Previous changes — v0.4.49

- **Repair pickups** clear automatically when the shop confirms collection. Each confirmation removes the oldest matching ready copy for the current character at that shop. If you claim two of four, the other two keep their timers.
- **Current language** appears under your race and class. Type `info language` to see the full list. **Options → Refresh Settings → Language** controls automatic checks.
- **Rest pauses background checks.** DGHUD waits while you rest, then resumes when the game says `You stir from your rest.` Missed intervals never stack up.
- **Quieter character refreshes.** The disguise reminder stays hidden during automatic character reports. Manual `info` output and recovery messages stay visible.

## Previous changes — v0.4.48

- **World Map updates automatically.** If you use the default World Map, DGHUD saves your previous copy in **My Maps** and opens the new edition once. Your edits stay with the previous copy. Personal maps, renamed copies and forks stay selected.
- **6,144 rooms across 32 areas.** The map now includes both exits from the Icy Crevasse ledge, the Wraith Rim bridge paths, a missing Plains room, and clearer water and ferry markers.

## Previous changes — v0.4.47

- **Quieter background refreshes on Mac.** DGHUD keeps automatic commands quiet even when Mudlet’s command echo is set to Always. It restores your setting after each send.
- **Fewer stray character descriptions.** The HUD now recognizes wrapped `info` lines, winged Dragon descriptions, flying height and unconsciousness in a character report.
- **Cleaner command output.** During a refresh, the HUD filters matching `[sent]` lines it receives from Mudlet. Commands you type yourself, chat and combat messages stay visible.

## Previous changes — v0.4.46

- **Options → Account Info** now shows the skill level you’re training toward and the original lesson length. For example, **First Aid · Lv 8 → 9 · 2h total** stays visible as the countdown changes.
- **Spur’s Administration Building** has its own eight-room map. From Shoteron Way (room 1327), use `go build` to enter and `go exit` in the lobby to return. Both office doors work in either direction.
- To see the new layout, select **Options → Change Map → Use World Map**. Your previous map stays available in **My Maps**.

## Previous changes — v0.4.45

- **World Map** now has 6,135 rooms across 31 areas. Explore the lower Icy Crevasse, the waterfall and Ilmand’s Tower in Tarath Bends. Rathanus Road now passes through the missing room before Southern Plaza.
- **Your current map stays selected.** Look for a one-time message after entering the game. Open **Options → Change Map → Use World Map** to load the new edition as a separate copy. You can return to the previous one under **My Maps**.
- **Slips and falls** stop an active walk. The mapper marks each reported drop with an orange dashed line and shows landing room numbers on hover. The walker never uses a fall as a shortcut. The mapper also recognizes more passages, including jumps, squeezes and swims through named exits.
- **Options → List Order & Pins** lets you move skills, runes and spells, order your pins and hold individual rows in place. Sort remaining skills or spells by up to three fields, or sort runes by weaves and name. Try highest level, then fewest uses, then name. The sidebar updates immediately and the main display follows on your next report.

## Previous changes — v0.4.44

- **Character Insights** now shows **Channeling (lay hands)** for all clerics as soon as the game reports their class. Each `lay hands` attempt uses the character’s Channeling level when known.
- Other classes keep their First Aid stats without the cleric rows in Combat, Skills, and hunt reports. Your saved history stays intact.

## Previous changes — v0.4.43

- **Inventory → Repair** now shows pickup dates and times in your computer’s time zone, matching **Account Info**. The date and time zone reflect any daylight saving change before pickup.
- **Existing repairs** update automatically. Your pickup deadlines, countdowns and reminders stay the same.

## Previous changes — v0.4.42

- **World Map** adds 1,258 rooms, including Saldaea, Tazanda'ar Keep, Spur Sky and Twin Towers Mansion. Explore more of Rathan and the Spur Outskirts. Search for `Sky over` to find ground landmarks.
- **Shield blocks** count partial saves such as “barely stopped” and now pick up older split combat messages. Misses stay out of the block rate.
- **First Aid and Lay Hands** compare your HP when you send the command with the change around a confirmed success. Reaching full health counts as a success but stays out of HP averages, totals and rates.
- **`trainall`** can reuse your last complete character refresh once if the skills are less than 60 seconds old. It still checks for zero uses, skips Brawling and Dodging, and starts at the lowest level.
- **Quiet refresh** recognizes late replies to an automatic group that starts with skills. Commands you type stay visible.

To open the new map, choose **Options → Change Map → Use World Map** or run `dghud map world use`. Your existing map stays available under **My Maps**. Make ship crossings manually and restart your walk after arrival. Routes have not been verified in game.

## Previous changes — v0.4.41

- **Account Info** shows the exact local return time, including seconds and time zone. Watch the final minute count down in seconds. If the game denies entry and identifies the character, the HUD can restore or correct the deadline. An unknown reason appears as **Timeout**.
- **Training, repairs and character records** retry temporary save failures while your profile stays open, even at the character menu. Give a **Not saved yet** warning time to clear before closing Mudlet. A damaged or externally changed file stays protected.
- **Character History** reconnects to your current room when you switch saving back on. Fresh bank and shop reports work without leaving the room.
- **Mapper** switches now agree. Turning the mapper off closes the large map and stops walking. Starting with it off leaves native map information and room labels alone.
- **Preferences** can save on installations that load LuaFileSystem only as a module. Alerts and training pins can recover after temporary file access problems.

## Previous changes — v0.4.40

- [**Character History**](docs/TROUBLESHOOTING.md#skill-rates-with-the-mapper-off) retries temporary file access failures at the next one-minute save, even with the mapper off. Keep the profile open and leave History on while it retries.
- If history loaded before the interruption, pending skill counts stay in memory until saving succeeds. If history could not load at login, earlier progress stays in the session totals only.
- **History paused** now gives a more specific reason, including when the HUD cannot check a backup or temporary file.

## Previous changes — v0.4.39

- **Character History** now loads its file tools independently of the mapper. Keep the map off and History on to save skill progress. If a save fails, the message gives a more specific next step.
- [**Character Insights → Combat**](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#combat-measurements) adds Psionics, Efficiency, Maintenance and Records. Review PSI costs and concentration failures, compare damage and healing per second of roundtime, and track repairs and personal bests.
- **Account Info → select a character → Tools → Sessions** shows up to 20 completed sessions per character. With History on, you can look back at skill use, kills, healing and net silver from recorded transactions.
- [**Options → Refresh Settings → Profile**](docs/OPTIONS_AND_DISPLAY.md#refresh-settings) offers Normal, Practice, Hunting, Minimal and **Adaptive**. Adaptive prioritizes the reports you use during combat, training, shopping and exploration. When you are idle it checks less often. Your existing interval and disabled reports are preserved. Hover over a sidebar indicator to see when that report last updated, or click it to refresh just that report.
- **Map safety** adds confirmation for marked fall risks, an optional **Avoid Fall Risks** setting and warnings for repeatedly failed exits. After an unexpected move, the walk stops and keeps your destination for review.
- **Timed training** shows the local return time and how many skills were still waiting when the game interrupted `trainall`. Training stays paused until you choose to start again.

## Previous changes — v0.4.38

- [**Options → Account Info → Find**](docs/OPTIONS_AND_DISPLAY.md#account-tools) searches dated records for equipped and carried items, bank boxes and repairs. Select a result to see the original record.
- **Timers** now includes training, death timeouts and repair pickups. Choose visual or sound alerts if you want a reminder while your profile is open.
- **Wealth** shows cash and teller readings separately. **Compare** puts two characters’ stats and skills side by side. If two branches serve the same box for one character, group them in **Banks** to show only the newest inspection in Find.
- Select a character and open **Tools** to set goals, compare gear, check listed prices against purchases and rank saved hunts by profit or survival. Saving shop listings starts off.
- Item searches are read-only. Each character keeps separate records. Route previews use only the character in play and never start a walk.

## Previous changes — v0.4.37

- [**Options → Account Info**](docs/OPTIONS_AND_DISPLAY.md#account-info) opens a character browser. Choose a name, then use **Previous** and **Next** to compare characters on the same tab, even while they’re offline.
- Check the last reported room, coins, vitals, training and death timers, lifetime totals, skills, equipped and carried gear, repairs, spells and runes.
- **Banks** keeps each room’s balance, box inspection and subsequent transfers separate. Spur and Treehaven may share a box. Check the dates before relying on older readings. Rathan has its own record. Use `look in box` after opening a box from the teller.
- Details fill in as you play. **Character Insights → History** controls saving new readings. The HUD sends no extra commands for Account Info and saves no account usernames or passwords.

## Previous changes — v0.4.36

- **Options → Account Info** lists characters across accounts used in this Mudlet profile. It shows their names, race and class when known, plus local return times for training and death timeouts. The roster saves no account usernames or passwords.
- **Character Insights → Skills → Practice panel** puts pinned skills beside the game. Drag the header to move it. See level, uses left, pace, estimated time to train and time since reset. Click **Pinned** to show only ready skills or **Edit** to change pins.
- Both features use readings the HUD already receives. Neither sends extra game commands.

## Previous changes — v0.4.35

- **`trainall` now trains your lowest-level skills first.** When two skills are at the same level, the lower skill number goes first. Pins and display sorting won’t change the training order.
- Only skills with zero uses remaining qualify. Brawling and Dodging are still skipped. Use `trainallstop` to stop the queue.

## Previous changes — v0.4.34

- **Roundtime** now updates the countdown and combat details without redrawing the whole HUD every second.
- **Character Insights → Combat → Disarming** shows success by skill level, starting stance and opponent. Already unarmed targets and unconfirmed attempts stay separate from confirmed failures.
- **Tactical** shows how many practice targets are present, how close the nearest one is and how the count changed since the last report in that room. A stale reading is flagged when targets move or break.
- **Training Assistant** shows confirmed uses, skill results and observed fatigue loss and recovery since reset. Training estimates now work with the 120- and 240-second refresh intervals.
- **Options → Refresh Settings → Smart refresh** can reuse recent reports and check for skill or target changes when you are idle. It starts off. Login and manual refreshes still check all ten reports.

## Previous changes — v0.4.33

- Automatic **TAC** refreshes now keep long lists of practice targets and other creatures out of the main window. The TAC sidebar still shows how many are in each rank.
- Type `tac` to see the full list, even during an automatic refresh.

## Previous changes — v0.4.32

- **Character Insights → Combat → Shield blocks** shows how many incoming hits your shield or buckler blocked. Full and partial blocks count once each. Misses and fumbles stay out of the calculation.
- Compare **Shield Use levels and stances** side by side. See the number of hits behind each percentage and how the rate changes between levels. New saved practice runs also include the block rate.
- Tracking begins with new combat results. Run `skills` and `status` before practice to confirm your level and stance. Turn on **History** to keep results across sessions.
- Combat tracking now recognizes ghoul bile attacks, zombie grabs and ice blasts that could previously go uncounted.

## Previous changes — v0.4.31

- **Character Insights → Combat → Stances** compares hit rates, misses, damage dealt and taken, shield defenses and time spent in each stance.
- **Skills → Stances** shows uses and uses per hour for each skill. If you changed stance between readings, those uses appear under **Mixed / unknown**.
- **First Aid, Lay Hands and Turn Undead** show results by starting stance and skill level. Pick two levels to compare confirmed success rates. Lay Hands uses your Channeling level.
- **Combat** now breaks down armor protection, damage by body location, spell costs and Turn Undead outcomes by creature.
- **Hunting** adds skill uses and equipment condition changes to new saved hunts. Preview and copy a report to share it yourself.
- **Refresh Settings** shows the last 20 automatic checks and retries.
- **World Map** updates Rathan names, marks missing training and pawnshop locations and warns about known falls in the route preview. Existing maps stay selected. Choose **Options → Change Map → Use World Map** for a fresh editable copy.

## Previous changes — v0.4.30

- **Combat colors** make all five stances easier to spot. Standing is green and Sitting is yellow. Customize them under **Options → Color Settings → Text Styles → Combat**.
- **Character Insights → Combat → Compare** lets you save up to ten practice runs per character and compare incoming damage, defenses and healing. Buckler blocks, parries and deflections now count toward shield defenses.
- **Upkeep** shows how much fatigue each maintained spell costs. **Gear** shows observed changes in equipment condition and estimated time worn.
- **Skills → Training Assistant** lets you set personal level goals with **+1** and marks them reached when your skill list confirms the new level.
- **Hunting** shows kills, net silver, damage and successful treatments by room for new hunts. Older saves keep their totals.
- **Login refresh** fixes a timing issue that could cause a false “Could not confirm TAC” message when the first room report arrived during login.

## Previous changes — v0.4.29

- **World Map** adds 49 rooms and corrects the placement of Emjedah’s shipyard, warehouse and sewers. Autowalk can continue after finding the overgrown path. Check the return route before taking a one-way passage.
- **Map review** shows problem exits, unexplored branches and frequent destinations. Try `dghud map review`. Use `dghud map favorite` to save your current room and `dghud map favorite list` to see your favorites.
- **Refresh Settings** shows when each section last updated. Missing enabled reports can retry once when idle. Commands you type stay visible.
- **Inventory → Repair** tracks pickup countdowns and fees. Preview a route to the smithy, turn on gear alerts for pickup reminders, or count a fee toward your current hunt. Use `shop claim` at the original shop to update a pickup time.
- **Training** learns the skills offered when you run `train list`. For the next five minutes at that trainer, `trainall` skips unavailable skills and suggests known alternatives. Type `dghud trainers` to review saved trainers.
- **Combat and healing** now include range and energy cues beside roundtime, estimated healing per minute and a breakdown of wounds healed by body part.
- **Shopping** recognizes confirmed free rune renewals as zero cost. Scripts can check for pending posture changes and group rune refreshes after a renewal batch.

## Previous changes — v0.4.28

- **Inventory → Repair** keeps pickup reminders and the **Mark picked up** button visible when you move, refresh your inventory, resize the window or switch tabs.
- **Existing reminders are preserved.** If a repair disappeared from view, reopen the Repair tab after updating. You don't need to submit the item again.

## Previous changes — v0.4.27

- **Inventory → Damaged** groups damaged and broken gear from both Equipped and Carried. Each complete inventory refresh clears items you no longer have or have repaired.
- **Inventory → Repair** saves the item, shop, room number and pickup time when the smithy accepts a repair. Pickup times use your computer’s local time zone, including for repairs already saved. Reminders stay with your character across logins. If you missed a pickup message, use **Mark picked up** to clear the reminder manually.
- **Quieter automatic refreshes** keep extra `>` prompts out of the way when you use commands such as `treat`, `lay hands` or `look`. Your action results remain visible.

## Previous changes — v0.4.26

- **Choose how often the HUD refreshes.** Open **Options → Refresh Settings** and select **15s**, **30s**, **60s**, **120s**, **240s** or **Off**.
- **New profiles refresh every 60 seconds.** Existing profiles keep their saved interval and individual report settings. Login and `dghud refresh` still check all ten reports, even with scheduled refreshes off.

## Previous changes — v0.4.25

- **Quieter TAC refreshes.** A player standing alone behind you no longer has their name printed on each automatic refresh when the room list misses them. They still appear in the Tactical panel. Typing `tac` yourself still shows the full report.
- **More selective training.** `trainall` now skips Brawling and Dodging, even at zero uses. You can still train Brawling manually.

## Previous changes — v0.4.24

- **Smoother map zoom.** Scroll up or down with two fingers on a trackpad to zoom in small steps. Scroll sideways to pan. The embedded map and Large Map skip unnecessary redraws at the zoom limits.
- **Keep dragging across the edge.** The map follows the pointer while you hold the button and stops when you let go. Quick drags are less likely to cause a pause.
- **Move the Large Map more easily.** Drag the green title to restore and move a maximized map inside Mudlet. The separate window now uses its actual position on supported clients, including on a second monitor.
- **Safer room double-clicks.** Finishing a drag or waiting for a redraw won’t accidentally activate a previously selected room.

## Previous changes — v0.4.22

- **Game Time now syncs automatically.** DGHUD checks the game clock at login, on a full refresh and during scheduled refreshes. This fixes a blank clock after login or a HUD reload.
- **Choose when to sync.** Under **Options → Refresh Settings**, turn **Game Time** off to skip scheduled time checks. Login and full refreshes still check all ten reports.
- **Keep playing during a refresh.** The HUD hides its own time replies. Typing `time` yourself still shows the full answer, and the clock can update during combat without sending an extra Enter.

## Previous changes — v0.4.21

- **Organize your lists.** Open **Options → List Order & Pins** to arrange skills, runes and prepared spells. Pin favorites in your preferred order, fix individual rows and sort the rest. The sidebar updates immediately. Run `skills`, `info magick` or `info runespells` for the updated main display.
- **Renew only depleted runes.** `shoprenewmissing` checks your current weaves and renews any rune below its known maximum. The HUD learns each limit after a confirmed renewal or implant and a fresh count. It skips unknown limits.
- **Track your practice time.** Combat and Skills Insights show an elapsed timer beside **Since Reset**. **Restart** resets the timer and hourly rates together.
- **Keep Dodging out of training.** Dodging stays at the bottom of HUD skill lists and `trainall` skips it.
- **Check the next refresh.** **Options → Refresh Settings** shows how many reports updated and when the next check is due. Repeated attacks and movement can delay a scheduled check by up to three seconds. Active walks, quick commands and pending replies can take longer.
- **Find settings faster.** Options now groups related controls under Character, Skills & Lists, Display & Chat, Maps & Controls, and Help & Updates.

## Previous changes — v0.4.20

- **Choose your refresh schedule.** In **Options → Refresh Settings**, pick 30, 60 or 120 seconds, or turn scheduled checks off. Toggle each report separately. Login and `dghud refresh` still check everything.
- **Less clutter during play.** Background checks wait briefly during combat and movement, and skip reports you just requested. Fixed stray equipment names, drug timers with no seconds, character details after death and extra delay output. Commands you type stay visible.
- **See what trained.** `trainall` still targets skills with zero uses left. Its summary shows how many requests succeeded, were refused or went unanswered.
- **Compare weapons and hunting spots.** Character Insights shows weapon accuracy, observed fatigue changes and DPS when the game reports damage amounts. Rank saved hunting locations by kills or net silver per hour.
- **Estimate your wait.** `rr insights` estimates how many in-place rolls might meet all your targets together. With enough timed rerolls, it also estimates the wait. High-total overrides alone do not count.

## Previous changes — v0.4.19

- **Quieter TAC refreshes.** The HUD now reads the layout of each tactical rank so newly encountered creatures can appear in the sidebar without printing the roster every 30 seconds.
- **More reliable refresh confirmation.** Fixed a cause of the “Could not confirm TAC” warning for groups with unfamiliar creatures, invisible characters and names that wrap onto another line.
- **Manual reports stay visible.** Type `tac` to see the full report. The HUD leaves uncertain lines visible to protect chat and combat messages.

## Previous changes — v0.4.18

- **Keep renewing while you check spells.** After `shoprenew` or `shoprenewall` queues your runes, other commands like `info runespell` leave the queue running. Use `shoprenewstop` to stop it.
- **Recover older stat raises.** Open `dghud insights` → **Gains → Import logs → Scan logs**. Review the changes for your current character, then choose **Apply** or **Cancel**. Scanning uses local text logs and sends no game commands.
- **See which skills contributed.** Open **Gains → By skill** to see what you trained when each stat increased. The most frequent skills appear first, including ties.
- **Read the confidence labels.** Limited, Moderate and Strong reflect the number of recorded raises. A skill you train often has more chances to appear. The HUD leaves unconfirmed levels blank.

## Previous changes — v0.4.17

- **Character Insights → Gains** now lists each new stat raise under the stat it improved, newest first. See the date, the skill named by the trainer and the levels your skill reports confirmed.
- **Manual Dexterity** raises now appear separately from Dexterity in Gains and show up in ALL chat.
- Turning on **History** keeps up to 1,024 raise details per character. Older totals stay intact. Type `skill` to check the resulting level if automatic refresh is off.

## Previous changes — v0.4.16

- **Runes** now refresh correctly when your list includes `cure-all`. A complete `INFO MAGICK` report showing no runes clears old counts. An incomplete report keeps your last confirmed counts.
- **[List Order & Pins](docs/OPTIONS_AND_DISPLAY.md#list-order--pins)** saves pins and row positions for each character. Try sorting skills by highest level, then fewest uses, then name.
- **Character Insights → Skills** shows elapsed time beside **Since Reset**. Use **Restart** to start measuring uses per hour again.
- **Options → Refresh Settings** shows the last automatic report count and the next check. Combat and movement can delay a check by up to three seconds. Other active operations can take longer.
- **Quiet refresh** keeps more TAC names and equipment descriptions, including enchanted boots, out of the main window. You can still type `tac` or `status` to see the full report.

## Previous changes — v0.4.15

The 30-second refresh now keeps grumpy trolls, lesser spirits, skeletons and zombies in the **TAC** panel without printing the roster in the main window. Type `tac` to see the full report at any time.

## Previous changes — v0.4.14

- Open **Character Insights → Summary → Dashboard** to compare days, weeks and personal records.
- Use **Hunting → Finish & save** to compare your last ten hunts by location and net profit per hour.
- Pin skills in **Skills → Training Assistant** to estimate when you will be ready to train.
- Choose **Alerts** for optional visual or sound notices about health, fatigue, equipment, runes, food, water, training and recovery.
- Compare two saved builds in **Roll Insights** and see which offers stopped only because of the high-total override.
- Combat now captures shot results, tracks positioning and fatigue warnings and counts healed puncture wounds. See the last measured HP change for First Aid and Lay Hands.
- The HUD recognizes numbered enemies, checks late kill confirmations and hides one matching final health prompt after a complete background refresh. Confirmed posture updates both `standing` and `sitting`.

See [Character Insights](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#character-insights) and [Roll Insights](docs/AUTOROLLER.md#roll-insights).

## Previous changes — v0.4.13

- The 30-second refresh now recognizes expanded rune lists, wrapped invisible character descriptions, starred TAC names and gophers. Commands you type still show their replies.
- Open [Hunting](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#tracking-a-hunt) with `dghud hunt`. Start a timer to compare kills, coins and combat results per hunt and per hour. Pause it for breaks or reset it for the next hunt.
- Open **Character Insights → Combat** or type `dghud insights combat` to compare **First Aid** and **Lay Hands** on yourself. See attempts, outcomes, success rates, and individual wounds mended.
- See estimated minimum, average and maximum healing. Gains that reach full health count toward total HP and HP per hour only. Switch between **Session**, **Since Reset**, and **Lifetime** to compare training runs.

## Previous changes — v0.4.12

- **Character Insights** now opens in front of the dimmed background. Click **Close** when you’re finished. Clicking the background leaves the panel open.
- **Combat** shows total damage, damage per hour and the largest measured hit. Scroll down for full and partial shield defenses, armor absorption, First Aid outcomes and incoming damage by body location and type.
- **Recovery** shows treatment attempts, success rate and other heals. HP totals appear when the game supplies a number.

## Previous changes — v0.4.11

- **Refresh confirmation** appears in the main window after login or a manual refresh. Automatic checks stay quiet and remove matching extra `>` prompts.
- **Character Insights → Combat** shows hits, misses, hit rate, hourly rates, fumbles and measured damage.
- **Character Insights → Skills** shows uses and uses per hour for each skill. **Restart** times a new practice interval without clearing your session or lifetime totals.

## Previous changes — v0.4.10

- **Quiet refresh** updates skills, tactical ranks, combat status, inventory, roundtime, character details, religion, prepared spells, game time and rune weaves at login, on `dghud refresh` and every 60 seconds by default while playing. Login still shows `who all`. Commands you type remain visible. Use `time` to sync the game clock.
- **Spells** sits next to **Runes**. Use `info runespells` for prepared corridors and `info magick` for weave counts.
- **Combat** moves below your character details. The right sidebar has more space for Inventory and the shared list. Enable **OPTIONS → MOVEMENT BUTTONS** to bring back the compass and GO buttons.
- **Roll Insights** adds a fit breakdown and final pool fit. **Character Insights** shows training progress and session shopping totals.
- **Map browsing** lets each map keep its position when you pan. Recenter to follow your character again.

## Previous changes — v0.4.9

- **Tactical** now shows complete rank lists even when combat continues without a prompt. Typing `tac` again or queuing an attack keeps the latest target counts and distances visible. Combat and movement still mark the list stale so you know when to refresh.

## Previous changes — v0.4.8

- **Tactical** keeps “I don't see what you are referring to” out of the list of occupants. Long lists that wrap across lines keep their names and counts together.
- **Login** runs `who all` once after `time`. Manually checking the time or running `dghud refresh` leaves the roster alone.
- **Roll Insights** adds **History → In place → Compare races**. Choose a build to compare how often different races met your targets for the same class and prime stats. Results appear once two races each have 100 comparable rolls. These are your saved results, and future rolls can differ.

## Previous changes — v0.4.7

- **Roll Insights** compares all your targets on the same rolls. Save named builds, lock priority stats, try a minimum Fit and see what you can afford in Assign.
- **Character Insights** shows session and lifetime progress, stat gains and skills ready to train. Open it with `dghud insights`.
- **Shopping** tracks purchases, sales and rune renewals. Type `dghud shop` to review receipts, check unanswered requests and find past prices. Saving detailed receipts is optional.
- **Runes** marks empty and low counts and shows when you last checked. Automatic renewals stop on a recognized renewal refusal.
- **Tactical** shows ranks and recent combat hints. Fumbles, unconsciousness, standing and novice protection now update more reliably.
- **World Map** adds 430 rooms, including Emjedah and Festival of Lost Stars. Use **Options → Change Map** to choose the revised map or keep using your own. Some routes are inferred and remain unverified in game.
- **Autowalk** can search up to five times for a missing mapped passage. After a confirmed discovery it waits for the delay to clear and resumes the original route. You can stop with `walkstop`.

## Previous changes — v0.4.6

Open [Roll Insights](docs/AUTOROLLER.md#roll-insights) in **Options → Autoroller** or type `rr insights`. See how often all your minimums appeared together, which roll came closest and which stats fell short. Use **−** and **+** to compare different targets on those same rolls. **Copy to Draft** lets you review changes before you save.

Use `rr history` to compare saved race and class combinations. History stays in your profile with logging enabled. In-place rolls and unassigned pools are tracked separately. After 100 assigned rolls for a build, try suggested targets based on what you actually rolled.

## Previous changes — v0.4.5

If you've already saved the World Map, upgrades skip the map prompt and keep your current selection, even if you renamed the map or switched back to a personal map.

**Use World Map** shows a loading message, ignores repeat clicks while opening, and reuses your existing copy of the same revision. The HUD does less work when importing rooms and verifying map backups. If verification takes too long, the switch stops and your saved maps stay protected.

## Previous changes — v0.4.4

The [autoroller](docs/AUTOROLLER.md#current-characteristics-and-score) now scores **Great as 7**, **Excel or Excellent as 8**, and **Super or Superb as 9**. Both rolling methods use the corrected values for totals, session highs and stopping rules.

You can set individual minimums up to 9 and total targets up to 99 across 11 stats. Existing settings stay the same. Run `rr show` to check your thresholds.

## Previous changes — v0.4.3

Click **↗ Large Map** or enter `dghud map large` to open a separate window on supported versions of Mudlet. Drag its title bar to move it to another screen.

- Drag the green right or bottom edge to change one dimension, or the gold lower-right corner to change both.
- Use **Smaller** or **Larger** to resize the window in steps. **−** and **+** control map zoom.
- If Mudlet cannot open a separate window, the map opens inside the main window.

## Previous changes — v0.4.2

Open **Options → Change Map** to see the credit for the included **Dragons Gate World Map**. Your current map stays selected.

> 6,552 rooms across 32 areas. World Map layout and labels are in large part from the Merlin Client starter map, mapped by Daemon. Used with permission. See [merlinclient.com](https://merlinclient.com/).

## Previous changes — v0.4.1

You can now use the World Map even if some or all of your rooms were created outside DGHUD. Run `dghud map world use` to save and verify the entire current Mudlet map before switching. Return through **Options → Change Map → My Maps**. DGHUD keeps your personal map separate and leaves its room ownership intact.

## Previous changes — v0.4.0

The **Dragons Gate World Map** comes with the HUD. New profiles with an empty map start with it. Existing profiles keep their selected map. Open **Options → Change Map** to preview the included map, use an editable copy, or switch back under **My Maps**.

The embedded map and **Large Map** share their room symbols, labels and route previews. Search for a shop or bank, check whether a return route is mapped and stop a walk if an entrance is blocked. Routes have been checked offline. Conditions in the game can change.

[Choosing a map and walking to a destination](docs/AUTOMAPPER_AND_MAP_LIBRARY.md#choosing-a-map)

## Previous changes — v0.3.111

- Input alignment is safely paused on Mudlet 5.1.0, where horizontal input margins can make the command line grow while typing. The prior native input layout is restored, and a saved ON preference stays saved as **ON (PAUSED)**.
- If Mudlet's version cannot be checked, alignment also pauses instead of applying an unverified margin. The rest of the HUD remains available; updates do not reset your preference.
- **OPTIONS → AUTOROLLER → MINIMUMS ONLY (DRAFT)** sets up strict characteristic minimums without a high-total bypass. Review your minimums and click **SAVE**; the preset does not start rolling or send commands.
- The preset preserves your characteristic targets, alert sounds, maximum-roll safety cap, delay, and logging preferences. Help now explains why hard-stop OFF is different from normal-target OFF and why GAME AUTO does not enforce individual minimums.

See [input alignment](docs/OPTIONS_AND_DISPLAY.md#align-command-input) and [Minimums Only](docs/AUTOROLLER.md#minimums-only-preset).

## Previous changes — v0.3.108

- Manually requested `breakd wealth` / `breakdown wealth` reports display in the main console as **Name** / **Silver**, sorted highest to lowest. Names align left; silver uses commas and aligns right.
- Zero balances remain included; equal balances keep the game's original order.
- Formatting adds no game queries, permissions, chat forwarding, or separate wealth storage.

[Read about wealth report formatting](docs/COMMAND_REFERENCE.md#wealth-report-formatting-v03108).

## Previous changes — v0.3.107

- **PRIVATE** keeps direct conversations; **LINK** keeps shared mental/ESP broadcasts and Dragon, Psycian, and Secian links. Updating older versions applies this separation without clearing history.
- Recognized link frames previously captured with a PRIVATE or WHISPER label now display in LINK and do not trigger PRIVATE alerts. Original records remain unchanged; unrelated personal categories are preserved.
- Every HUD-generated rune refresh uses **`info magic`**, including login, `shoprenew`, and `shoprenewall`. Manually typed `info mag` still works.

[Read the chat routing guide](docs/CHATBOX.md#the-link-tab).

## Previous changes — v0.3.106

- Resize chat through **OPTIONS → CHAT SETTINGS → HEIGHT**: choose **Compact**, **Normal**, or **Large**, or use **Smaller −20px / Larger +20px**.
- Drag the chatbox's bottom edge and release to save a custom height. Chat stays aligned above the main display; smaller chat gives that display more room.
- **RESET SIZE** restores Normal without changing history, tabs, sounds, Show in ALL, or outgoing-capture preferences.
- Size is saved per Mudlet profile through character changes, restarts, and updates. Short panes limit the visible height without discarding the requested size.
- The right-side Skills / Runes and Inventory cards keep their existing layout; chat resizing does not enlarge them.

[Read chat sizing instructions](docs/CHATBOX.md#resize-the-chatbox).

## Previous changes — v0.3.105

- **PRIVATE** now shows whispers and one-to-one mental contacts, including outgoing named CONTACT requests. Direct contacts no longer appear in LINK as well.
- **LINK** keeps mental/ESP, room/global contact broadcasts, and Dragon, Psycian, and Secian links together. Existing saved history is retained; the views change, not the original messages.
- PRIVATE sound alerts apply only to direct conversations. Source-specific sounds and Show in ALL choices are preserved; outgoing requests remain silent.
- Identical words sent privately and as a broadcast are kept separately rather than mistakenly discarded as duplicates.
- Visibility now recognizes **You are now invisible.** and **You are no longer invisible.** immediately. Command echoes, quoted chat, and other characters' INFO cannot falsely change your status.

[Read the chat filters](docs/CHATBOX.md#built-in-filters) and [visibility guide](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#hidden-visible-and-unknown).

## Previous changes — v0.3.104

- **LINK is now the standard chat tab**, combining mental/ESP/contact, Dragon, Psycian, and Secian messages. There is no separate/combined switch to find or enable.
- Existing profiles upgrade automatically, including those saved with separate tabs in v0.3.103. Messages, original channels, source-specific sounds, Show in ALL choices, and outgoing-capture OFF are preserved.
- LINK can still be dragged to your preferred position. Personal LINK and LINK VIEW categories remain independent and cannot disable the standard tab.

[Read the LINK guide](docs/CHATBOX.md#the-link-tab).

## Previous changes — v0.3.103

- Outgoing `contact <target> <message>` requests now appear in MENTAL after a confirmed character session. Matching own broadcast echoes are shown once, without self-alert sounds. Turn capture off in **OPTIONS → CHAT SETTINGS**.
- Prefer fewer tabs? Select **LINK TABS: COMBINED LINK** to view MENTAL, DRAGON, PSYCIAN, and SECIAN together. Separate tabs remain the default; source history, Show in ALL choices, sounds, and separate tab order are preserved.
- A new **Visibility: Hidden / Visible / Unknown** indicator appears below Food and Water. It follows confirmed hide/reveal notices and your own INFO, supports wrapped output and invisibility, and marks old confirmations as stale. Hide it with **OPTIONS → HIDDEN / VISIBLE**.
- Other characters' INFO no longer overwrites your Food, Water, or visibility. Failed hides, absent concealment wording, and quoted chat do not invent a visibility change.
- Observer/session regression checks cover cached login data, disconnects, failed setting saves, reloads, and history retention. No extra INFO or SPELLS polling was added.

Effects and Tactical displays are not included yet: representative active-effect output and a defined Tactical source are still needed.

See [outgoing CONTACT and combined LINK settings](docs/CHATBOX.md#outgoing-contact-messages) and [visibility](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#hidden-visible-and-unknown).

## Previous changes — v0.3.102

- **MENTAL** combines ESP, contact thoughts, and generic mental links in one clear tab.
- **PSYCIAN** has its own tab for explicitly named Psycian links. **DRAGON** and **SECIAN** remain separate for their named links.
- Saved chat history displays under the correct tabs without rewriting the original messages. Older ESP/CONTACT tab order, Show in ALL, and sound preferences migrate automatically.
- MENTAL and PSYCIAN have independent Show in ALL and sound controls. Existing choices are retained where possible; new profiles still start with only STAFF sound alerts on.
- Repeated messages still deduplicate, but identical text received through different mental communication formats is kept separately.

[Read the Chatbox Guide](docs/CHATBOX.md#built-in-filters).

## Previous changes — v0.3.101

- Fixed autoroller Presence and Luck minimums showing **OFF** while an older Voice or Appearance target remained active.
- Turning either minimum off now clears both names and stays off after saving, restarting, and updating. Numeric targets and legacy commands remain compatible.
- Use `off` to ignore a characteristic. `1` is still an enabled minimum and can reserve a pool value in **MY MINIMUMS + AUTO**.

[Read the autoroller minimum settings](docs/AUTOROLLER.md#characteristic-minimums).

## Previous changes — v0.3.100

- Fixed `shoprenewall` rejecting valid rune responses that include modifiers, shapes, and corridor instructions.
- Rune counts refresh as soon as the elemental table ends, without waiting for the rest of the magic output. Renewals still require the completed response and remain one second apart.
- Chat messages mentioning weave counts no longer become rune data. Repeated headers, conflicting counts, and incomplete lists cannot start renewal commands.
- The Runes tab, exported variables, and existing rune APIs use consistent validated counts. Failed redraws can retry, and resized lists remain visible with native Mudlet widgets.
- `trainall` remains **0 uses only**. If an older personal alias also matches `trainall`, disable that alias yourself to avoid running both scripts; DGHUD does not remove personal aliases.

[Read the commands and safety notes](docs/COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts).

## Previous changes — v0.3.99

- Runes now use clear **Runes / Weaves Remain** columns with the counts aligned on the right.
- `shoprenew` refreshes runes and renews those below 20 weaves; `shoprenewall` renews the whole fresh list.
- `trainall` refreshes skills and raises known skills with 0 uses by their game skill numbers.
- Renewal/training commands are spaced one second apart. Independent, saved, on-by-default switches are in **OPTIONS → Skills & Runes**; stop with `shoprenewstop` or `trainallstop`.
- Fresh rune counts are available as Lua variables, without overwriting unrelated globals or removing the existing rune APIs.
- Removed the balance/alignment row from the name box and added wrapped staff-referral messages to STAFF capture.

[Read the commands and safety notes](docs/COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts).

## Previous changes — v0.3.98

- In the normal combined layout, **Inventory** and the combined **Skills / Runes** card now have the same height and width, evenly splitting the available space below content-sized **Combat** across window sizes and Mudlet MultiView panes.
- Existing fonts, aligned columns, sorting, tab choices, and horizontal/vertical scrollbars are unchanged. **COMBINED SKILLS / RUNES OFF** keeps the separate-box sizing unchanged.
- When the window is too short for both cards to fit complete rows, tabs, and the Inventory footer safely, the existing three-way Inventory / Runes / Skills compact/tabbed fallback continues without forcing tiny fonts or clipping.
- Very short panes now give complete rows and horizontal scrollbars priority over duplicate headings and inner whitespace. Inventory totals move into the scrollable list when they cannot fit below it.
- Food and Water now recognize explicit recovery and stop messages, including **Full** and **Sloshing**. Sloshing is a stop-drinking warning. See the [six exact status transitions](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#identity).
- Wrapped, confirmed complete INFO still reports **Satiated** / **Quenched**, or **Ok** for an omitted status. Eating/drinking, burps, “not bad,” and “hit the spot” alone never infer status.

[Read the sidebar guide](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar) or the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.98).

## Previous changes — v0.3.97

- **OPTIONS → COMBINED SKILLS / RUNES** defaults to **ON**, with a taller tabbed card below the separate Inventory card and its existing **Equipped** / **Carried** tabs. Combat stays at the top, sized to its contents.
- **Skills** is selected initially. The layout choice and selected **Skills** / **Runes** tab are saved per profile through updates, restarts, and character changes.
- Both lists update behind the tabs; switching tabs displays saved data and sends no extra game commands.
- Existing fonts, sorting, colors, aligned columns, and horizontal/vertical scrollbars are preserved.
- Turn the option **OFF** for separate Runes and Skills boxes. The existing three-way Inventory / Runes / Skills compact tabs remain a fallback for short or narrow windows.

[Read the sidebar guide](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar) or the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.97).

## Previous changes — v0.3.96

- Choose a personal WAV or a built-in **Three-Tone**, **Chime**, **Alarm**, or **Horn** for a qualifying autoroller result.
- Open **OPTIONS → Autoroller**, then scroll to **ALERTS** in the same settings window. Use **CHOOSE WAV FILE…**, **PREVIEW**, **STOP PREVIEW**, and volume **1–100**, then click **SAVE**.
- Completion sounds default to **ON**, **Three-Tone**, volume **75**; repeating alerts default to **OFF**. Optional reminders repeat about every ten seconds, wait for longer sounds between plays, and stop after five minutes.
- A persistent **AUTOROLLER TARGET HIT** notice appears even with sound off. **DISMISS / SILENCE** acknowledges the alert without accepting or discarding the result; final acceptance stays manual.
- Automatic placement must be confirmed before a success alert. Errors, disconnects, and the maximum-roll limit are not reported as successful rolls.
- Validated custom WAVs and saved alert preferences remain private with the profile and survive restarts, character changes, and updates. New rolling sessions, character exit, and HUD shutdown clear old reminders rather than carrying them into another character.

[Read the Autoroller alert guide](docs/AUTOROLLER.md#completion-sounds-and-reminders) or the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.96).

## Previous changes — v0.3.95

- Fixed a Windows color-settings save failure that prevented category buttons and text styles from saving.
- Skill results no longer inherit an unintended red background or other formatting from previous highlighted output.
- Turning **SKILL ROW COLORS** off keeps the aligned table in plain gray on the normal main-display background.
- Saved skill color choices survive restarts and updates; intentional custom background highlights remain supported.
- Added clearer [plain gray skill instructions](docs/COLOR_HIGHLIGHTING.md#prefer-plain-gray-skill-text) without weakening file-safety checks.

[Read the release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.95).

## Previous changes — v0.3.94

- Switch between **Equipped** and **Carried** tabs in Inventory. Both lists stay saved; switching tabs sends no extra game command.
- Capture current unnumbered inventory output and locations such as **legs (pants)** and **torso (shirt)** without dropping those items.
- Keep gold, silver, and carry totals available for either tab, with scrollbars and readable rows in smaller windows.
- Show **Water: Dehydrated** as a red warning instead of incorrectly reporting Ok.
- Expand rune rows for long names such as **Translocation**, keeping the full weave count reachable with horizontal scrolling.
- Keep inventory tab buttons beneath open Options and settings windows during refreshes.

[Read the release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.94).

## Feature overview

### Combined Skills / Runes sidebar

**Combat** sits on the left between your character details and room information. Use **OPTIONS → MOVEMENT & ROUTES → MOVEMENT BUTTONS** to show the compass and four GO buttons. They start off and have no effect on keypad bindings.

The right sidebar splits evenly between **Inventory** and a shared **Skills / Runes / Spells / Tactical** card. **OPTIONS → SKILL DISPLAY → COMBINED SKILLS / RUNES** lets you give Skills a separate card. Smaller panes can use compact tabs. See [the sidebar guide](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar).

Use `info magick` for rune weaves and `info runespells` for prepared spells, shortcuts and cast counts. Switching tabs sends no commands.

### Quick commands

Under **OPTIONS → Skills & Runes**, each [quick command](docs/COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts) has its own switch, **ON** by default.

The HUD learns a rune’s maximum after a successful `shop implant <rune>` or a renewal through `shop renew <rune>`, `shoprenew` or `shoprenewall`. When the HUD matches a success reply to your request, it checks `info magick` once after the batch. It saves each maximum by profile, character, class and rune, even with **Character History** off. There is no default cap. Wait for the updated count before casting.

`shoprenewmissing` requests fresh `info magick` and queues only runes below their learned maximum, one per second. It skips runes with unknown limits. Use `shoprenewstop` to cancel.

`trainall` trains known skills with zero uses left and skips **Brawling** and **Dodging**. The lowest level trains first by default. With DGCore TrainAll installed, `trainall order` switches the priority for the next run. Ties go to the lower skill ID, regardless of pins or display order.

### Comparing results

- Open **Character Insights → Combat** to compare weapon accuracy, observed fatigue changes and measured damage. In **Hunting → Compare locations**, rank saved hunts by kills or net silver per hour.
- Use `rr insights` to estimate how many rolls might meet your targets together. The estimate excludes stops caused solely by a high total.
- `trainall` reports how many requests succeeded, were refused or went unanswered.

### Inventory and repairs

**Damaged** lists damaged and broken gear from the latest inventory. **Repair** shows pickup times in your local time zone with the shop and room number. A confirmed pickup clears one matching ready item at that shop. If a reminder is missing, use `shop claim` at the original shop. DGHUD saves the remaining wait the shop reports. [How to track a repair](docs/HUD_SCREEN_AND_CHARACTER_DATA.md#damaged-and-repair)

### Quiet character refresh

After login or **Refresh Character Data**, look for a green `[DGHUD] Refresh completed.` in the main display. DGHUD checks all eleven replies before confirming. A red message identifies a failed command, missing data or a timeout. Run `dghud refresh` to retry.

**Resting** pauses automatic checks, including tactical and delay checks. They resume when you see `You stir from your rest.` If a check is overdue, only one refresh runs. You can still type commands yourself.

Background checks skip these notices. DGHUD hides extra `>` prompts it can match to its own reports, including room and health prompts between automatic replies. After a full background refresh with ten matching health prompts, the HUD can also hide one identical final prompt. Changed vitals, typed commands and the final health prompt after login or manual refresh stay visible. If you act during an automatic refresh, DGHUD continues to hide standalone `>` prompts from newly recognized background reports. It leaves your action results and health prompts visible. Your typed TAC and rune replies stay visible. When a prompt cannot be matched safely to a background report, it stays visible.

Open **Options → Refresh Settings** to choose how this profile checks character data. The window has three tabs. Your choices save immediately.

- **Schedule** sets the interval to 15, 30, 60, 120 or 240 seconds. The default is 60 seconds. **OFF** in this row stops timed checks, event checks and automatic retries. **Smart refresh** can reuse recent results and check changes early. Switching off Smart refresh alone leaves the timer running.
- **Reports** lets you skip individual scheduled checks, including **Tactical**. A full refresh still requests all eleven reports.
- **History** shows the last 20 checks. If TAC is missing, check whether your location changed, your own command took priority or the rank list was incomplete.

**Seeing extra lines or prompts?** Click **Turn all off** on any tab. When you see **Manual only**, the timer, Smart refresh and login checks are off. A reply already in progress can finish. Login checks include the refresh on profile reload and the visible `who all` on character entry. You can still type `tac`, `dghud refresh` or any other command. To resume, choose an interval and turn **Login** on. Enable **Smart refresh** if you want it.

**Report stray output to Wizzy.** Send the full session log privately, along with the approximate time, HUD version and what you were doing. Remove passwords, account details and private conversations first. The HUD does not send your log automatically.

Background checks wait briefly during movement and combat. If you just requested a report, DGHUD skips that report for the current interval. Missed checks never stack up. Commands you type keep their visible replies. If two requests overlap and the HUD cannot tell which reply is yours, you may see both.

Run `dghud refresh` or choose **Options → Refresh Character Data** to refresh now. The full group runs in this order.

```text
SKILLS
TAC
STATUS
INVENTORY
DELAY
INFO
INFO RELIGION
INFO RUNESPELLS
INFO LANGUAGES
TIME
INFO MAGICK
```

At login only, DGHUD runs `WHO ALL` once after the group and shows the roster. The HUD syncs the game clock automatically. Type `time` to see the full reply.

If another read or automation would conflict, DGHUD skips that timed check. Missed checks never stack up.

Only recognized refresh replies are hidden. Unrecognized or interleaved output stays visible. Commands you type and their results stay visible too, including `skill`, `skills`, `stat` and `status`.

### Other features

The header shows your computer’s local time and the Dragons Gate clock. Between `time` readings, game time advances locally at 2× speed by default. The header shows **Day** from 6:00 AM through 7:59 PM and **Night** otherwise.

The [Options guide](docs/OPTIONS_AND_DISPLAY.md#finding-a-setting) lists each settings window. Open **Display & Input** for text size, wrap, alignment and the Mudlet starter panel. **HUD Updates** controls automatic updates, which start off. Mudlet's optional starter dock (its extra map/chat/vitals panel) is hidden by default when the HUD first encounters it; turn **MUDLET UI** on if you want that dock, and Mudlet remembers your choice across sessions and HUD updates. This does not hide game text or the command line. Automatic main-window wrapping is on by default; turn it off to keep full manual control of Mudlet's profile wrap preference. `HUD TEXT` cycles through Small, Normal, and Large for the side cards without changing the main game-console font. Each section opens its own responsive settings box, so the top menu stays short and every related change can be made in one place. Every highlight is on by default and can be toggled independently in Color Settings: room titles, exits/directions, currency, travel objects, attacks aimed at you, damage received, danger/movement blocks, recovery, ongoing costs, spell threats, and discoveries/loot. Normal room prose and chat remain unchanged. Preferences survive HUD reloads and updates without changing personal Mudlet triggers or colors.

**OPTIONS → Keybindings** enables customizable HUD-owned number-pad controls. The standard layout uses 7/8/9/4/6/1/2/3 for compass movement, 5 for `look`, `+` for `up`, and `-` for `down`; 0, decimal, multiply, divide, and keypad Enter are available but unassigned. On Windows, keep Num Lock on; on macOS, use the actual numeric keypad normally. The feature starts off, leaves the full set inactive if a requested key conflicts with an existing Mudlet key, never deletes personal keys, and preserves choices through updates.

The HUD tracks posture from confirmed game output using the mutually exclusive global variables `standing` and `sitting`. Both begin unknown. Standing messages set `standing=true`; seated, lying, fallen, fainted, and passed-out messages set `sitting=true`. Merely being off balance, knocked back, seeing `You fall...`, or being told to stand does not change posture. The separate `unconscious` variable follows confirmed loss and recovery of consciousness. Matching is substring-safe so command echo and optional social wording do not prevent updates.

The built-in [Dragons Gate autoroller](docs/AUTOROLLER.md#current-characteristics-and-score) scores all 11 characteristics (STR, INT, WIS, DEX, AGI, CON, CHA, WIL, PRE, PER and LUK) across both rows in **Roll in place** and all 11 pool values in **Roll and arrange**. With the scoring fix, Great remains 7, Excel/Excellent scores 8 and Super/Superb scores 9. The theoretical maximum is **99** (11 × 9).

For example, if the other ten stats total 38, Great DEX gives **45**, Excel DEX gives **46** and Superb DEX gives **47**. Characteristic minimums accept 1–9 or `off`. Your saved thresholds stay unchanged.

Rejected sets use only the fixed safe command `reroll`. For a qualifying arranged pool, choose **Let Me Place**, **Game Auto**, or **My Minimums + Auto** in Options → Autoroller. Manual mode verifies that enabled per-stat minimums can be placed. Game Auto uses the total and optional pool counts. The `greats` count includes Great or better (7–9), and `goodplus` includes Good or better (6–9). A value of 7 or higher counts toward both. Minimums mode places the configured raw pool labels first and lets Dragon's Gate auto-fill all remaining values; racial or profession modifiers may change the final displayed ranks. Every placement is confirmed by its acknowledgment, reduced pool, and next exact prompt before another command is sent. DGHUD never sends `done`; final acceptance always remains with the player. A qualifying result stays held through `reset` or legacy `clear` display redraws until the player explicitly rerolls or enters a new Step 7 session. The old body-selection flow remains compatible.

Initial settings remain target 53, hard stop 62, 0.1-second rerolls, minimum rank 5 for every characteristic, and session plus master logs under the profile's `DGHUDData/og_dg_roller` directory. Options → Autoroller provides a responsive settings form, and Save persists values changed to `off` without editing scripts. Typed commands remain available: `rr start|stop|stats|last|reset|help`; adjust settings with `rr set total 60`, `rr set hard 70`, `rr set max 10000`, `rr set delay .5`, `rr set greats 2`, `rr set goodplus 6`, `rr set arrange manual|auto|minimums`, or `rr set STR 5`. A hard stop intentionally overrides normal pool filters and per-characteristic minimums.

```text
dghud colors
dghud colors room off
dghud colors exits on
dghud colors currency toggle
dghud colors damage toggle
dghud colors spell off
```

Open **OPTIONS → Color Settings → TEXT STYLES** to choose any output highlight, including exit labels, directions, shops/travel objects, each race/class, currency, and version notices. Choose text and optional background colors, bold/underline, or disable that individual style. **SAVE** applies the change to future output; **RESET** restores that style's defaults. Category toggles are on the **CATEGORIES** tab. These choices are saved per Mudlet profile and survive restarts and updates. Unrelated personal triggers remain untouched.

Integrations can read `DGHUD.colors.getStyle("direction")` and save a validated override with `DGHUD.colors.setStyle("direction", {foreground="#74A9FF"})`. Use `DGHUD.colors.setEnabled(false)` for the master toggle; these APIs save the preference before changing the active display and return an error if saving fails.

Run `dghud help` to open the scrollable, color-coded command guide. Everyday commands are green, descriptions are neutral, and potentially destructive package/map cleanup commands are red. The guide closes with its `× CLOSE` button and remains open and properly bounded during window resizing.

`dghud text small`, `dghud text normal`, and `dghud text large` provide the same persistent side-panel sizing as the OPTIONS control, while `dghud text status` reports the current choice.

The HUD requests `info magick` for elemental weaves. Manually entered `info mag` and `info magic` still work. All elemental runes are retained and sorted by lowest remaining weaves first. In the combined layout, view them on the **Runes** tab below Inventory; turning **COMBINED SKILLS / RUNES OFF** restores the separate Runes card above Skills. List height adapts to available space, with the existing shared compact tabs used only when needed. Trigger scripts can still read `DGHUD.runes.items`, `DGHUD.runes.by_name["force"].remaining`, `DGHUD.runes.remaining.force`, `DGHUD.runes.get("force")`, or `DGHUD.runes.getRemaining("force")`.

## Skills and combat updates

**OPTIONS → Skills & Runes → SKILL FILTERS** defaults **ON**, keeping the HUD's name and group filters. Set it **OFF** and click **Save** to use native staff commands such as `skill Rath`. Every argument form, including `all`, `weapons`, `combat`, `utility`, and `train`, then goes to the game unchanged exactly once, preserving casing and spacing. DGHUD queues no local filter and applies no skill-loading or display-availability check to these commands. Bare `skill` still refreshes the sidebar and follows the separate **MAIN SKILLS** formatting choice.

With **SKILL FILTERS ON**, use `skill` or `skill all` to show every possessed skill. Add a case-insensitive name prefix to narrow only the main output: `skill claw` or `skill clawing` shows Clawing; `skill bite` shows Biting; `skill c` shows all names beginning with C; `skill id` shows Identify skills; `skill ste` shows Stealth. Full names and shortened display names are supported. Each request refreshes the complete saved Skills list, so filtering does not remove anything from the right sidebar. A no-match result says so clearly. Prefix filtering also works with MAIN SKILLS formatting off.

Use `skill weapons` for a grouped list of your Sharp, Blunt, Piercing, Thrown, and Missile Weapons, plus Biting, Clawing, Breath Weapon, Webbing, and Stinging. It shows only skills your character actually has, using your usual sorting and colors. The sidebar still receives the complete skill list. Legacy Pole Weapons, Throw Weapons, and Shield Parry names and filters remain supported with the same skill IDs.

The group filters are:

- `skill combat` — all possessed combat rows, including ready-to-train zero-use rows; green for zero uses, otherwise blue by default.
- `skill utility` — all possessed utility rows, including ready-to-train zero-use rows; green for zero uses, otherwise yellow by default.
- `skill train` — all zero-use rows (green by default), from either category. Display only; sends no game training command.

These groups ignore case. Combat and utility membership uses skill category regardless of remaining uses; train membership uses zero remaining uses. Customizing or disabling colors does not change membership. Other arguments remain literal name prefixes, and `skill weapons` still includes matching zero-use skills. Every filter affects only one main-display response and keeps the full sidebar list. With **MAIN SKILLS** formatting off, all filters still narrow the raw game output while preserving its row format and order.

**OPTIONS → Skills & Runes** includes **MAIN SKILLS** formatting (on by default) and separate sort rules for **Main Display** and **Right Sidebar**. Pick up to three fields from **Level**, **Uses**, **Name**, **Number**, **Ready to train** and **Category**. Set the direction for each. Both views default to highest level first, then fewest uses.

**Save** applies the filtering, formatting, and sorting draft together; **Cancel** or dismissing the panel discards it. **Reset to Defaults** restores filters ON in the draft and requires Save. A failed Save leaves active settings unchanged. Saving filters OFF cancels pending local filters, and other display changes preserve the saved choice.

Saving sidebar ordering immediately reorders existing rows. Main ordering changes apply to the next complete `skill` output, leaving previously printed tables as they are. Choices are saved for the whole profile and survive character changes, reloads, restarts, and updates. See [Skills & Runes](docs/OPTIONS_AND_DISPLAY.md#skill-settings).

Formatted output uses aligned **Number / Skill / LVL / USES** columns. The catalog number is the fixed training ID, not a display rank. Category and Ready to train sorting keep every captured skill visible. Completed blank-ended tables update on the next UI tick without waiting for a later prompt or sending an extra Enter.

Skill rows with **0 uses remaining are green**, combat skills are **blue**, and utility skills are **yellow**. Zero uses takes priority over the skill category. Customize or disable these colors under **OPTIONS → COLOR SETTINGS → TEXT STYLES → Skills**, or use the **SKILL ROW COLORS** category switch. The right-hand Skills panel keeps its existing appearance.

Printed roundtime penalties accumulate instead of replacing one another, including double attacks and fumbles. Text and GMCP are reconciled within a 0.5-second window to reduce duplicate counting. Without game-provided delay event IDs, perfectly identifying each delay is not possible.

Each character refresh includes `delay`. After a burst of printed delays, the HUD can also send a separate, throttled check to correct the countdown. It hides only an isolated reply known to belong to that check. Manual `delay` replies also correct the countdown and stay visible. Overlapping or uncertain replies stay visible too. Extra checks pause during character refreshes, autorolling and updates, and after a failure or timeout. Stale unchanged snapshots do not restart the countdown, and character exits/disconnects clear it. STAT combat fields and confirmed attack-strategy messages update immediately, including **Frenzied**, even if another command interrupts STAT.

## Autoroller alerts and session highs

**Autoroller completion alerts:** Open **OPTIONS → Autoroller** and scroll to **ALERTS** in the same window; it is not a separate tab. Choose Three-Tone, Chime, Alarm, Horn, or a personal WAV; preview it, set volume from 1–100, and click **SAVE**. Defaults are sound ON, Three-Tone, volume 75, and repeat OFF. Optional reminders repeat about every ten seconds, wait for longer sounds between plays, and stop after five minutes. The persistent target-hit notice leaves acceptance manual, and mute is respected. WAVs must be normal PCM or IEEE-float, at most 10 MiB and 60 seconds. Sound files and choices stay private with the profile and survive updates; shutdown and character exit clear old alerts. See [completion sounds and reminders](docs/AUTOROLLER.md#completion-sounds-and-reminders).

**Autoroller session breakdown:** Options → Autoroller shows a live **SESSION BEST** table comparing each characteristic's target with its highest observed rank. Unreached minimums are highlighted, with a reminder every 100 named-stat rolls. These are observations, not proven race/class caps; minimums never change automatically. Use the SESSION BEST button or `rr stats` for a console copy. Arranged pools are tracked separately and never attributed to named stats.

## Local build and install

### One-time safe upgrade from 0.3.15 or older

Older HUD releases stored personal HUD files inside Mudlet's replaceable package directory. Before using `dghud update` from one of those releases, install the independent bridge once:

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/latest/download/DGHUDMigration.mpackage")
```

The bridge copies and byte-verifies personal chat history, settings, map collections, exports, and diagnostics into `DGHUDData`, preserves differing files as conflict copies, and then starts the normal update. The bridge itself never deletes source data, and it blocks package removal if the final sync fails. Releases 0.3.16 and newer already write mutable data outside the replaceable package and can continue to use `dghud update` normally.

```bash
python3 scripts/build.py --owner wizzydizzy-ctrl --repository dragons-gate-player-hud
```

For a local development build, in the Dragons Gate Mudlet profile command line replace the path and run:

```lua
lua installPackage("/absolute/path/to/dragons-gate-player-hud/dist/DragonsGateHUD.mpackage")
```

For a fresh installation with no existing HUD, install the current release directly with:

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/latest/download/DragonsGateHUD.mpackage")
```

This executes code from that release inside the current Mudlet profile. Use the official download URL above, and install packages only from sources you trust.

## Publishing

Maintainers: the release tag must match `src/defaults.lua` exactly (for example, `v0.3.93` for runtime `0.3.93`). Build and test the matching source before pushing a new tag to the configured repository. Documentation-only changes do not require a version bump or a release tag. GitHub Actions tests and attaches `DragonsGateHUD.mpackage`, `DGHUDRecovery.mpackage`, `DGHUDMigration.mpackage`, and `manifest.json` to the release. Release actions are pinned to immutable commits, use minimum scoped permissions, and publish GitHub OIDC-backed build-provenance attestations for every artifact. Verify downloads with `gh attestation verify DragonsGateHUD.mpackage --repo wizzydizzy-ctrl/dragons-gate-player-hud` and `gh attestation verify DGHUDMigration.mpackage --repo wizzydizzy-ctrl/dragons-gate-player-hud`.

The HUD owns only the package named `DragonsGateHUD`, runtime IDs it creates, and files under the profile's `DGHUDData` directory. It does not alter unrelated profile triggers, aliases, scripts, timers, keys, packages, modules, maps, or settings.

## Persistent top chatbox

By default, the top chatbox copies recognized messages and leaves them in the main window. Use **OPTIONS → Chat Settings → Hide From Main Window** to hide selected categories there. Its history belongs to the Mudlet profile, so changing characters never swaps or clears it. Package upgrades carry history, active filter, and reading position into the replacement HUD. Its recognized source categories are `ROOM`, `OWN`, `WHISPER`, `MENTAL`, `DRAGON`, `PSYCIAN`, `SECIAN`, `STAFF`, `COMBAT`, and `WORLD`. MENTAL combines ESP, contact thoughts, and generic mental links; named Dragon, Psycian, and Secian links retain their separate sources. PRIVATE shows whispers, one-to-one incoming contacts, and outgoing named CONTACT requests. LINK combines mental/ESP, room/global contact broadcasts, and named racial links; direct conversations are not duplicated there. ROOM includes nearby and outgoing speech, including addressed forms such as `Eilan asks Atrax, "..."` and `You ask Atrax, "..."`. STAFF includes GUIDE/GM messages, staff voice/sends output, assistance notices, and referrals. Older saved messages display under the correct tabs without rewriting their original records; old ESP/CONTACT filter and capture API names remain compatible.

The `WORLD` tab captures character arrivals and departures, such as `** Obatalla Ogoun just arrived in the world.` and `** Obatalla Ogoun has left the world.`. It also recognizes unexpected departures. Arrivals are green and departures are red in both WORLD chat and the main display; customize them under **OPTIONS → Color Settings → Text Styles → World arrivals / World departures**. Turn on **Hide From Main Window → WORLD** to see these notices in chat only. To keep them in the WORLD tab alone, also turn off **Show in ALL → WORLD**. Its own history remains saved, and WORLD sound alerts start off.

Use **OPTIONS → Chat Settings → Show Chatbox** to hide or show the entire chatbox. Hiding it expands the main display; chat capture and saved history continue. The profile remembers this choice across character changes, restarts, and updates.

Use **OPTIONS → Chat Settings → Show in ALL** to choose which sources are included in the combined `ALL` tab. All sources are shown there by default except `COMBAT`. These choices are saved across restarts and updates. A source that is hidden from `ALL` is still captured and remains available in its own tab; no history is deleted.

The default chat settings are:

```lua
chat = {
  enabled = true,
  visible = true,
  height_percent = 0.21,
  target_height = 240,
  min_height = 160,
  max_height = 320,
  visible_limit = 1000,
  dedupe_seconds = 3,
  timestamps = true,
}
```

User overrides merge into these defaults, including nested `chat` overrides, without discarding unknown personal settings. Prefer **OPTIONS → CHAT SETTINGS** for everyday changes. Advanced users can set an override in a Mudlet Lua script, then reload:

```lua
DGHUD.user_settings.chat = DGHUD.user_settings.chat or {}
DGHUD.user_settings.chat.height_percent = 0.25
DGHUD.user_settings.chat.timestamps = false
DGHUD.reload()
```

Setting `chat.enabled = false` disables the HUD-owned chat capture runtime. `visible_limit` bounds only memory: the disk log is never pruned by the HUD. Adjacent duplicate entries with matching category, speaker, target, and message are accepted only once within `dedupe_seconds`; later or non-adjacent repeats remain in the log.

### Custom capture triggers

Personal triggers remain yours. The HUD never creates, edits, or deletes them. A personal trigger can add a filterable custom category through the stable API:

```lua
DGHUD.chat.capture("QUEST", line)
```

Or send a message directly when the trigger already extracts the text:

```lua
DGHUD.chat.capture("EVENTS", "The invasion has started.")
```

Valid new categories automatically become available as filters. Calls made while the HUD is replacing itself during reload/update fail safely and do not send game commands or modify unrelated runtime.

### Storage, privacy, and diagnostics

Captured entries are append-only JSON Lines stored permanently under the active Mudlet profile data directory:

```text
<Mudlet home>/DGHUDData/chat/profile/YYYY-MM-DD.jsonl
```

The HUD keeps up to 1,000 recent entries per message source, so a busy COMBAT channel cannot erase ROOM, STAFF, or private conversations. Your own speech shares the ROOM allowance; custom categories share a separate bounded allowance. Each displayed tab shows up to 1,000 matching entries, with ALL choices applied before that display limit. Older dated logs remain intact. Profile-wide loading also reads prior character-named chat directories, combines entries chronologically, and removes exact duplicates in memory; future entries are written to `chat/profile`. Reloading, updating, rolling back, or uninstalling the HUD does not delete these files. Use the confirmed saved-history clear action only when you want to permanently remove them.

Private communications such as whispers, MENTAL (ESP/contact), Dragon, Psycian, and Secian traffic are saved locally in these plain JSONL files. Anyone with access to your Mudlet profile, computer account, backups, or copied profile data may be able to read them. The HUD does not transmit chat logs, but you should treat the directory as sensitive local data.

Run `dghud chatstatus` to print the active filter, the current visible-entry count, the `profile` storage key, and the most recent storage error (`none` when no storage error has occurred in the running chat session).

Options → Support → Feedback & Requests opens an in-game form for anonymous feedback or feature requests. Support also provides one-click submission of the latest privacy-safe debug report. Neither action opens a browser or requires a GitHub account. The player chooses the feedback type, enters a short summary and detailed description, and receives a reference after submission. The form warns players not to include passwords or private account information; submissions are rate-limited and published to the DGHUD GitHub project for review.

The community map library also stays inside the HUD. `dghud map library` opens the same built-in browser as Map Settings → Map Library, map sharing uses anonymous review submission, and `dghud map debug` sends its privacy-safe mapper diagnostic directly. Local backup and diagnostic-folder commands remain local and never upload automatically.

## Embedded automapper

The native Mudlet map is embedded in the lower-left HUD above any enabled movement buttons. While the mapper is enabled, each valid `gmcp.Room.Info.num` is the canonical Dragons Gate room ID. Revisiting that GMCP number refreshes safe descriptive data on the same native room; it never creates a duplicate or relocates its saved area, partition, or coordinates. Walking through the twelve standard directions (`n`, `ne`, `e`, `se`, `s`, `sw`, `w`, `nw`, `up`, `down`, `in`, and `out`) discovers rooms, creates advertised exit stubs, and confirms links only after the destination room arrives through GMCP. Teleports do not invent links.

Rapidly entered directions are retained in order until each corresponding GMCP room update arrives. A failed direction removes only that queued step, so fast sequences such as `north`, `north`, `west` do not lose their origin or create accidental isolated areas.

Confirmed compass exits keep their literal visual direction. If a newly discovered west, southwest, or other directional room would occupy an existing square, the mapper expands the DGHUD-owned grid outward and reserves the exact destination square instead of placing the new room at an unrelated nearest opening. Cardinal expansion inserts a row or column; diagonal expansion shifts both outward axes. Coordinate changes are ownership-checked and rolled back together if Mudlet rejects a move. Room IDs and saved exits never change.

By default, a confirmed special-travel command keeps a newly discovered destination on the current map and places it in a sensible free space beside the room you left. Separate destination-rooted submaps such as `special:900` are opt-in for each travel type under Map Settings; directional exploration remains in that partition even if Dragons Gate changes its area label. The built-in classifier accepts `go gate`, `go door`, `go portal`, `go arch`, `go path`, and conservative traversal verbs including `enter`, `leave`, `climb`, `crawl`, `cross`, `board`, and `disembark`. Normal gameplay commands cannot create phantom special exits. If the destination GMCP number is already canonical, the mapper preserves that room's saved partition and coordinates and records only the observed one-way special edge from the current origin. A command is confirmed only when a different canonical GMCP room arrives within twelve seconds. A later command replaces the candidate, and expiry, wrong direction, disconnect, reload, shutdown, or mapper disablement clears it. The mapper records only the normalized observed one-way command. It does not invent a reverse special connection; the return edge appears only after its own command and destination are observed. An untracked room change within the same GMCP area remains in the current partition without inventing an exit; only an untracked cross-area jump starts an isolated destination-rooted map.

The default mapper settings are:

```lua
mapper = {
  enabled = true,
  walk_timeout = 12,
  minimum_height = 90,
  schema = 1,
  special_timeout = 12,
  zoom_step = 2.5,
  zoom_min = 3.0,
  zoom_max = 60.0,
}
```

Nested user overrides and unknown future settings are preserved during merge and migration. Set `DGHUD.user_settings.mapper.enabled = false` and run `DGHUD.reload()` to disable discovery and walking. `walk_timeout` controls how many seconds a sent movement command waits for its expected room update. `minimum_height` sets the visible mapper floor when the window can accommodate it; wide layouts retain a 140-pixel responsive floor, while medium layouts default to 90 pixels. If the configured floor cannot fit without overlapping essential HUD content, the mapper hides cleanly.

Click a known destination in the embedded map or use:

```text
walkto 176
walkstop
mapcenter
dghud mapstatus
```

Walking sends exactly one command at a time and waits for the expected GMCP room number. Standard directions are normalized; a non-direction route step is sent only when its exact origin, destination, and command match a confirmed HUD-owned special exit. This allows `walkto` and owned native-map clicks to cross safe mixed directional/special routes without trusting an unobserved portal, door, gate, arch, or other command. After arrival, nonzero tracked roundtime pauses the route. It can resume when the local countdown expires, without waiting for a fresh zero Vitals packet; changed GMCP snapshots also correct the countdown. The per-step movement timeout is canceled while paused because no command is in flight; a fresh timeout starts only when the next command is sent. Wrong directions, unexpected rooms, manual movement, disconnection, timeout, and shutdown stop the route.

The HUD's optional **OPTIONS → Keybindings** panel can create temporary, HUD-owned number-pad controls. It starts off, never replaces personal Mudlet keys, and removes only the temporary keys it created. On macOS, use the numeric keypad normally; on Windows, keep Num Lock on.

Use **−**, **Center** and **+** to adjust the embedded map. **Change Map** (⇄) switches collections. **Large Map** (↗) opens a searchable view. **Map Settings** includes naming, mapping and cleanup controls.

The HUD tags only its own rooms and areas with `dghud.owner=DragonsGateHUD`. It refuses to rewrite an existing unowned room or area and never deletes personal map data. Successfully owned map data is eligible for deletion only through the explicit, confirmed cleanup controls described below; failed creations may also be rolled back transactionally. Discovered canonical rooms, partitions, observed exits, coordinates, and native per-area zoom otherwise remain when the HUD reloads, updates, or is uninstalled. `dghud mapstatus` reports only whether mapping is enabled, the current room, the number of rooms managed during the HUD session, an active walking destination, the latest mapper status, and the latest actual mapper error. Routine stops such as `walkstop`, manual movement, route replacement, and shutdown update the status but do not overwrite the last error. It does not dump room names, routes, personal map records, or unrelated data.

### Safe map cleanup

Cleanup previews prefer secure token entropy from `/dev/urandom`. On hosts without that device, DGHUD uses a bounded local confirmation token; ownership, membership, inbound exits, movement state, and the complete preview are still re-read before any mutation. Tokens expire after 30 seconds, are one-use, and never weaken the rule that personal or unowned map content is excluded.

To repair incorrectly generated HUD map content, run `walkstop` first. Move out of a room before deleting only that room. The current map command intentionally includes and then recreates your current room from live GMCP. Preview exactly one scope:

```text
dghud map delete room 176
dghud map clear submap 900
dghud map clear area Dragons Gate - Training Grounds
dghud map clear current
dghud map clear all
```

Map Settings provides the same `clear all` operation. Its first click previews every DGHUD-owned area and room and changes the action to `CLICK AGAIN TO CLEAR ALL`; click it again within 30 seconds to delete that exact revalidated set. The current room is then recreated immediately from live GMCP so mapping starts fresh. Unowned and personal Mudlet map content is never included.

Inspect the resolved area and every exact room ID in the preview. If anything is unexpected, run `dghud map cancel`. Otherwise, confirm with the printed one-use command within 30 seconds:

```text
dghud map confirm <token>
```

The HUD refuses cleanup when ownership, map membership, inbound personal exits, or movement state is unsafe or has changed since preview. There is no force option. After successful cleanup, revisit the deleted canonical rooms to let normal GMCP exploration map them again. If deletion stops partway, keep the exact deleted, failed, and untouched IDs from the result, move to a safe room, and create a fresh preview before retrying.

Updating with `dghud update` replaces only the `DragonsGateHUD` package code. It preserves native map records, chat logs, user settings, and unrelated Mudlet scripts, aliases, triggers, packages, and map content.

The separate `DGHUDRecovery` companion package owns `dghud recover`. It survives replacement or removal of the main HUD and can download and reinstall a clean current release while preserving profile data and the automatic-update preference.

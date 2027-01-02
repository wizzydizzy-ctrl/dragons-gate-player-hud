# Complete DGHUD Guide

This guide covers DGHUD **v0.4.82** including the [quiet character refresh](#what-happens-after-character-login). Older screenshots and messages may use different labels.

DGHUD is a Mudlet HUD for Dragons Gate. It organizes important character information, communication, navigation, and utility tools around the normal game display. It does not replace Dragons Gate commands, and it does not require you to edit Lua scripts for ordinary use.

This page is the main guide. Use the links below to open a detailed guide for each part of the HUD.

## Start here

If DGHUD is not installed yet, follow [Installation and First Start](INSTALLATION_AND_FIRST_START.md).

If DGHUD is already installed, the three most useful commands are:

```text
dghud help
dghud refresh
dghud check
```

- `dghud help` opens the built-in command guide.
- `dghud refresh` runs a [quiet character refresh](#what-happens-after-character-login) without reinstalling anything.
- `dghud check` checks whether a newer release exists without installing it.

To install a newer release, run `dghud update`. If it reports that you are already current, nothing is reinstalled. Use `dghud refresh` for stale character information instead.

## What's new in v0.4.82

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

[Read the autoroller guide](AUTOROLLER.md)

## v0.4.71 — New Options windows and quieter hidden refreshes

- **Options is easier to navigate.** Open **Display & Input** for text size, line wrapping, input alignment, visibility and the Mudlet starter panel. **Skill Display**, **Movement & Routes** and **HUD Updates** each have their own settings window.
- **List Order & Pins** opens in a centered window. You can scroll through skills, runes and spells while keeping Back and Close within reach.
- **Skills & Runes** keeps Save and Cancel visible while you scroll. Chat Settings, Keybindings and the Autoroller have a new close button in the top corner.
- **Quieter refreshes while hidden.** If TAC returns just a prompt, the HUD can hide that extra prompt and wait for the next scheduled check. Typing `tac` yourself still shows the reply.
- **Less work when opening Options.** The menu and color controls now redraw separately. Your saved settings carry over.

[Find a setting](OPTIONS_AND_DISPLAY.md#finding-a-setting)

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

[Reset and restore a map](AUTOMAPPER_AND_MAP_LIBRARY.md#reset-to-world-map)

## v0.4.61 — Travel preferences and walk recovery

- **Map Settings → Travel** gives each character a choice of Standard, Shortest, Fastest or Avoid swimming. Previews estimate travel and swimming time. The map learns new deep-water locations and warns about low fatigue.
- **Autowalk** can try one detour after a confirmed obstruction or unexpected arrival. Use **Resume walk** after a creature blocks you.
- **Travel shortcuts** let you set home, return to your previous starting point, visit multiple rooms, find services, flag dangerous rooms and revisit recent destinations.
- **Trip history** shows the last ten routes with average and best times. Travel also tracks walking, swimming and map coverage.
- **Refresh Settings** shows the last successful refresh and gives more detail when TAC or INFO MAGICK is incomplete.
- **Equipment** uses **RH**, **LH** and **BA** to leave more room for item names. Hover over the card to read the full names.

[Travel commands and settings](AUTOMAPPER_AND_MAP_LIBRARY.md#travel-settings-and-shortcuts)

## Swimming on the World Map

- **Aqua waves (≋)** mark 23 swimming rooms. Autowalk uses `swim` for compass moves out of these rooms. Search for `swim` or `aqua` on the Large Map to find them.
- **Autowalk in deep water** — If the game asks you to swim in an unmarked room, DGHUD retries the same direction once. For example, a blocked `sw` becomes `swim sw`. After you cross, the walk continues toward your original destination when the delay ends.

## Changes in v0.4.59

- **Rune renewals** now work for Dragons without a class. After a confirmed renewal and a fresh rune count, `shoprenewmissing` skips full runes and renews only those below their known maximum.
- **Map controls** — Double-click a room on either map or in the Large Map results to start walking. This accepts the displayed return or fall warning for that walk. A single click still previews the route.

## Changes in v0.4.58

- **Map Insights** ranks completed autowalk destinations. Each walk adds one to its final room. Intermediate rooms, manual movement, teleports and stops don't count.
- **Favorites** stay with your character through bundled World Map updates. DGHUD checks earlier saved World Maps for missing stars the first time it builds the new list. Personal maps and walk counts stay separate. To copy your old shared stars to the character you're playing, type `dghud map favorite import`. Old room visits stay out of the new rankings.

## Changes in v0.4.57

- Open **Options → Map Insights** or type `dghud map insights` to see your most visited rooms, visit counts and mapped steps from your current room. Click a room to preview it.
- Click **☆** in Insights or **Large Map** to pin a favorite. Matching favorites appear first in one continuous list. Double-click a room in the results to start walking.
- When a route has no confirmed way back, you can check **Remember** before choosing **Walk anyway?**. This applies only to that exact route. The HUD never saves permission to cross a marked fall.
- **Map Settings** now groups everyday controls under **Map**, editing and cleanup under **Tools**, and visit history under **Insights**.

## Changes in v0.4.56

- The **Practice** panel stays above chat tabs when they redraw. Close it with the larger **×** or type `dghud practice close`. Your pinned skills and practice timer stay intact.
- **Repair** clears stale reminders when `shop claim` confirms this character has nothing at that shop. Other shops, characters and past repair fees stay intact.

## Changes in v0.4.55

- **Equipment** now shows **RH** (right hand), **LH** (left hand) and **BA** (body armor). Empty slots show **None**. Hover over the card to read long names.
- The HUD checks a newly equipped light once and counts down its remaining minutes. Changing or removing the light clears its timer.
- The game clock shows **Day** from 6:00 AM through 7:59 PM and **Night** from 8:00 PM through 5:59 AM.

## Changes in v0.4.54

- Background refreshes now keep winged Dragon descriptions quiet even when the game wraps a line early or capitalizes **Stage**. Typing `info` still shows the full report. Standalone combat warnings stay visible.
- The name panel shows the stage for winged Dragons. Character details keep Elf race names together and separate profession titles from the race. Stat history recognizes winged Dragon biographies.

## Changes in v0.4.53

- **Combat** shows **Sitting** as soon as you trip while stepping back or fall down. It returns to **Standing** when the game confirms you stood up. In compact mode, check the HP bar for the same status.
- The HUD keeps the `sitting` and `standing` script variables in sync when another trigger clears both during a fall. A knockback by itself leaves your posture unchanged.

## Changes in v0.4.52

- Auto-walk can search for a hidden passage again after rapid movement and an intervening command such as `focus on`.
- At the overgrown path, the walker searches up to five times, waits for the search delay and continues toward your original destination when it finds the path.

## Changes in v0.4.51

- **Backpack** now refreshes during sustained combat. Repeated hits no longer keep the tab waiting.
- If you or a script inspect another bag before the HUD checks yours, DGHUD waits for the other reply to pass. Only its own check updates **Backpack** and its entries in **Damaged**.

## Changes in v0.4.50

- **Inventory → Backpack** shows the contents of your first backpack after login or a HUD inventory refresh if it is an open large leather backpack. DGHUD never opens a closed bag or searches a second bag.
- **Damaged** also shows damaged and broken gear inside the bag, marked **[Backpack]**. Identical items appear separately.
- Your own `look in backpack` and `look in 2 backpack` remain visible. Only DGHUD's own `look in backpack` updates the tabs.

## Changes in v0.4.49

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
- **Slips and falls** during a walk can knock you down. If you stay in the same room, DGHUD stands you up, waits for confirmation and retries the step up to three times. A drop into another room stops the walk. The mapper marks each reported drop with an orange dashed line and shows landing room numbers on hover. The walker never uses a fall as a shortcut. The mapper also recognizes more passages, including jumps, squeezes and swims through named exits.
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

- **Account Info** shows the exact local return time, including seconds and time zone. Watch the final minute count down in seconds. If the game denies entry and identifies the character, the HUD can restore or correct the deadline. If a new lockout follows an expired timer, the roster shows **Out until** with the new local time and clears the previous lesson details.
- **Training, repairs and character records** retry temporary save failures while your profile stays open, even at the character menu. Give a **Not saved yet** warning time to clear before closing Mudlet. A damaged or externally changed file stays protected.
- **Character History** reconnects to your current room when you switch saving back on. Fresh bank and shop reports work without leaving the room.
- **Mapper** switches now agree. Turning the mapper off closes the large map and stops walking. Starting with it off leaves native map information and room labels alone.
- **Preferences** can save on installations that load LuaFileSystem only as a module. Alerts and training pins can recover after temporary file access problems.

## Previous changes — v0.4.40

- [**Character History**](TROUBLESHOOTING.md#skill-rates-with-the-mapper-off) retries temporary file access failures at the next one-minute save, even with the mapper off. Keep the profile open and leave History on while it retries.
- If history loaded before the interruption, pending skill counts stay in memory until saving succeeds. If history could not load at login, earlier progress stays in the session totals only.
- **History paused** now gives a more specific reason, including when the HUD cannot check a backup or temporary file.

## Changes in v0.4.39

- **Character History** now loads its file tools independently of the mapper. Keep the map off and History on to save skill progress. If a save fails, the message gives a more specific next step.
- [**Character Insights → Combat**](HUD_SCREEN_AND_CHARACTER_DATA.md#combat-measurements) adds Psionics, Efficiency, Maintenance and Records. Review PSI costs and concentration failures, compare damage and healing per second of roundtime, and track repairs and personal bests.
- **Account Info → select a character → Tools → Sessions** shows up to 20 completed sessions per character. With History on, you can look back at skill use, kills, healing and net silver from recorded transactions.
- [**Options → Refresh Settings → Profile**](OPTIONS_AND_DISPLAY.md#refresh-settings) offers Normal, Practice, Hunting, Minimal and **Adaptive**. Adaptive prioritizes the reports you use during combat, training, shopping and exploration. When you are idle it checks less often. Your existing interval and disabled reports are preserved. Hover over a sidebar indicator to see when that report last updated, or click it to refresh just that report.
- **Map safety** adds confirmation for marked fall risks, an optional **Avoid Fall Risks** setting and warnings for repeatedly failed exits. After an unexpected move, the walk stops and keeps your destination for review.
- **Timed training** shows the local return time and how many skills were still waiting when the game interrupted `trainall`. Training stays paused until you choose to start again.

## Changes in v0.4.38

- [**Options → Account Info → Find**](OPTIONS_AND_DISPLAY.md#account-tools) searches dated records for equipped and carried items, bank boxes and repairs. Select a result to see the original record.
- **Timers** now includes training, death timeouts and repair pickups. Choose visual or sound alerts if you want a reminder while your profile is open.
- **Wealth** shows cash and teller readings separately. **Compare** puts two characters’ stats and skills side by side. If two branches serve the same box for one character, group them in **Banks** to show only the newest inspection in Find.
- Select a character and open **Tools** to set goals, compare gear, check listed prices against purchases and rank saved hunts by profit or survival. Saving shop listings starts off.
- Item searches are read-only. Each character keeps separate records. Route previews use only the character in play and never start a walk.

## Changes in v0.4.37

- [**Options → Account Info**](OPTIONS_AND_DISPLAY.md#account-info) opens a character browser. Choose a name, then use **Previous** and **Next** to compare characters on the same tab, even while they’re offline.
- Check the last reported room, coins, vitals, training and death timers, lifetime totals, skills, equipped and carried gear, repairs, spells and runes.
- **Banks** keeps each room’s balance, box inspection and subsequent transfers separate. Spur and Treehaven may share a box. Check the dates before relying on older readings. Rathan has its own record. Use `look in box` after opening a box from the teller.
- Details fill in as you play. **Character Insights → History** controls saving new readings. The HUD sends no extra commands for Account Info and saves no account usernames or passwords.

## Changes in v0.4.36

- **Options → Account Info** lists characters across accounts used in this Mudlet profile. It shows their names, race and class when known, plus local return times for training and death timeouts. The roster saves no account usernames or passwords.
- **Character Insights → Skills → Practice panel** puts pinned skills beside the game. Drag the header to move it. See level, uses left, pace, estimated time to train and time since reset. Click **Pinned** to show only ready skills or **Edit** to change pins.
- Both features use readings the HUD already receives. Neither sends extra game commands.

## Changes in v0.4.35

- **`trainall` now trains your lowest-level skills first.** When two skills are at the same level, the lower skill number goes first. Pins and display sorting won’t change the training order.
- Only skills with zero uses remaining qualify. Brawling and Dodging are still skipped. Use `trainallstop` to stop the queue.

## Changes in v0.4.34

- **Roundtime** now updates the countdown and combat details without redrawing the whole HUD every second.
- **Character Insights → Combat → Disarming** shows success by skill level, starting stance and opponent. Already unarmed targets and unconfirmed attempts stay separate from confirmed failures.
- **Tactical** shows how many practice targets are present, how close the nearest one is and how the count changed since the last report in that room. A stale reading is flagged when targets move or break.
- **Training Assistant** shows confirmed uses, skill results and observed fatigue loss and recovery since reset. Training estimates now work with the 120- and 240-second refresh intervals.
- **Options → Refresh Settings → Smart refresh** can reuse recent reports and check for skill or target changes when you are idle. It starts off. Login and manual refreshes still check all ten reports.

## Changes in v0.4.33

- Automatic **TAC** refreshes now keep long lists of practice targets and other creatures out of the main window. The TAC sidebar still shows how many are in each rank.
- Type `tac` to see the full list, even during an automatic refresh.

## Changes in v0.4.32

- **Character Insights → Combat → Shield blocks** shows how many incoming hits your shield or buckler blocked. Full and partial blocks count once each. Misses and fumbles stay out of the calculation.
- Compare **Shield Use levels and stances** side by side. See the number of hits behind each percentage and how the rate changes between levels. New saved practice runs also include the block rate.
- Tracking begins with new combat results. Run `skills` and `status` before practice to confirm your level and stance. Turn on **History** to keep results across sessions.
- Combat tracking now recognizes ghoul bile attacks, zombie grabs and ice blasts that could previously go uncounted.

## Changes in v0.4.31

- **Character Insights → Combat → Stances** compares hit rates, misses, damage dealt and taken, shield defenses and time spent in each stance.
- **Skills → Stances** shows uses and uses per hour for each skill. If you changed stance between readings, those uses appear under **Mixed / unknown**.
- **First Aid, Lay Hands and Turn Undead** show results by starting stance and skill level. Pick two levels to compare confirmed success rates. Lay Hands uses your Channeling level.
- **Combat** now breaks down armor protection, damage by body location, spell costs and Turn Undead outcomes by creature.
- **Hunting** adds skill uses and equipment condition changes to new saved hunts. Preview and copy a report to share it yourself.
- **Refresh Settings** shows the last 20 automatic checks and retries.
- **World Map** updates Rathan names, marks missing training and pawnshop locations and warns about known falls in the route preview. Existing maps stay selected. Choose **Options → Change Map → Use World Map** for a fresh editable copy.

## Changes in v0.4.30

- **Combat colors** make all five stances easier to spot. Standing is green and Sitting is yellow. Customize them under **Options → Color Settings → Text Styles → Combat**.
- **Character Insights → Combat → Compare** lets you save up to ten practice runs per character and compare incoming damage, defenses and healing. Buckler blocks, parries and deflections now count toward shield defenses.
- **Upkeep** shows how much fatigue each maintained spell costs. **Gear** shows observed changes in equipment condition and estimated time worn.
- **Skills → Training Assistant** lets you set personal level goals with **+1** and marks them reached when your skill list confirms the new level.
- **Hunting** shows kills, net silver, damage and successful treatments by room for new hunts. Older saves keep their totals.
- **Login refresh** fixes a timing issue that could cause a false “Could not confirm TAC” message when the first room report arrived during login.

## Changes in v0.4.29

- **World Map** adds 49 rooms and corrects the placement of Emjedah’s shipyard, warehouse and sewers. Autowalk can continue after finding the overgrown path. Check the return route before taking a one-way passage.
- **Map review** shows problem exits, unexplored branches and frequent destinations. Try `dghud map review`. Use `dghud map favorite` to save your current room and `dghud map favorite list` to see your favorites.
- **Refresh Settings** shows when each section last updated. Missing enabled reports can retry once when idle. Commands you type stay visible.
- **Inventory → Repair** tracks pickup countdowns and fees. Preview a route to the smithy, turn on gear alerts for pickup reminders, or count a fee toward your current hunt. Use `shop claim` at the original shop to update a pickup time.
- **Training** learns the skills offered when you run `train list`. For the next five minutes at that trainer, `trainall` skips unavailable skills and suggests known alternatives. Type `dghud trainers` to review saved trainers.
- **Combat and healing** now include range and energy cues beside roundtime, estimated healing per minute and a breakdown of wounds healed by body part.
- **Shopping** recognizes confirmed free rune renewals as zero cost. Scripts can check for pending posture changes and group rune refreshes after a renewal batch.

## Changes in v0.4.28

- **Inventory → Repair** keeps pickup reminders and the **Mark picked up** button visible when you move, refresh your inventory, resize the window or switch tabs.
- **Existing reminders are preserved.** If a repair disappeared from view, reopen the Repair tab after updating. You don't need to submit the item again.

## Changes in v0.4.27

- **Inventory → Damaged** groups damaged and broken gear from both Equipped and Carried. Each complete inventory refresh clears items you no longer have or have repaired.
- **Inventory → Repair** saves the item, shop, room number and pickup time when the smithy accepts a repair. Pickup times use your computer’s local time zone, including for repairs already saved. Reminders stay with your character across logins. If you missed a pickup message, use **Mark picked up** to clear the reminder manually.
- **Quieter automatic refreshes** keep extra `>` prompts out of the way when you use commands such as `treat`, `lay hands` or `look`. Your action results remain visible.

## Changes in v0.4.26

- **Choose how often the HUD refreshes.** Open **Options → Refresh Settings** and select **15s**, **30s**, **60s**, **120s**, **240s** or **Off**.
- **New profiles refresh every 60 seconds.** Existing profiles keep their saved interval and individual report settings. Login and `dghud refresh` still check all ten reports, even with scheduled refreshes off.

## Changes in v0.4.25

- **Quieter TAC refreshes.** A player standing alone behind you no longer has their name printed on each automatic refresh when the room list misses them. They still appear in the Tactical panel. Typing `tac` yourself still shows the full report.
- **More selective training.** `trainall` now skips Brawling and Dodging, even at zero uses. You can still train Brawling manually.

## Changes in v0.4.24

- **Smoother map zoom.** Scroll up or down with two fingers on a trackpad to zoom in small steps. Scroll sideways to pan. The embedded map and Large Map skip unnecessary redraws at the zoom limits.
- **Keep dragging across the edge.** The map follows the pointer while you hold the button and stops when you let go. Quick drags are less likely to cause a pause.
- **Move the Large Map more easily.** Drag the green title to restore and move a maximized map inside Mudlet. The separate window now uses its actual position on supported clients, including on a second monitor.
- **Safer room double-clicks.** Finishing a drag or waiting for a redraw won’t accidentally activate a previously selected room.

## Changes in v0.4.22

- **Game Time now syncs automatically.** DGHUD checks the game clock at login, on a full refresh and during scheduled refreshes. This fixes a blank clock after login or a HUD reload.
- **Choose when to sync.** Under **Options → Refresh Settings**, turn **Game Time** off to skip scheduled time checks. Login and full refreshes still check all ten reports.
- **Keep playing during a refresh.** The HUD hides its own time replies. Typing `time` yourself still shows the full answer, and the clock can update during combat without sending an extra Enter.

## Changes in v0.4.21

- **Organize your lists.** Open **Options → List Order & Pins** to arrange skills, runes and prepared spells. Pin favorites in your preferred order, fix individual rows and sort the rest. The sidebar updates immediately. Run `skills`, `info magick` or `info runespells` for the updated main display.
- **Renew only depleted runes.** `shoprenewmissing` checks your current weaves and renews any rune below its known maximum. The HUD learns each limit after a confirmed renewal or implant and a fresh count. It skips unknown limits.
- **Track your practice time.** Combat and Skills Insights show an elapsed timer beside **Since Reset**. **Restart** resets the timer and hourly rates together.
- **Keep Dodging out of training.** Dodging stays at the bottom of HUD skill lists and `trainall` skips it.
- **Check the next refresh.** **Options → Refresh Settings** shows how many reports updated and when the next check is due. Repeated attacks and movement can delay a scheduled check by up to three seconds. Active walks, quick commands and pending replies can take longer.
- **Find settings faster.** Options now groups related controls under Character, Skills & Lists, Display & Chat, Maps & Controls, and Help & Updates.

## Changes in v0.4.20

- **Choose your refresh schedule.** In **Options → Refresh Settings**, pick 30, 60 or 120 seconds, or turn scheduled checks off. Toggle each report separately. Login and `dghud refresh` still check everything.
- **Less clutter during play.** Background checks wait briefly during combat and movement, and skip reports you just requested. Fixed stray equipment names, drug timers with no seconds, character details after death and extra delay output. Commands you type stay visible.
- **See what trained.** `trainall` still targets skills with zero uses left. Its summary shows how many requests succeeded, were refused or went unanswered.
- **Compare weapons and hunting spots.** Character Insights shows weapon accuracy, observed fatigue changes and DPS when the game reports damage amounts. Rank saved hunting locations by kills or net silver per hour.
- **Estimate your wait.** `rr insights` estimates how many in-place rolls might meet all your targets together. With enough timed rerolls, it also estimates the wait. High-total overrides alone do not count.

## Changes in v0.4.19

- **Quieter TAC refreshes.** The HUD now reads the layout of each tactical rank so newly encountered creatures can appear in the sidebar without printing the roster every 30 seconds.
- **More reliable refresh confirmation.** Fixed a cause of the “Could not confirm TAC” warning for groups with unfamiliar creatures, invisible characters and names that wrap onto another line.
- **Manual reports stay visible.** Type `tac` to see the full report. The HUD leaves uncertain lines visible to protect chat and combat messages.

## Changes in v0.4.18

- **Keep renewing while you check spells.** After `shoprenew` or `shoprenewall` queues your runes, other commands like `info runespell` leave the queue running. Use `shoprenewstop` to stop it.
- **Recover older stat raises.** Open `dghud insights` → **Gains → Import logs → Scan logs**. Review the changes for your current character, then choose **Apply** or **Cancel**. Scanning uses local text logs and sends no game commands.
- **See which skills contributed.** Open **Gains → By skill** to see what you trained when each stat increased. The most frequent skills appear first, including ties.
- **Read the confidence labels.** Limited, Moderate and Strong reflect the number of recorded raises. A skill you train often has more chances to appear. The HUD leaves unconfirmed levels blank.

## Changes in v0.4.17

- **Character Insights → Gains** now lists each new stat raise under the stat it improved, newest first. See the date, the skill named by the trainer and the levels your skill reports confirmed.
- **Manual Dexterity** raises now appear separately from Dexterity in Gains and show up in ALL chat.
- Turning on **History** keeps up to 1,024 raise details per character. Older totals stay intact. Type `skill` to check the resulting level if automatic refresh is off.

## Changes in v0.4.16

- **Runes** now refresh correctly when your list includes `cure-all`. A complete `INFO MAGICK` report showing no runes clears old counts. An incomplete report keeps your last confirmed counts.
- **[List Order & Pins](OPTIONS_AND_DISPLAY.md#list-order--pins)** saves pins and row positions for each character. Try sorting skills by highest level, then fewest uses, then name.
- **Character Insights → Skills** shows elapsed time beside **Since Reset**. Use **Restart** to start measuring uses per hour again.
- **Options → Refresh Settings** shows the last automatic report count and the next check. Combat and movement can delay a check by up to three seconds. Other active operations can take longer.
- **Quiet refresh** keeps more TAC names and equipment descriptions, including enchanted boots, out of the main window. You can still type `tac` or `status` to see the full report.

## Changes in v0.4.15

The 30-second refresh now keeps grumpy trolls, lesser spirits, skeletons and zombies in the **TAC** panel without printing the roster in the main window. Type `tac` to see the full report at any time.

## Changes in v0.4.14

- Open **Character Insights → Summary → Dashboard** to compare days, weeks and personal records.
- Use **Hunting → Finish & save** to compare your last ten hunts by location and net profit per hour.
- Pin skills in **Skills → Training Assistant** to estimate when you will be ready to train.
- Choose **Alerts** for optional visual or sound notices about health, fatigue, equipment, runes, food, water, training and recovery.
- Compare two saved builds in **Roll Insights** and see which offers stopped only because of the high-total override.
- Combat now captures shot results, tracks positioning and fatigue warnings and counts healed puncture wounds. See the last measured HP change for First Aid and Lay Hands.
- The HUD recognizes numbered enemies, checks late kill confirmations and hides one matching final health prompt after a complete background refresh. Confirmed posture updates both `standing` and `sitting`.

See [Character Insights](HUD_SCREEN_AND_CHARACTER_DATA.md#character-insights) and [Roll Insights](AUTOROLLER.md#roll-insights).

## Changes in v0.4.13

- The 30-second refresh now recognizes expanded rune lists, wrapped invisible character descriptions, starred TAC names and gophers. Commands you type still show their replies.
- Open [Hunting](HUD_SCREEN_AND_CHARACTER_DATA.md#tracking-a-hunt) with `dghud hunt`. Start a timer to compare kills, coins and combat results per hunt and per hour. Pause it for breaks or reset it for the next hunt.
- Open **Character Insights → Combat** or type `dghud insights combat` to compare **First Aid** and **Lay Hands** on yourself. See attempts, outcomes, success rates, and individual wounds mended.
- See estimated minimum, average and maximum healing. Gains that reach full health count toward total HP and HP per hour only. Switch between **Session**, **Since Reset**, and **Lifetime** to compare training runs.

[How the HUD measures healing](HUD_SCREEN_AND_CHARACTER_DATA.md#healing-estimates)

## Previous changes in v0.4.12

- **Character Insights** now opens in front of the dimmed background. Click **Close** when you’re finished. Clicking the background leaves the panel open.
- **Combat** shows total damage, damage per hour and the largest measured hit. Scroll down for full and partial shield defenses, armor absorption, First Aid outcomes and incoming damage by body location and type.
- **Recovery** shows treatment attempts, success rate and other heals. HP totals appear when the game supplies a number.

## Previous changes in v0.4.11

- **Refresh confirmation** appears in the main window after login or a manual refresh. Automatic checks stay quiet and remove matching extra `>` prompts.
- **Character Insights → Combat** shows hits, misses, hit rate, hourly rates, fumbles and measured damage.
- **Character Insights → Skills** shows uses and uses per hour for each skill. **Restart** times a new practice interval without clearing your session or lifetime totals.

## Previous changes in v0.4.10

- **Quiet refresh** updates skills, tactical ranks, combat status, inventory, roundtime, character details, religion, prepared spells, game time and rune weaves at login, on `dghud refresh` and every 60 seconds by default while playing. Login still shows `who all`. Commands you type remain visible. Use `time` to sync the game clock.
- **Spells** sits next to **Runes**. Use `info runespells` for prepared corridors and `info magick` for weave counts.
- **Combat** moves below your character details. The right sidebar has more space for Inventory and the shared list. Enable **OPTIONS → MOVEMENT BUTTONS** to bring back the compass and GO buttons.
- **Roll Insights** adds a fit breakdown and final pool fit. **Character Insights** shows training progress and session shopping totals.
- **Map browsing** lets each map keep its position when you pan. Recenter to follow your character again.

## Previous changes in v0.4.9

- **Tactical** now shows complete rank lists even when combat continues without a prompt. Typing `tac` again or queuing an attack keeps the latest target counts and distances visible. Combat and movement still mark the list stale so you know when to refresh.

## Previous changes in v0.4.8

- **Tactical** keeps “I don't see what you are referring to” out of the list of occupants. Long lists that wrap across lines keep their names and counts together.
- **Login** runs `who all` once after `time`. Manually checking the time or running `dghud refresh` leaves the roster alone.
- **Roll Insights** adds **History → In place → Compare races**. Choose a build to compare how often different races met your targets for the same class and prime stats. Results appear once two races each have 100 comparable rolls. These are your saved results, and future rolls can differ.

## Previous changes in v0.4.7

- **Roll Insights** compares all your targets on the same rolls. Save named builds, lock priority stats, try a minimum Fit and see what you can afford in Assign.
- **Character Insights** shows session and lifetime progress, stat gains and skills ready to train. Open it with `dghud insights`. Under **Gains**, [import older stat raises](HUD_SCREEN_AND_CHARACTER_DATA.md#import-older-stat-raises) or [compare skills by stat](HUD_SCREEN_AND_CHARACTER_DATA.md#see-which-skills-contributed).
- **Shopping** tracks purchases, sales and rune renewals. Type `dghud shop` to review receipts, check unanswered requests and find past prices. Saving detailed receipts is optional.
- **Runes** marks empty and low counts and shows when you last checked. Automatic renewals stop on a recognized renewal refusal.
- **Tactical** shows ranks and recent combat hints. Fumbles, unconsciousness, standing and novice protection now update more reliably.
- **World Map** adds 430 rooms, including Emjedah and Festival of Lost Stars. Use **Options → Change Map** to choose the revised map or keep using your own. Some routes are inferred and remain unverified in game.
- **Autowalk** can search up to five times for a missing mapped passage. After a confirmed discovery it waits for the delay to clear and resumes the original route. You can stop with `walkstop`.

## Previous changes in v0.4.6

Open [Roll Insights](AUTOROLLER.md#roll-insights) in **Options → Autoroller** or type `rr insights`. See how often all your minimums appeared together, which roll came closest and which stats fell short. Use **−** and **+** to compare different targets on those same rolls. **Copy to Draft** lets you review changes before you save.

Use `rr history` to compare saved race and class combinations. History stays in your profile with logging enabled. In-place rolls and unassigned pools are tracked separately. After 100 assigned rolls for a build, try suggested targets based on what you actually rolled.

## Previous changes in v0.4.5

If you've already saved the World Map, upgrades skip the map prompt and keep your current selection, even if you renamed the map or switched back to a personal map.

**Use World Map** shows a loading message, ignores repeat clicks while opening, and reuses your existing copy of the same revision. The HUD does less work when importing rooms and verifying map backups. If verification takes too long, the switch stops and your saved maps stay protected.

## Previous changes in v0.4.4

The [autoroller](AUTOROLLER.md#current-characteristics-and-score) now scores **Great as 7**, **Excel or Excellent as 8**, and **Super or Superb as 9**. Both rolling methods use the corrected values for totals, session highs and stopping rules.

You can set individual minimums up to 9 and total targets up to 99 across 11 stats. Existing settings stay the same. Run `rr show` to check your thresholds.

## Previous changes in v0.4.3

Click **↗ Large Map** or enter `dghud map large` to open a separate window on supported versions of Mudlet. Drag its title bar to move it to another screen.

- Drag the green right or bottom edge to change one dimension, or the gold lower-right corner to change both.
- Use **Smaller** or **Larger** to resize the window in steps. **−** and **+** control map zoom.
- If Mudlet cannot open a separate window, the map opens inside the main window.

## Previous changes in v0.4.2

Open **Options → Change Map** to see the credit for the included **Dragons Gate World Map**. Your current map stays selected.

> 6,552 rooms across 32 areas. World Map layout and labels are in large part from the Merlin Client starter map, mapped by Daemon. Used with permission. See [merlinclient.com](https://merlinclient.com/).

## What's new in v0.4.0

The **Dragons Gate World Map** comes with the HUD. New profiles with an empty map start with it. Existing profiles keep their selected map. Open **Options → Change Map** to preview the included map, use an editable copy, or switch back under **My Maps**.

The embedded map and **Large Map** share their room symbols, labels and route previews. Search for a shop or bank, check whether a return route is mapped and stop a walk if an entrance is blocked. Routes have been checked offline. Conditions in the game can change.

[World Map and walking guide](AUTOMAPPER_AND_MAP_LIBRARY.md#choosing-a-map)

## Previous changes in v0.3.111

- Input alignment pauses safely on Mudlet 5.1.0, preventing DGHUD from applying the margin involved in the oversized-input bug. Existing original input settings are restored without clearing a saved ON choice; Options shows **ON (PAUSED)** with an explanation. An unknown Mudlet version also pauses alignment.
- The Autoroller settings now include **MINIMUMS ONLY (DRAFT)**. It requires your characteristic minimums, removes the unconditional score override and optional pool-count requirements, and selects **MY MINIMUMS + AUTO** for arranged pools. Click **SAVE** to apply; Cancel leaves saved settings unchanged.
- Your stat targets, sounds, safety cap, delay, and logging stay unchanged. No extra INFO commands, game queries, or update behavior were added.

See [input alignment](OPTIONS_AND_DISPLAY.md#align-command-input) and [Minimums Only](AUTOROLLER.md#minimums-only-preset).

## Previous changes in v0.3.108

Manually running the game's `breakd wealth` (or `breakdown wealth`) now formats a complete report in the main console with **Name** and **Silver** columns. Names align left; silver amounts use commas, align right, and sort highest to lowest. Zero balances are included, and ties keep the original response order.

This formatter adds no game queries, permissions, chat forwarding, or separate wealth storage. Existing game permissions still apply. Incomplete responses remain unchanged; malformed or stale source rows fail validation before any replacement.

See [wealth report formatting](COMMAND_REFERENCE.md#wealth-report-formatting-v03108).

## Previous changes in v0.3.107

- PRIVATE is for whispers and direct contacts; shared broadcasts and racial links belong in LINK. Older installed versions need updating to apply that separation.
- Complete link frames captured under an old PRIVATE or WHISPER label are corrected for display and sound selection without rewriting saved history.
- Use [Shopping](HUD_SCREEN_AND_CHARACTER_DATA.md#shopping-and-rune-renewals) or `dghud shop` to review receipts and see which renewals the merchant confirmed.
- Login, renewal shortcuts, and all internal rune-refresh requests send `info magic`. The manual `info mag` abbreviation remains supported.

See [PRIVATE and LINK routing](CHATBOX.md#the-link-tab).

## Previous changes in v0.3.106

- **OPTIONS → CHAT SETTINGS → HEIGHT** offers Compact, Normal, and Large presets plus smaller/larger 20-pixel steps.
- Drag the chatbox's bottom edge, then release to save. It stays docked above the main display and remembers your size for the profile.
- **RESET SIZE** restores Normal without changing conversations, tab order, sounds, or Show in ALL choices.
- Short windows safely limit chat's visible height; enlarging the window restores room for the saved request. The right-side skills layout is independent.

See [chat sizing](CHATBOX.md#resize-the-chatbox).

## Previous changes in v0.3.105

- **PRIVATE** is for direct conversations: whispers, incoming one-to-one contacts, and your outgoing named CONTACT requests.
- **LINK** is for mental/ESP and room/global broadcasts plus Dragon, Psycian, and Secian links. Direct contacts do not also appear in LINK.
- Saved chat history stays intact. Source-specific Show in ALL choices and sounds are preserved; PRIVATE alerts no longer fire for broadcasts.
- A private message and a broadcast with identical words are both retained instead of being mistaken for duplicate delivery.
- The visibility indicator now follows **You are now invisible.** and **You are no longer invisible.** without needing an INFO refresh. Command echoes alone never change it.

See [chat filters](CHATBOX.md#built-in-filters) and [visibility](HUD_SCREEN_AND_CHARACTER_DATA.md#hidden-visible-and-unknown).

## Previous changes in v0.3.104

- **LINK is the standard combined tab** for mental/ESP/contact and Dragon, Psycian, and Secian link messages. No setting needs to be enabled.
- Existing profiles upgrade automatically. History, original message channels, per-source sounds, Show in ALL choices, and outgoing capture preferences are preserved.
- Drag LINK into the position you prefer. Custom categories named LINK or LINK VIEW remain separate and cannot hide the built-in tab.

See [the LINK tab](CHATBOX.md#the-link-tab).

## Previous changes in v0.3.103

- Outgoing CONTACT requests are saved locally in MENTAL after a confirmed character session. They are labeled as requests, not proof of delivery; matching own broadcast echoes are not duplicated.
- **OPTIONS → CHAT SETTINGS** can turn outgoing capture off or combine the mental/racial link tabs into one **LINK** view. Separate tabs remain the default. History, original channels, sound choices, and Show in ALL rules stay intact.
- **Visibility: Hidden / Visible / Unknown** appears under Food and Water, based on confirmed self messages and your own INFO. Old confirmations are marked stale; failed hide attempts and other characters' INFO do not change your status.
- Turn the visibility row off with **OPTIONS → HIDDEN / VISIBLE**. These features add no periodic INFO or SPELLS requests.

See [Chatbox](CHATBOX.md#outgoing-contact-messages) and [Visibility](HUD_SCREEN_AND_CHARACTER_DATA.md#hidden-visible-and-unknown). Effects and Tactical views remain pending representative output and a defined source.

## Previous changes in v0.3.102

- **MENTAL** combines ESP, contact thoughts, and generic mental links.
- Explicit **Psycian links** now have a dedicated **PSYCIAN** tab. Named **DRAGON** and **SECIAN** links keep their own tabs.
- Older saved messages are shown in the correct tabs without changing their text. Tab order and saved Show in ALL and sound choices migrate automatically.
- MENTAL and PSYCIAN can each be included in ALL or given their own sound under **OPTIONS → CHAT SETTINGS**.

See [Chatbox filters and migration](CHATBOX.md#built-in-filters) for details.

## Previous changes in v0.3.101

- Autoroller Presence and Luck minimums now stay **OFF**, even when older Voice or Appearance targets were saved.
- Numeric targets and old command names stay compatible; saving, reopening, and restarting no longer bring an old target back.
- Use `off`, not `1`, to leave a characteristic out of your minimums and automatic minimum placement.

See [characteristic minimums](AUTOROLLER.md#characteristic-minimums) for the difference between OFF and rank 1.

## Previous changes in v0.3.100

- `shoprenewall` now accepts the full normal magic output, including modifier and shape lists.
- The Runes list and Lua values refresh as soon as the elemental table ends. Renewal commands still wait for the completed response.
- Chat mentioning runes is ignored as data, and conflicting or incomplete lists cannot trigger renewals.
- Rune displays retry failed redraws and stay visible when the layout changes.
- `trainall` still trains only known skills with **0 uses**. Disable any older personal `trainall` alias if it also runs; your personal aliases are not removed.

See [renewal and training commands](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts) for setup and stopping rules.

## Previous changes in v0.3.99

- Runes use aligned **Runes / Weaves Remain** columns, with all counts in a right-aligned numeric column.
- `shoprenew` checks fresh runes and renews those below 20 weaves; `shoprenewall` renews every captured rune.
- `trainall` can use the skills from your latest complete character refresh once if it is less than 60 seconds old. If the list is missing, stale or has changed, it requests `skill`. It raises known skills with 0 uses by their game IDs. The lowest level trains first by default. With DGCore TrainAll installed, `trainall order` switches the priority for the next run. Ties go to the lower skill ID, regardless of pins or display order.
- Each shortcut sends one command per second. Independent saved ON/OFF switches are under **OPTIONS → Skills & Runes**. Use `shoprenewstop` or `trainallstop` to cancel.
- Rune variables refresh cleanly, the name box no longer shows the balance/alignment row, and staff referrals are captured even when wrapped.

See [renewal and training commands](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts) before using the resource-spending shortcuts.

## Previous changes in v0.3.98

- In the normal combined layout, **Inventory** and the combined **Skills / Runes** card now have the same height and width, evenly splitting the available space below content-sized **Combat** across window sizes and Mudlet MultiView panes.
- Existing fonts, aligned columns, sorting, tab choices, and horizontal/vertical scrollbars are unchanged. **COMBINED SKILLS / RUNES OFF** keeps the separate-box sizing unchanged.
- When the window is too short for both cards to fit complete rows, tabs, and the Inventory footer safely, the existing three-way Inventory / Runes / Skills compact/tabbed fallback continues without forcing tiny fonts or clipping.
- Very short panes now give complete rows and horizontal scrollbars priority over duplicate headings and inner whitespace. Inventory totals move into the scrollable list when they cannot fit below it.
- Food and Water now recognize explicit recovery and stop messages, including **Full** and **Sloshing**. Sloshing is a stop-drinking warning. See the [six exact status transitions](HUD_SCREEN_AND_CHARACTER_DATA.md#identity).
- Wrapped, confirmed complete INFO still reports **Satiated** / **Quenched**, or **Ok** for an omitted status. Eating/drinking, burps, “not bad,” and “hit the spot” alone never infer status.

See [Right sidebar](HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar) and [Combined Skills / Runes](OPTIONS_AND_DISPLAY.md#combined-skills--runes), or read the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.98).

## Previous changes in v0.3.97

- **OPTIONS → COMBINED SKILLS / RUNES** defaults to **ON**, with a taller tabbed card below the separate Inventory card and its existing **Equipped** / **Carried** tabs. Combat stays at the top, sized to its contents.
- **Skills** is selected initially. The layout choice and selected **Skills** / **Runes** tab are saved per profile through updates, restarts, and character changes.
- Both lists update behind the tabs; switching tabs displays saved data and sends no extra game commands.
- Existing fonts, sorting, colors, aligned columns, and horizontal/vertical scrollbars are preserved.
- Turn the option **OFF** for separate Runes and Skills boxes. The existing three-way Inventory / Runes / Skills compact tabs remain a fallback for short or narrow windows.

See [Right sidebar](HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar) and [Combined Skills / Runes](OPTIONS_AND_DISPLAY.md#combined-skills--runes), or read the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.97).

## Previous changes in v0.3.96

- Choose a personal WAV or a built-in **Three-Tone**, **Chime**, **Alarm**, or **Horn** for a qualifying autoroller result.
- Open **OPTIONS → Autoroller**, then scroll to **ALERTS** in the same settings window. Use **CHOOSE WAV FILE…**, **PREVIEW**, **STOP PREVIEW**, and volume **1–100**, then click **SAVE**.
- Completion sounds default to **ON**, **Three-Tone**, volume **75**; repeating alerts default to **OFF**. Optional reminders repeat about every ten seconds, wait for longer sounds between plays, and stop after five minutes.
- A persistent **AUTOROLLER TARGET HIT** notice appears even with sound off. **DISMISS / SILENCE** acknowledges the alert without accepting or discarding the result; final acceptance stays manual.
- Automatic placement must be confirmed before a success alert. Errors, disconnects, and the maximum-roll limit are not reported as successful rolls.
- Validated custom WAVs and saved alert preferences remain private with the Mudlet profile and survive restarts, character changes, and updates. New rolling sessions, character exit, and HUD shutdown clear old reminders rather than carrying them into another character.

Custom files must be normal PCM or IEEE-float WAVs, at most **10 MiB** and **60 seconds**. Mudlet's media mute and your computer's volume still apply. See [completion sounds and reminders](AUTOROLLER.md#completion-sounds-and-reminders) for setup and troubleshooting, or read the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.96).

## Previous changes in v0.3.95

- Fixed a Windows color-settings save failure that prevented category buttons and text styles from saving.
- Skill results no longer inherit an unintended red background or other formatting from previous highlighted output.
- Turning **SKILL ROW COLORS** off keeps the aligned table in plain gray on the normal main-display background.
- Saved skill color choices survive restarts and updates; intentional custom background highlights remain supported.
- Added clearer [plain gray skill instructions](COLOR_HIGHLIGHTING.md#prefer-plain-gray-skill-text) without weakening file-safety checks.

[Read the release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.95).

## Previous changes in v0.3.94

- Inventory now has **Equipped** and **Carried** tabs. Each keeps its own saved list, so switching is immediate and does not send another game command.
- Current unnumbered inventory rows and nested locations such as **legs (pants)** are captured correctly. Duplicates remain separate.
- Gold, silver, and Carry remain your character's totals on either tab. Small windows retain scrollable items and totals without shrinking the font.
- **Water: Dehydrated** is shown as a red warning. Inventory refreshes no longer lift the tabs over an open settings window.
- Long rune names expand the scrollable list so the full name and weave count remain visible in narrow windows.

See [Inventory, money, and carrying capacity](HUD_SCREEN_AND_CHARACTER_DATA.md#inventory-money-and-carrying-capacity) for the new tabs, or read the [release notes](https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/tag/v0.3.94).

With **SKILL FILTERS ON**, filtering remains independent of custom or disabled colors and works with MAIN SKILLS off, preserving the game's row format and order. Main-display and sidebar sorting remain independent.

## Complete guide index

| Guide | What it explains |
| --- | --- |
| [Installation and First Start](INSTALLATION_AND_FIRST_START.md) | Requirements, installation, first login, and what DGHUD does automatically. |
| [HUD Screen and Character Data](HUD_SCREEN_AND_CHARACTER_DATA.md) | Every visible section, where its information comes from, and how to refresh it. |
| [Options and Display Settings](OPTIONS_AND_DISPLAY.md) | Every button under **OPTIONS**, text size, resizing, and saved preferences. |
| [Chatbox](CHATBOX.md) | Tabs, Show in ALL, hiding chat, sound alerts, profile-wide history, and custom capture triggers. |
| [Color Highlighting](COLOR_HIGHLIGHTING.md) | Built-in highlights, color choices, and how to add your own words or phrases. |
| [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md) | Automatic mapping, special submaps, walking, cleanup, named map collections, sharing, downloading, and combining maps. |
| [Autoroller](AUTOROLLER.md) | Both rolling methods, targets, session highs, custom completion sounds, reminders, commands, and troubleshooting. |
| [Updates and Emergency Recovery](UPDATES_AND_RECOVERY.md) | Safe manual updates, optional automatic updates, preserved data, and `dghud recover`. |
| [Command Reference](COMMAND_REFERENCE.md) | One searchable list of every normal DGHUD and autoroller command. |
| [Troubleshooting](TROUBLESHOOTING.md) | Fast fixes for missing panels, stale data, mapper problems, update failures, and roller problems. |
| [Support, Privacy, and Saved Files](SUPPORT_PRIVACY_AND_FILES.md) | Feedback, anonymous diagnostics, what stays local, and where DGHUD stores its files. |

## A quick tour of the screen

- **Header:** DGHUD version, all 11 characteristics, real time, and synchronized game time.
- **Top-center chatbox:** Saved communication with category filters.
- **Center:** The normal Dragons Gate game display.
- **Bottom-center:** Resource bars without covering the command line.
- The left side shows your character details, Combat, equipment when space allows, your room and map. Enable **OPTIONS → MOVEMENT & ROUTES → MOVEMENT BUTTONS** if you use the compass or GO buttons.
- The right side splits the available height evenly between **Inventory** and the **Skills / Runes / Spells / Tactical** tabs. [Spells](HUD_SCREEN_AND_CHARACTER_DATA.md#spells) shows prepared corridors from `info runespells`. **Runes** shows elemental weave counts from `info magick`.

Use **OPTIONS → SKILL DISPLAY → COMBINED SKILLS / RUNES** to give Skills a separate card. Short windows use compact tabs. See the [sidebar guide](HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar).

Under **OPTIONS → Skills & Runes**, each [quick command](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts) has its own switch, **ON** by default. Renew normally to teach the HUD each rune’s maximum. `shoprenewmissing` checks fresh `info magick` and renews only runes below a known maximum. Use `shoprenewstop` to cancel. `trainall` skips **Brawling** and **Dodging** even at zero uses.

## Finding a trainer or checking your route

At a trainer, type `train list` to learn the skills offered here. Use `dghud trainers` to review known rooms and reported limits. `trainall` uses a fresh local list when available. See [training shortcuts](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts).

Use `dghud map favorite` to save a destination and `dghud map review` to check gaps in your map. See [route review and favorites](AUTOMAPPER_AND_MAP_LIBRARY.md#review-your-routes-and-favorite-rooms).

## Checking gear and repairs

Open **Inventory → Damaged** to see damaged and broken items. **Inventory → Repair** shows the shop, room number and pickup time in your local time zone. Use `shop claim` at the original shop to restore or update a reminder when the shop gives you a remaining wait. Each confirmed pickup clears one ready reminder for that item at that shop. Use **Mark picked up** if DGHUD missed the confirmation. [See a pickup example](HUD_SCREEN_AND_CHARACTER_DATA.md#damaged-and-repair).

## What happens after character login

DGHUD combines GMCP data with replies to eleven commands. When **Login** is enabled at character entry and whenever you run `dghud refresh`, it sends all eleven together in this order.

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

DGHUD runs `WHO ALL` once after the login group to show the roster. Later refreshes and HUD reloads leave the roster alone. The HUD syncs the game clock automatically. Type `time` to see the full reply.

Open **Options → Refresh Settings** to choose how this profile checks character data. The window has three tabs. Your choices save immediately.

- **Schedule** sets the interval to 15, 30, 60, 120 or 240 seconds. The default is 60 seconds. **OFF** in this row stops timed checks, event checks and automatic retries. **Smart refresh** can reuse recent results and check changes early. Switching off Smart refresh alone leaves the timer running.
- **Reports** lets you skip individual scheduled checks, including **Tactical**. A full refresh still requests all eleven reports.
- **History** shows the last 20 checks. If TAC is missing, check whether your location changed, your own command took priority or the rank list was incomplete.

**Seeing extra lines or prompts?** Click **Turn all off** on any tab. When you see **Manual only**, the timer, Smart refresh and login checks are off. A reply already in progress can finish. Login checks include the refresh on profile reload and the visible `who all` on character entry. You can still type `tac`, `dghud refresh` or any other command. To resume, choose an interval and turn **Login** on. Enable **Smart refresh** if you want it.

**Report stray output to Wizzy.** Send the full session log privately, along with the approximate time, HUD version and what you were doing. Remove passwords, account details and private conversations first. The HUD does not send your log automatically.

Background checks wait briefly during movement and combat. If you just requested a report, DGHUD skips that report for the current interval. Missed checks never stack up. Commands you type keep their visible replies. If two requests overlap and the HUD cannot tell which reply is yours, you may see both.

**Resting** pauses automatic checks, including tactical and delay checks. They resume when you see `You stir from your rest.` If a check is overdue, only one refresh runs. You can still type commands yourself.

DGHUD hides only recognized refresh replies. Unrecognized lines and interleaved messages stay visible. Manual commands and their results stay visible too, including `skill`, `skills`, `stat` and `status`.

## Safe-use rules

- Use `dghud check` when you only want to check for an update.
- Automatic updating is off by default. Turning it on is optional, and your choice survives updates.
- DGHUD never sends `done` during character rolling. You make the final choice.
- Stop automatic walking with `walkstop` before cleaning or replacing a map.
- Read map cleanup and replacement previews before confirming them.
- Do not include passwords, private account information, or private conversations in feedback forms.
- DGHUD owns its own package resources and data. It is designed not to edit personal triggers, aliases, scripts, keys, packages, or unrelated maps.

Saved choices belong to the Mudlet profile, not the individual character. A different profile has its own preferences, chat history, and map collections.

## Getting help quickly

Open **OPTIONS → HELP & COMMANDS** or enter:

```text
dghud help
```

For a problem that the normal fixes do not solve, open **OPTIONS → SUPPORT**. You can send feedback or a privacy-safe diagnostic without a GitHub account.

[Back to the repository](../README.md)

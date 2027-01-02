# DGHUD Command Reference

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

This reference covers DGHUD v0.4.81 including the [quiet character refresh](#normal-game-commands-dghud-reads).

Use the lowercase commands shown below. Skill filters ignore case; other HUD aliases may require the exact lowercase spelling.

Most features are also available through **OPTIONS**. Destructive map commands create a preview; they do not delete immediately.

## General HUD commands

| Command | What it does |
| --- | --- |
| `dghud help` | Open the in-game scrollable command guide. |
| `dghud check` | Check the newest verified release and report the installed version without installing. |
| `dghud update` | Install a newer verified release when one exists, then refresh character data. |
| `dghud recover` | Emergency clean reinstall through the independent recovery companion. |
| `dghud safe update` | Run the installed migration bridge after a differing-personal-data warning; stop the autoroller first. See [safe-upgrade steps](UPDATES_AND_RECOVERY.md#update-stopped-safely-run-the-safe-upgrade-bridge) if the command is unknown. |
| `dghud reload` | Rebuild the currently installed HUD using saved settings. |
| `dghud refresh` | Run the [quiet nine-command refresh](#normal-game-commands-dghud-reads) once without reinstalling the HUD. |
| `dghud config` | Print the profile's persistent DGHUD data location. |
| `dghud chatstatus` | Report chat filter, visible count, storage key, and latest storage error. |
| `dghud text small` | Use the Small HUD text preset. |
| `dghud text normal` | Use the Normal HUD text preset. |
| `dghud text large` | Use the Large HUD text preset. |
| `dghud text status` | Report the current HUD text preset. |
| `dghud layout` | Print privacy-safe responsive-layout measurements for troubleshooting clipping or low-resolution behavior. |

`dghud purge` may appear in older built-in command text. Do not use it for routine repair or map cleanup; use `dghud recover` or the specific map commands below.

For setup and repair steps, see [Installation and First Start](INSTALLATION_AND_FIRST_START.md) and [Updates and Recovery](UPDATES_AND_RECOVERY.md). For text sizing and display controls, see [Options and Display](OPTIONS_AND_DISPLAY.md).

## Wealth report formatting (v0.3.108)

When you run the game's `breakd wealth` (or `breakdown wealth`) command, DGHUD formats a complete response in the main console as two columns: **Name** and **Silver**. Names are left-aligned; silver amounts are right-aligned with comma thousands separators and sorted from highest to lowest. Zero balances are included, and tied balances keep the game's original order.

This only changes the main-display layout of that requested report. It adds no game queries, separate wealth storage, chat forwarding, or access to the command. The game's permissions still apply. Incomplete responses remain unchanged; malformed or stale source rows fail validation before any replacement.

## Shopping commands

See [Shopping and rune renewals](HUD_SCREEN_AND_CHARACTER_DATA.md#shopping-and-rune-renewals) for receipts and optional history.

| Command | Purpose |
|---|---|
| `dghud insights` | Open Character Insights. |
| `dghud hunt` or `dghud insights hunting` | Open [Hunting](HUD_SCREEN_AND_CHARACTER_DATA.md#tracking-a-hunt) to see totals and hourly rates. |
| `dghud hunt on` | Start or resume the hunt. |
| `dghud hunt off` | Pause the timer and keep the results until reset or logout. |
| `dghud hunt finish` | Save the current hunt for this character and stop tracking. |
| `dghud insights alerts` | Choose visual and sound notices and adjust the limits. |
| `dghud hunt reset` | Immediately clear only the hunt timer and counters. Tracking stays on or off. |
| `dghud insights combat` | Check [damage and defense](HUD_SCREEN_AND_CHARACTER_DATA.md#reading-combat-insights), hit rates, fumbles and [First Aid and Lay Hands](HUD_SCREEN_AND_CHARACTER_DATA.md#healing-estimates). |
| `dghud practice close` | Close the floating Practice panel and keep your timer and pins. |
| `dghud insights skills` | Open **Training Assistant** to pin skills and estimate time to zero uses. [Restart the practice interval](HUD_SCREEN_AND_CHARACTER_DATA.md#combat-and-skill-practice) to time a new run. |
| `dghud shop` | Review purchases, sales, renewals and unanswered requests. |
| `dghud shop find <text>` | Find previous purchases and prices. |
| `dghud shop want <item>` | Add a supply for this session. |
| `dghud shop remove <item>` | Remove it from the list. |
| `dghud shop budget 500sp` | Set a reminder per visit. Also accepts gold such as `5gp`, or `off`. |
| `dghud shop clear` | Show how to clear shopping history for this character. |
| `shop claim` | At a repair shop, collect ready items and update the remaining pickup times. An explicit empty reply clears this character’s reminders for this shop. |

## Rune renewal and training shortcuts

The four shortcuts each default **ON**. Set them independently under **OPTIONS → Skills & Runes → Quick Commands**, then click **Save**. **SKILL FILTERS** does not affect these shortcuts.

| Command | What it does |
| --- | --- |
| `shoprenew` | Request fresh `info magick`, then send `shop renew <rune>` for each rune with **fewer than 20** weaves. A rune at exactly 20 is not renewed. |
| `shoprenewall` | Request fresh `info magick`, then renew every rune in that response. |
| `shoprenewmissing` | Request fresh `info magick`, then queue only runes **strictly below** their learned maximum. Skip runes with unknown limits. Use `shoprenewstop` to cancel. |
| `train list` | Learn a trainer’s currently offered skills and reported rank limit from the full reply. |
| `dghud trainers` | Show learned trainer rooms, ranks and existing skills for this character. |
| `trainall` | The HUD can use the skills from your latest complete character refresh once if it is less than 60 seconds old. If the list is missing, stale or has changed, it requests `skill`. It raises eligible skills at **0 uses**. The lowest level trains first by default. With DGCore TrainAll installed, `trainall order` switches the priority for the next run. Ties go to the lower skill ID, regardless of pins or display order. Brawling and Dodging are excluded. A complete `train list` from the current visit within five minutes limits the queue to offered skills and suggests known rooms for the rest. If a list is missing, DGCore TrainAll checks the trainer before sending raises. The HUD alone uses the usual zero-use rules. |
| `trainall order` | With DGCore installed, toggle highest or lowest ready skill first. Use `trainall order highest`, `trainall order lowest`, or `trainall order status`. |
| Timed training | When the game returns the character to the menu for training, the HUD shows the confirmed return time in your local time zone and how many queued skills were still unattempted. Run `trainall` again after returning if you want to check fresh skills. The queue never restarts on its own. |
| `shoprenewstop` | Stop the current HUD renewal queue. |
| `trainallstop` | Stop the current training queue. |

The HUD learns a rune’s maximum after a successful `shop implant <rune>` or a renewal through `shop renew <rune>`, `shoprenew` or `shoprenewall`. When the HUD matches a success reply to your request, it checks `info magick` once after the batch. It saves each maximum by profile, character, class and rune, even with **Character History** off. Dragons without a class keep their own limits under their character name. There is no default cap. Wait for the updated count before casting.

Go to a suitable shop or trainer first. These commands perform real game actions and may spend currency or training resources; they do not move you there or bypass requirements. Commands are sent one at a time, **one second apart**. Only one queue runs at a time. If character information is still refreshing, wait and try again.

Once the HUD confirms the rune list, you can type `info runespell` or other commands while renewals continue. If you type `shop renew <rune>` for a rune still waiting in the queue, the HUD skips that rune and continues with the rest. Use `shoprenewstop` to cancel the remaining requests. A merchant refusal, a detected room change or ending the shop visit also stops renewals.

Only a confirmed refresh for the current character qualifies. Looking up another character, gaining skill progress or starting training invalidates the saved list. If a new list is requested, let it finish loading. Interrupting that check or receiving an incomplete list prevents the queue from starting. Another manual command still stops `trainall`. Training uses the game's skill IDs and skips unknown skills.

Disconnecting, changing characters, reloading or updating the HUD, or disabling the active shortcut stops either queue. Commands already sent cannot be undone.

Normal modifier, shape, and corridor sections are supported. Rune counts can appear in the sidebar before those sections finish, but renewal commands wait for the complete response. Chat mentioning weave counts is ignored as rune data.

After the last training request, the HUD allows up to three seconds for replies and summarizes requests sent, successful, refused and unanswered. An unanswered request may still have worked. Check `skill` before trying it again. The HUD never retries a missing reply automatically.

If `trainall` sends commands for positive-use skills, check for an older personal alias with the same command. Disable that alias in Mudlet's Aliases editor before using the HUD shortcut. DGHUD preserves personal aliases, and its stop command cannot cancel timers started by a separate script.

## Skills commands

**OPTIONS → Skills & Runes → SKILL FILTERS** defaults **ON**. The argument commands below describe HUD filtering while ON. To use a native staff command such as `skill Rath`, choose **OFF** and **Save**. Every argument form, including `all`, `weapons`, `combat`, `utility`, and `train`, then passes unchanged to the game exactly once with its original casing and spacing, without a queued local filter or a busy/display-unavailable rejection. Bare `skill` still refreshes the sidebar and uses your **MAIN SKILLS** formatting choice.

**MAIN SKILLS** controls formatting separately; turning it off does not disable enabled filters. Save commits the draft; Cancel or dismissing the panel discards it. Reset restores filters ON only after Save. Failed saves keep active settings unchanged, and saving OFF cancels pending local filters. The saved choice survives other display changes, reloads, updates, and restarts.

| Command | What it does |
| --- | --- |
| `skill` | Request every possessed skill and refresh the full Skills sidebar. |
| `skill all` | Show every possessed skill, clearing any previous filter. |
| `skill weapons` | Show possessed Sharp, Blunt, Piercing, Thrown, and Missile Weapons, plus Biting, Clawing, Webbing, Breath Weapon, and Stinging. |
| `skill combat` | Show all possessed combat rows, including ready-to-train zero-use rows; green for zero uses, otherwise blue by default. |
| `skill utility` | Show all possessed utility rows, including ready-to-train zero-use rows; green for zero uses, otherwise yellow by default. |
| `skill train` | Show all zero-use rows (green by default) from either category. Display only; sends no game training command. |
| `skill <prefix>` | Show skills whose names begin with the supplied text; for example, `skill claw`, `skill bite`, `skill c`, `skill id`, or `skill ste`. |

With **SKILL FILTERS ON**, DGHUD handles the forms with an argument by requesting the full game `skill` response, then filtering only that response in the main display. The sidebar keeps every captured skill. Prefixes are literal text, ignore case, and also match supported shortened display names. `weapons` is an exact group name, not a search for every name containing “weapon”; it uses skill IDs 2–6, 46–49, and 57 and never adds skills you do not possess.

The current skill names **Piercing Weapons**, **Thrown Weapons**, and **Shield Use** retain IDs **4**, **5**, and **7**. Older output and filters using `pole`, `poles`, `throw`, `throws`, or `shield parry` still work. Formatted tables use the current names; turning **MAIN SKILLS** off preserves the game's original names and layout.

With **MAIN SKILLS** on, results use your main-display sorting, catalog numbers, and skill colors. With it off, enabled filters still work but keep the game's row format and order. When filters are ON, if a refresh or skill request is still loading, wait for it to finish, then repeat the command. If local filtering is unavailable, run `dghud reload`, then try again.

`combat`, `utility`, and `train` are exact group names, ignoring case. Combat and utility membership uses skill category regardless of remaining uses; train membership uses zero remaining uses. A zero-use row appears in its category group and in `train`. Customizing or disabling colors does not change membership. The existing `weapons` group and name-prefix filters still include matching zero-use skills. Every filter applies to one main-display response; the sidebar retains the full list.

See [Screen and Character Data → Skills](HUD_SCREEN_AND_CHARACTER_DATA.md#skills) for sorting, colors, and display controls.

## Color commands

| Command | What it does |
| --- | --- |
| `dghud colors on` | Enable the master color switch. |
| `dghud colors off` | Disable all DGHUD output highlights. |
| `dghud colors toggle` | Reverse the master color state. |
| `dghud colors status` | Print all current color states. |
| `dghud colors <feature> on` | Enable one feature. |
| `dghud colors <feature> off` | Disable one feature. |
| `dghud colors <feature> toggle` | Reverse one feature. |
| `dghud colors <feature> status` | Report one feature. |

Feature names:

```text
room exits currency races classes highlights portal presence attack damage danger recovery upkeep spell discovery illumination notice world skills
```

Example:

```text
dghud colors illumination toggle
```

See [Color Highlighting](COLOR_HIGHLIGHTING.md) for what each feature highlights and how to change its styles.

## Roundtime check

Each character refresh includes `delay`. DGHUD can also request a separate check after a burst of printed delays. It hides only replies it can identify as its own. Type `delay` yourself to see the remaining time and correct the countdown. See [Roundtime troubleshooting](TROUBLESHOOTING.md#roundtime-is-stuck).

## Mapper and walking commands

See [Travel commands](AUTOMAPPER_AND_MAP_LIBRARY.md#travel-commands) for route modes, `dghud map travel home`, `dghud map travel return`, `dghud map travel via`, the `dghud map travel shore` preview and one-time escape, nearby services, room flags and history.

| Command | What it does |
| --- | --- |
| `dghud mapper on` | Enable and show the mapper. |
| `dghud mapper off` | Pause and hide mapping without deleting maps. |
| `dghud mapper toggle` | Reverse the mapper state. |
| `dghud mapper status` | Report whether the mapper is enabled. |
| `dghud map change` or `dghud map world` | Choose a map for this profile. |
| `dghud map world preview` | Browse the included map without switching or walking. |
| `dghud map world use` | Save and verify the entire Mudlet map, including personal rooms, then switch to your World Map copy. |
| `dghud map world reset` | Ask for confirmation, keep the old map under **My Maps**, turn mapping on and open a fresh World Map. |
| `dghud map world keep` | Keep the current map and dismiss the first-run choice. |
| `dghud map large` / `dghud map close` | Open or close Large Map. It opens in a separate window when supported. |
| `dghud map zoom in` / `dghud map zoom out` | Change the zoom in Large Map. |
| `dghud map native` / `dghud map embedded` | Show the native editor or return to the embedded drawing. |
| `dghud mapstatus` | Report current room, managed count, walk target, latest status, and latest error. |
| `mapcenter` | Center the native map on the current canonical room. |
| `walkto <room number>` | Walk to a known mapped room. |
| `walkstop` | Stop the current automatic walk. |
| `dghud map library` | Open the built-in My Maps and Shared Library browser. |
| `dghud map folder` | Open the local map export/import directory. |

`dghud map on|off|toggle|status` is accepted as an alternate form of `dghud mapper ...`.

See [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md) for mapping, walking, imports, and cleanup steps.

## Private map backup and advanced import commands

The built-in Map Library is easier for most people. These commands remain useful for local backup files.

| Command | What it does |
| --- | --- |
| `dghud map export <name> <publisher>` | Save a validated private JSON map backup. |
| `dghud map import <name>` | Validate a local JSON map and preview room-ID conflicts. |
| `dghud map import area <area> keep` | Keep current rooms for conflicts in one area. |
| `dghud map import area <area> replace` | Prefer imported rooms for conflicts in one area. |
| `dghud map import area <area> skip` | Skip conflicts in one area. |
| `dghud map import room <number> keep|replace|skip` | Override conflict handling for one canonical room. |
| `dghud map import confirm` | Apply the exact reviewed import transaction. |
| `dghud map import cancel` | Discard the pending import preview. |

Names used by the local export command must be simple words made from letters, numbers, underscores, or hyphens. The graphical library supports friendlier display names.

## Map cleanup commands

Stop walking first. Every command below only previews DGHUD-owned data:

```text
walkstop
dghud map delete room 176
dghud map clear submap 900
dghud map clear area Dragons Gate - Training Grounds
dghud map clear current
dghud map clear all
```

After inspecting the preview, confirm its one-use token:

```text
dghud map confirm <token>
```

Or cancel it:

```text
dghud map cancel
```

Tokens expire after 30 seconds. There is no force-delete command.

## Map review and favorites

Open `dghud map insights` to rank destinations by completed autowalks, check mapped steps and star favorites for the Large Map. Use `dghud map review` to inspect repeated failures, area differences, open branches, frequent destinations and favorites. `dghud map favorite` toggles the current room. `dghud map favorite list` shows the current character’s saved rooms. The bundled World Map recovers available personal stars automatically when you first use it after upgrading. Use `dghud map favorite import` to copy old shared stars to this character. See the [map review commands](AUTOMAPPER_AND_MAP_LIBRARY.md#review-your-routes-and-favorite-rooms).

## Mapper diagnostics

| Command | What it does |
| --- | --- |
| `dghud map debug` | Send a sanitized mapper diagnostic anonymously and print its reference. |
| `dghud map debug folder` | Save a private local diagnostic and open its folder. |

## Autoroller commands

The score ranges below apply to the [nine-rank scale](AUTOROLLER.md#current-characteristics-and-score). Check for `/ 99` on the **Target total** line in `rr show`. Your saved thresholds stay unchanged.

| Command | What it does |
| --- | --- |
| `rr start` | Reset and start a rolling session. |
| `rr stop` | Stop automatic rolling and cancel queued work. |
| `rr status` | Explain whether the roller is active and exactly what it is waiting for. |
| `rr show` | Show every saved roller setting in clear groups. |
| `rr insights` | Open [Roll Insights](AUTOROLLER.md#roll-insights) to compare all your minimums on the same rolls. Try changes without affecting the roller. |
| `rr history` | Compare locally saved rolls by race, class and rolling method. |
| `rr build Usil Elf / RuneMage` | Set a missing race and class for future rolls. Substitute your own build. |
| `rr stats` | Show session roll count, average, best/worst rolls, and highest observed ranks beside your saved minimums. Also available as SESSION BEST in Options → Autoroller. |
| `rr last` | Show the newest captured roll. |
| `rr reset` | Clear the current roller session state and counters. |
| `rr help` | Show the short roller command list. |
| `rr set total <1-99\|off>` | Set or disable the normal total target. |
| `rr set hard <1-99\|off>` | Set or disable the hard-stop total. |
| `rr set max <number\|off>` | Set or disable the maximum roll count. |
| `rr set delay <seconds>` | Set a zero-or-greater reroll delay. |
| `rr set greats <1-11\|off>` | Require at least this many pool values ranked Great or better (7–9). |
| `rr set goodplus <1-11\|off>` | Require at least this many pool values ranked Good or better (6–9), including all values counted by `greats`. |
| `rr set arrange manual` | Leave a qualifying pool for manual placement. |
| `rr set arrange auto` | Ask the game to place a qualifying pool. |
| `rr set arrange minimums` | Place configured minimums, then ask the game to fill the rest. |
| `rr set <STAT> <1-9\|off>` | Set or disable one characteristic minimum. Great is 7, Excel/Excellent is 8 and Super/Superb is 9. |

Valid current stat names:

```text
STR INT WIS DEX AGI CON CHA WIL PRE PER LUK
```

See the [Autoroller Guide](AUTOROLLER.md) before changing hard-stop or automatic-placement settings.

## Normal game commands DGHUD reads

Character login and `dghud refresh` request all eleven reports. **Options → Refresh Settings** lets you choose which reports run in the background every 15, 30, 60, 120 or 240 seconds. The default is 60 seconds. Choose **OFF** to disable scheduled checks. The full command order follows.

```text
skills
tac
status
inventory
delay
info
info religion
info runespells
info languages
time
info magick
```

DGHUD skips a timed check if another read or automation conflicts. Checks never stack. At login only, `who all` follows the group and shows the roster once. The HUD syncs the game clock automatically. Type `time` to see the full reply.

DGHUD hides only recognized refresh replies. Unrecognized or interleaved output and manual results stay visible. You can type `skill` or `skills`, `stat` or `status`, and `inv` or `inventory`. Use `info language` or `info languages` to show your current and known languages. The shorter `info mag` and `info magic` still show elemental weaves, and `info rune` shows prepared spells. See [skill filters](#skills-commands) for targeted skill commands.

## Chat history commands

| Command | What it does |
| --- | --- |
| `dghud chat clear` | Clear the visible chatbox while keeping saved history. |
| `dghud chat clear saved` | Show the required permanent-deletion confirmation command. |
| `dghud chat clear saved confirm` | Permanently delete saved DGHUD profile chat history and clear the chatbox. |

The same actions are available under **OPTIONS → CHAT SETTINGS**. Saved history is retained by default and remains shared across characters in the profile.

See the [Chatbox Guide](CHATBOX.md) for tabs, sound alerts, hidden-chat behavior, and local-history privacy.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

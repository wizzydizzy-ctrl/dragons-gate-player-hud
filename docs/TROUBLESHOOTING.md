# DGHUD Troubleshooting

This guide covers DGHUD **v0.4.81** including the [quiet character refresh](#the-character-refresh-seems-delayed).

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

Start with the smallest action that matches the problem. A data refresh is safer and faster than a package update, and a reload is safer than removing a package.

## Skill rates with the mapper off

**Character Insights** can save skill progress with the mapper disabled. In **Character Insights → Summary**, turn **History** on. Run `skills`, practice a skill, then run `skills` again. The HUD counts the decrease in uses left at the same skill level. After the next login, check **Lifetime**. The session counter starts over at login.

If you see **History paused**, leave the profile open and keep the mapper in your preferred state. The HUD checks again at the next one-minute save when it cannot inspect the data folder or a backup or temporary file. Leave History on if it was already on. Switching it off can discard unsaved progress.

- If lifetime history was already loaded, the HUD keeps pending skill counts in memory and retries the save. Check the **Lifetime** column and whether the warning clears.
- If history never loaded, the session counters still work. After access returns, saved skill rates start from the next confirmed skill reading. Earlier session-only progress stays separate.
- If the warning mentions an interrupted save, keep the existing files in place. Never delete the data folder to clear a warning.

If the warning persists, share the exact message, operating system and Mudlet version with support. No account information, folder path or profile archive is needed.

## Quick decision guide

| Problem | First action |
| --- | --- |
| One character panel is stale or empty | `dghud refresh` |
| PRIVATE and LINK both show shared links | Check the version beside OPTIONS, then `dghud update`; do not clear chat history |
| Layout looks wrong after resizing | `dghud reload` |
| Unsure whether an update exists | `dghud check` |
| A newer release exists | `dghud update` |
| Main HUD is missing or unhealthy | `dghud recover` |
| Map is wrong | `walkstop`, then open Map Settings |
| A feature failed and created a report | Options → Support → Send Last Debug Report |

## The entire HUD is missing

1. Make sure the affected Mudlet profile is active.
2. Close and reopen that profile once.
3. Enter:

```text
dghud recover
```

If Mudlet says that command is unknown, install the independent recovery companion:

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-player-hud/releases/latest/download/DGHUDRecovery.mpackage")
```

Then run `dghud recover` again.

Do not delete the profile or `DGHUDData` folder as a first response. They contain saved settings, chat, and map collections.

## Commands or a character description appear during a background refresh

Type `info` yourself to see the full report. A background refresh hides the reports it requested, but a command you enter during that refresh takes priority and can leave both replies visible.

If lines such as `[sent] tac` keep appearing, open **Options → Refresh Settings** and select **Turn all off**. Wait for any current replies to finish. When you see **Manual only**, check whether the lines stop. To resume, choose an interval and turn **Login** on. A separate script that prints sent commands directly to the console can bypass the HUD’s line filters.

Send Wizzy the full session log privately, with the time of the issue and your Mudlet and HUD versions. Remove passwords, account details and private conversations first. Keep the original line breaks around the problem.

## The HUD is visible but one panel is blank

Run `dghud refresh` once. To see a single report, type its command manually. Your results stay visible.

| Panel | Game command |
| --- | --- |
| Skills | `skill` or `skills` |
| Tactical ranks | `tac` |
| Combat | `stat` or `status` |
| Inventory | `inventory` |
| Roundtime | `delay` |
| Identity, needs, vitals fallback and characteristics | `info` |
| Faith and favors | `info religion` |
| Prepared spells, shortcuts and cast counts | `info runespells` |
| Elemental rune weaves | `info magick` |

The HUD syncs the game clock automatically. Type `time` to see the full reply.

DGHUD generally keeps the previous valid value when a response is incomplete. Rune requests intentionally clear the old rune variables and list first, then repopulate them when the elemental table ends or the final prompt arrives. Renewal shortcuts still require a complete, validated response before sending commands.

Dragons can use `shoprenewmissing` without a class starting with v0.4.59. If `shoprenewmissing` skips a rune, it may be full or its maximum may be unknown for this profile, character and class. To teach the HUD, renew the rune normally and wait for the [post-renewal check](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts). There is no default cap.

If `shoprenewall` rejects normal modifier or shape output, update to v0.3.100 or newer and try again after login refresh finishes.

`trainall` skips **Brawling** and **Dodging** even at zero uses. If it trains either skill or a skill with uses left, disable any older personal alias for the same command in Mudlet's Aliases editor. DGHUD's shortcut trains only zero-use skills and cannot stop a separate alias's timers.

Skills are an exception: a complete skill table ending in blank lines is saved on the next UI tick, without waiting for another prompt. Commands still depend on the game sending the response; DGHUD cannot show fresh results before they arrive.

## Autoroller Presence or Luck says OFF but still requires a rank

Update to **v0.3.101** or newer, open **OPTIONS → AUTOROLLER**, enter `off` for the unwanted minimum, and **SAVE**. The update also honors an already-saved explicit OFF rather than restoring its old Voice or Appearance target.

For a command-line alternative, use `rr set PRE off` for Presence or `rr set LUK off` for Luck, then `rr show` to check the saved minimums. Do not use `1` as a substitute for OFF: in **MY MINIMUMS + AUTO**, rank 1 still participates in placement and can consume a higher pool value.

## A `skill` command repeats at the login menu

DGHUD runs its timed checks only while a character is active in the game world. It sends no refresh commands at the character-selection menu. Open Mudlet's **Timers** editor and check for a separate personal `skill` timer, especially one set to **59 seconds**. Deactivate only that timer, then **Save Profile**. Keep your other timers, triggers, aliases, and packages intact. If it still repeats, report the timer names and when it happens. Do not share passwords or your complete profile.

## Filtered skills leave a blank gap or seem stuck

1. Run `dghud check` and update if your installed version is older than **0.3.89**.
2. Wait for the current refresh or skill request to finish, then enter `skill bite`, `skill weapons`, or another filter once.
3. Use `skill` or `skill all` for the complete list again. The sidebar always keeps every captured skill.
4. If a gap remains on v0.3.98, send a report with the command, filter and formatting toggles, whether you were reading scrollback, and a screenshot of the window.

The fix refreshes hidden-row edits locally. You should not need to send Enter or another game command just to make the blank area disappear.

## Skills, inventory, or runes do not scroll

- In the [combined layout](HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar), select **Skills** or **Runes** below Inventory, then put the mouse over the list itself, not its title or surrounding card. Both lists keep updating while hidden; switching tabs sends no request.
- Use the vertical bar on the right for more rows.
- Use the horizontal bar at the bottom for long names or hidden columns.
- Try **OPTIONS → DISPLAY & INPUT → HUD TEXT: Small** if the window is narrow.
- The existing **INV**, **RUN**, and **SKL** compact tabs are a fallback only when a short or narrow window needs them for readable space. At compact widths they appear above the chatbox. Inventory's Equipped, Carried, Backpack, Damaged and Repair sections remain available. If the window is exceptionally short, enlarge it vertically to restore the optional list strip; the game console is kept visible first.

The lists retain all parsed rows even when only part of the list fits. In the combined layout, **OPTIONS → SKILL DISPLAY → COMBINED SKILLS / RUNES OFF** restores separate Skills and Runes boxes without changing fonts, sorting, colors, column alignment, or scrollbars. The preference and selected combined-card tab are remembered per profile through updates, restarts, and character changes.

## Text wraps differently after resizing

DGHUD calculates wrap columns from the actual main-display and chatbox pixel widths while **OPTIONS → DISPLAY & INPUT → AUTO MAIN WRAP** is on. Turn it off if you want Mudlet's profile preference to control the main game window instead. Chatbox wrapping remains responsive either way.

For automatic wrapping, run:

```text
dghud reload
```

If the main console still appears unusually narrow or wide, resize the window by a small amount to fire Mudlet's resize event. Run `dghud layout` and include that safe output with a support report if it remains wrong. Its wrap field reports `automatic` or `manual`.

## A panel disappears in a small window

This can be normal responsive behavior. Optional Equipment hides before essential content, and the side rails hide in compact mode. Inventory, Runes, and Skills remain available as tabs above the chatbox.

Try:

1. **HUD TEXT: Small**;
2. a slightly taller or wider window; and
3. `dghud reload`.

The panel data is not deleted.

## Character Insights darkens the screen

Version 0.4.12 raises the panel, its tabs and its list above the dimmed background. Use `dghud insights combat` to open Combat directly. Clicking outside leaves the panel open. Press **Close** to dismiss it.

## The character refresh seems delayed

**Queue full** means the game rejected a command. If it keeps appearing, pause any scripts sending repeated commands and let the queue drain. After a short gap DGHUD resumes in small groups. You can leave your chosen refresh interval in place. A manual `skill` command needs a complete reply to update the sidebar. If the game rejected it, try once more after traffic slows. Check **Refresh Settings → Reports** for the age of the last successful reading.

If you see **No TAC ranks while hidden**, the other reports finished. The HUD leaves earlier ranks marked stale. Type `tac` to check again when visible. A prompt alone does not tell you who is in the room. You can use **Refresh Character Data** immediately after a prompt-only reply.

After login or **Refresh Character Data**, look for a green `[DGHUD] Refresh completed.` in the main display. DGHUD checks all eleven replies before confirming. A red message identifies a failed command, missing data or a timeout. Run `dghud refresh` to retry.

For automatic checks, open **OPTIONS → Refresh Settings**. The counter shows how many requested reports updated. A countdown shows the next scheduled check. **Busy** means a walk, a quick command or another request is still in progress. Once it finishes, the HUD can resume without sending a backlog.

**Resting** pauses automatic checks, including tactical and delay checks. They resume when you see `You stir from your rest.` If a check is overdue, only one refresh runs. You can still type commands yourself.

Background checks skip these notices. DGHUD hides extra `>` prompts it can match to its own reports, including room and health prompts between automatic replies. After a full background refresh with ten matching health prompts, the HUD can also hide one identical final prompt. Changed vitals, typed commands and the final health prompt after login or manual refresh stay visible. If you act during an automatic refresh, DGHUD continues to hide standalone `>` prompts from newly recognized background reports. It leaves your action results and health prompts visible. If you request the same report yourself, you may see extra prompts while the replies overlap.

DGHUD sends the [eleven commands](DGHUD_GUIDE.md#what-happens-after-character-login) together at character login and on `dghud refresh`. It hides only recognized refresh replies. Unrecognized lines and interleaved messages stay visible. Only at login does `who all` show the roster once after the group.

Check **Options → Refresh Settings**. Choose an interval and make sure the report you need is on. Movement, combat or another request can postpone a background check. Try `dghud refresh` for a full update.

If an equipment line or drug timer appears repeatedly, type `status` once and compare. The automatic reader recognizes indented items under **Equipment Readied** and timers that omit seconds. Your manual report, loot, healing, fatigue notices and unrelated game messages stay visible. When ownership is unclear the HUD leaves the line visible.

## Roundtime is stuck

DGHUD counts down locally once per second. Printed action delays can accumulate, including double attacks and fumbles; GMCP snapshots are reconciled to reduce duplicate counting. A repeated unchanged GMCP value does not restart the bar.

In addition to the grouped `delay` command, DGHUD can check the remaining time after a burst of printed delays. Only a proven HUD-requested, isolated response is hidden. Manual `delay` results and ambiguous overlapping replies stay visible. These extra checks pause during character refreshes, updates and autorolling, and after a failure or timeout.

If the bar looks wrong, enter:

```text
delay
```

Compare `You have ... second(s) remaining!` with the bar. The manual response also corrects its countdown. If they still differ, send that exact reply and the preceding action/delay lines through Support. A GMCP dump can contain an older snapshot even while the HUD's local timer counts down normally.

## Standing or sitting is missing

Posture begins unknown. DGHUD does not assume that a character starts standing.

Use a normal posture command and wait for a confirmed game message such as:

```text
You stand up.
You sit down.
You lie down.
```

Lying, falling unconscious, or passing out is represented under the sitting/not-standing state. General lines such as `You are thrown off balance!` do not change posture.

## Game time is wrong

Check **Options → Refresh Settings → Game Time**. Login and `dghud refresh` always request the time, even when scheduled updates are off. If the clock is blank or seems wrong, request a visible reading with

```text
time
```

DGHUD recognizes the current month-name format, for example `Today is the 59th day of Majus in the year 362. The time is 4:29.`, and the older `It is now ...` format. Real Time comes from the computer's local clock and timezone, not the server's timezone line. Day/Night uses the configured game-time boundaries (6 AM and 8 PM by default), not a measured sunrise/sunset event.

## Colors do not appear

Check the current states:

```text
dghud colors status
```

Turn on the master and relevant feature:

```text
dghud colors on
dghud colors illumination on
```

Color matching uses specific safe wording. If a new game line remains uncolored, submit the exact copied line, not only a paraphrase.

## My map looks wrong after an update

If your map is blank or looks wrong after an update, open **Options → Map Settings → Map → Reset to World Map** or type `dghud map world reset`. Choose **Reset Map** to confirm.

DGHUD saves and verifies your current map, turns mapping on and opens a fresh copy of the included World Map. Your edits stay on the previous copy under **Options → Change Map → My Maps**. To reopen your existing World Map without creating another copy, choose **Use World Map**.

If the backup cannot be verified, leave the profile open and check **My Maps**. Avoid clearing or deleting maps.

## “This map includes rooms outside DGHUD”

Version 0.4.0 blocked switching if it found even one room it did not manage. On v0.4.1 or later, finish moving and enter `dghud map world use`. To return, choose **Options → Change Map → My Maps**, select the original map and click **Use**.

If the backup cannot be verified, leave the map open. Do not delete any rooms or change ownership tags. Use `dghud map world preview` for a read-only view and report the exact warning.

## I can’t resize Large Map or find search

Run `dghud check` and update to v0.4.3 or later. Open **↗ Large Map**. In the separate window, drag the green right or bottom edge, drag the gold lower-right corner, or use **Smaller** and **Larger**. If search is hidden, click **Larger** (or **More**) until it returns. If the map opens inside Mudlet, the separate window was unavailable. You can keep using the map there.

## Map movement creates an isolated room or wrong submap

1. Stop any route with `walkstop`.
2. Run `dghud mapstatus` and note the latest error.
3. Check **Map Settings** special-travel toggles.
4. Remember that changing a special-travel toggle affects newly discovered transitions; it does not relocate rooms already saved.
5. Delete only the affected current map or room when possible instead of clearing everything.

See [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md).

## Map cleanup refuses to run

DGHUD blocks cleanup when it cannot prove ownership, current-room state, inbound exits, or movement safety.

- Stop automatic walking.
- Wait for any movement or special transition to finish.
- Make a fresh preview.
- Confirm within 30 seconds.
- Do not try to reuse an old token.

There is no force option. Submit a mapper diagnostic if the ownership or safety error persists.

## A shared map does not appear immediately

Sharing submits a map for validation and owner review. Submission success is not the same as publication. The map appears in the public catalog only after it is approved and the catalog is rebuilt.

Use **FIND SHARED MAPS** again after approval. Search by map name or creator.

## Update says the installed version is current

This is expected:

```text
[DGHUD] Version ... is already up to date.
```

The updater correctly skipped reinstalling the same version. Use `dghud refresh` when you wanted to refresh character panels.

## Update download times out

- Check that normal internet access is working.
- Wait a minute before trying again.
- Use `dghud check` first.
- Do not start overlapping update attempts.
- Keep automatic updates off if the connection is unreliable.

If the running HUD remains healthy, continue playing and send the generated diagnostic later.

## An update reports a health-check or activation failure

The updater should retain or restore the prior working HUD when the newly registered package does not become healthy.

1. Wait for Mudlet to finish saving.
2. Close and reopen the profile if the interface is unresponsive.
3. Run `dghud recover`.
4. Send the last debug report after recovery.

## Update stopped safely and mentions differing personal-data copies

Stop the autoroller and enter `dghud safe update`. If Mudlet reports an unknown command, install the migration bridge from the [safe-upgrade instructions](UPDATES_AND_RECOVERY.md#update-stopped-safely-run-the-safe-upgrade-bridge). Do not delete the differing files or manually uninstall to get past the check. The bridge preserves conflict copies before retrying the verified update.

## The autoroller does not continue

Use:

```text
rr status
rr show
rr stats
rr last
```

The **Waiting** line from `rr status` explains the immediate pause, and `rr show` verifies all saved settings. Then review the [Autoroller troubleshooting section](AUTOROLLER.md#troubleshooting). The most common causes are a reached target, maximum-roll cap, player command cancellation, unrecognized creator prompt, or a second roller conflict.

## A normal command behaves differently with DGHUD

DGHUD handles the documented `dghud ...`, `rr ...`, walking, and local `skill` filtering commands. With **SKILL FILTERS ON**, skill filters request the normal game table. To send native arguments such as `skill Rath` unchanged, choose **OPTIONS → Skills & Runes → SKILL FILTERS OFF → Save**. Bare `skill` still refreshes your complete sidebar; **MAIN SKILLS** controls formatting separately. The filter choice survives reloads and updates. DGHUD does not intentionally create broad aliases for unrelated game commands.

If a command such as `lay hands` works only with different capitalization, inspect personal Mudlet aliases and triggers first. Disable them one at a time in an isolated profile before attributing the behavior to DGHUD.

## Send a useful report

Open **OPTIONS → SUPPORT** and submit the newest privacy-safe report. In a feedback description, include:

- what you expected;
- what happened;
- the exact command you entered;
- the exact DGHUD error line;
- Mudlet version and operating system;
- window resolution or size for a layout problem; and
- repeatable steps.

Never include a password or other account secret.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

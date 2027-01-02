# DGHUD Options and Display Settings

This guide covers DGHUD **v0.4.81** including the [quiet character refresh](#refresh-character-data).

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

The **OPTIONS** button is at the far left of the header. The current DGHUD version is shown beside it. The menu groups related controls under **Character**, **Skills & lists**, **Display & chat**, **Maps & controls**, and **Help & updates**.

## Finding a setting

Open **Options** and choose a window. **Refresh Character Data** and **Large Map** still open directly.

| Choose | What you can change |
| --- | --- |
| **Display & Input** | Text size, automatic wrap, input alignment, visibility status and Mudlet’s starter panel |
| **Skill Display** | Format the main skill list or combine the sidebar lists |
| **Skills & Runes** | Skill filters, sort rules and quick commands |
| **List Order & Pins** | Choose Skills, Runes or Spells. Pin favorites and arrange each list by character. |
| **Movement & Routes** | Show the compass and GO buttons or avoid known fall risks |
| **HUD Updates** | Check your installed version and turn automatic updates on or off |
| **Refresh Settings** | Set the timer and profile, choose reports and check recent refreshes |

**Display & Input**, **Skill Display**, **List Order & Pins**, **Movement & Routes** and **HUD Updates** save changes as you make them. Use **‹ Options** or **‹ Back** to return to the menu. **Close** takes you back to the game. These windows open inside Mudlet.

In **Skills & Runes**, scroll through the settings and use **Save** or **Cancel** at the bottom of the window. In editors with a Save button, closing with **×** discards unsaved edits. Chat changes take effect immediately.

## Account Info

Open **Options → Account Info** to see characters across accounts used in this Mudlet profile. The roster combines the character selection lists with names already saved in Character Insights. Race and class fill in as the game reports them when you play. No account usernames or passwords are stored by the roster.

**In game** marks the active character. **No recorded timer** means the HUD has no confirmed return time for that character. Each timed entry shows the skill being trained or **Death timeout**, your computer’s local return date and time, and the time left. Characters due back soonest appear first. When a timer ends, the character’s row turns bright green and shows **READY TO PLAY**. The heading counts ready characters. Choose **Ready** to see expired timers and repairs marked **Ready for pickup**. Repairs never increase the character count. The HUD keeps the character marked ready until you enter the world or the server reports a new return time. Returning clears the timer and keeps the character on the list.

**All**, **Timers**, **Ready** and **Overview** use the same layout. Look for race in blue and class in purple beneath the character name. The first line on the right shows the skill, levels and full lesson length. The second shows the countdown in mint and the return time in your local time zone.

| Character | Training |
| --- | --- |
| **Ash Rivers** | Training - First Aid - Level 12 > 13 - 4 hours |
| Monitanian - Fighter | 3h 24m left - Sat Jan 2 2027 17:09:16 EST |

Learning a new skill shows **Level 1**. On a narrow screen, the training details move below the name and race. Scroll sideways for unusually long entries.

The HUD uses your latest personal skills report for the starting level and the trainer’s real-time estimate for the total. If automatic refresh is off, run `skills` before you train. Older timers keep their return times. Details the HUD never saw stay blank.

DGHUD saves the real-world return time from the game’s out-of-play message after training or death. A death without a timed lockout and an instant lesson leave the list unchanged. Switching characters or restarting Mudlet keeps the list. No extra game commands are sent.

If you start a new lesson on another device, choose the character and try to enter the game in Mudlet. If the server gives a future return time after the old timer expired, **Ready** changes to **Out until** with the new date and time in your local time zone. The HUD clears the previous skill, level, duration and reason. If the original timer is still running, a corrected return time keeps the known details.

### Looking up a character while offline

Select a name to open the character’s saved details in a popup like Character Insights. **Previous** and **Next** change characters and keep the same tab open. **List** returns to the roster. Use **Timers** to see all timed returns or **Ready** to see expired timers.

| Tab | What to look for |
| --- | --- |
| Overview | Last exit, room name and number when known, coins on hand, vitals, food, water, stance, combat ratings, religion, attributes and recorded lifetime totals. |
| Skills | The last observed levels and uses left. Green marks zero uses. Some skills cannot be trained yet. |
| Inventory | Equipped and carried items, slots, weight, backpack contents and damaged or broken gear. |
| Magic | Prepared spells, aliases, casts and rune weaves. |
| Banks | Each teller balance by room, the last box inspection and up to 25 later box deposits or withdrawals by that character. |
| Repairs | Outstanding orders, pickup times in local time and shop locations. |

The HUD saves confirmed readings as you play. **Waiting for** means that report has not been seen yet. An empty report replaces the previous list. A character you have not played since this feature was installed may show only timers and existing history. Run the usual commands while playing that character to fill gaps, including `SKILLS`, `INVENTORY`, `INFO RUNESPELLS` and `INFO MAGICK`. A disconnect can leave only the last observed room. Check the local dates before relying on older readings.

On **Banks**, select a room to see only that branch’s readings. **‹ Banks** returns to the branch list. Spur and Treehaven may share a box. Compare the inspection dates before relying on the contents. Rathan and all other locations keep their own records, even if their room names are identical.

At a bank, ask the teller for your balance or make a transaction. Request your safety deposit box, open it and use `look in box`. Inspect it again after moving items for the latest complete list. Deposits and withdrawals are shown separately until the next inspection. Branches may share a balance, so adding the figures can overstate your savings.

**Character Insights → History** controls saving new character details. With History off, new readings stay in that session and previously saved details remain on disk. The profile roster and existing return and repair reminders work independently. Anyone with access to this Mudlet profile can see its saved characters. Characters sharing a first name use the same record.

### Account tools

**Options → Account Info** opens your profile roster. Looking at a character here leaves the character you are playing unchanged. The HUD never suggests or performs exchanges between characters.

| Roster tab | How to use it |
| --- | --- |
| Find | Enter a few item words, such as `iron shield`, in the popup and press Enter. Cycle **Source** to narrow the results to equipped gear, carried items, inspected bank boxes or repairs. Choose a result to see the original record. The same item may appear more than once. |
| Timers | See training, death timeouts and repair pickups together in local time. Click **Return & pickup alerts** to cycle through Off, Visual and Sound. The default is Off. When enabled, reminders cover deadlines that pass while the profile is running. |
| Ready | Check what is already due, including deadlines that passed while Mudlet was closed. A due time is an estimate until the game confirms it. |
| Wealth | Check each character's coins on hand and dated teller readings. The HUD keeps branch readings separate because some balances may overlap. |
| Compare | Click **Left** or **Right** to switch the two characters shown. Compare their last recorded vitals, attributes and skill levels. A dash means no reading. |

For a shared safety deposit box, select a character and open **Banks → [branch] → Choose a shared box**. Choose another branch only if you know it serves that same box for this character. **Find** uses the latest inspection from the group. Each branch keeps its own original records and balance. **Separate this box** undoes the grouping. If the box changed, inspect it again for an accurate list.

Select a character, then click **Goals, gear, shops, hunts & sessions** between **Previous** and **Next**. On smaller screens the button says **Tools**. Choose **Details** to return.

| Tab | How to use it |
| --- | --- |
| Goals | Type `silver 5000` or `item leather mail` in the popup and click **Save**. Savings count only coins on hand. Equipment goals check this character's equipped and carried items. Click an item goal to remove it. While playing the character, select a skill to adjust its target level. |
| Gear | Choose two items from the same inventory. Compare weight, slot and damage labels. Where available, the active character also sees session accuracy, damage dealt or damage taken. Identically named items share combat samples. |
| Shops | Request `shop list` or `shop list all` at a shop. Search for an item to see observed unit prices in silver, lowest first for that item. **Listed** shows stock at the time of the visit. **Paid** comes from purchase receipts. Turn on **Save listings** with **History** enabled to remember future listings for this character. |
| Hunts | Click **Sort** to rank saved hunts by net silver per hour or the share completed without dying. Routes are grouped by starting room and kept separate from single-room hunts. Older records without death counts are excluded from the survival calculation. Check the sample size before relying on a ranking. |
| Sessions | Review the last 20 completed sessions for this character. Each entry shows the local end time, elapsed time, kills, deaths, damage, recorded spending and income in silver, skill uses, gains, stat increases, heals and equipment condition changes. |

**Preview route** is available for the character you are playing at supported saved locations. It checks the room number and name against the current World Map, then shows a route if one is available. Previewing a route never starts a walk. Searches and goals entered in the popup stay local.

## Character Insights

You can leave the mapper off. To track skill use rates, turn **History** on in the Insights summary and let the HUD see two complete personal `skills` reports at the same level. Use **Lifetime** after signing back in.

Open **Combat** and select **Psionics**, **Efficiency**, **Maintenance** or **Records**. [See how the HUD calculates each value](HUD_SCREEN_AND_CHARACTER_DATA.md#combat-measurements).

Open **Summary → Dashboard** to compare days, weeks, sessions and personal records. Choose **Skills → Training Assistant** to pin skills. In **Alerts**, click a mode or limit to cycle it. All alerts start off. See [Smart Alerts](HUD_SCREEN_AND_CHARACTER_DATA.md#smart-alerts).

### Practice panel

Open **Character Insights → Skills → Practice panel** (or **Panel** on a small screen). Pin skills in **Training Assistant**. Drag the header to move the panel. Click **Pinned** to see only confirmed ready skills, use the arrows for more pages, or choose **Edit** to change pins. The timer counts from the last practice reset. Close the panel with **×** or `dghud practice close`. Your timer keeps running and your pins stay saved.

Pace and estimated time use the same recent skill readings as Training Assistant. A dash means there is too little data. Stale readings stay out of the ready filter. The panel closes on character change or reload. Your pins stay saved.

## Hunting

Open **Options → Character Insights → Hunting**. Tracking starts off. Use the **Hunt** button to start or pause it and **Reset** to clear this hunt. Select **Finish & save** to keep it in **Hunt history**. See [Tracking a hunt](HUD_SCREEN_AND_CHARACTER_DATA.md#tracking-a-hunt).

## Mudlet UI

Open **Options → Display & Input**. The option is labeled **MUDLET UI** (or **MUDLET STARTER UI** in some builds). **OFF** means Mudlet's separate starter dock (extra map, chat, and vitals) is hidden; **ON** means it is shown. DGHUD defaults it off when no explicit show/hide choice has been saved, without touching the game-text window, command line, toolbar, or HUD mapper. Click the option to switch it. Mudlet remembers your choice across restarts and HUD updates. The extra dock may overlap the HUD when shown, but you can drag it by its title bar.

If that starter package is not installed in the profile, the option reports that it is unavailable and changes nothing. Mudlet's own `baseui show` and `baseui hide` commands still work; reopening OPTIONS refreshes the toggle's status.

## Chat Settings

Open **OPTIONS → CHAT SETTINGS → SHOW CHATBOX** to show or completely hide the top-center chatbox. It starts **ON**. Turning it **OFF** expands the main display without deleting history or stopping chat capture. You can reopen Chat Settings through OPTIONS even while chat is hidden. This preference survives character changes, restarts, and HUD updates.

The same window controls which sources appear in ALL, provides separate history-clearing buttons, and offers per-tab sound alerts. Under **SOUND ALERTS**, choose each tab's sound, turn it on or off, or click **PREVIEW**. Staff alerts start on; the other tabs start off. See the [Chatbox Guide](CHATBOX.md).

**CAPTURE OUTGOING CONTACTS** starts ON and records complete CONTACT requests only after a confirmed character session: named requests appear in PRIVATE and room/global requests in LINK. Turn it OFF to stop new outgoing records without deleting old history. Requests are not delivery confirmations and do not play self-alert sounds.

**LINK** automatically combines mental/ESP, room/global contact broadcasts, and Dragon, Psycian, and Secian links. **PRIVATE** holds whispers and one-to-one contacts, including outgoing named requests; these are not duplicated in LINK. There is no separate/combined setting. Individual source channels, Show in ALL choices, sounds, and history are retained. See [the LINK tab](CHATBOX.md#the-link-tab).

### Hide from main window

Under **OPTIONS → CHAT SETTINGS**, find **HIDE FROM MAIN WINDOW** below the height controls. Turn **WORLD** on to keep arrivals and departures in chat and out of the game window. Leave **SHOW IN ALL → WORLD** on if you want them in both chat tabs. The [Chatbox guide](CHATBOX.md#hide-from-main-window) shows all four combinations.

### Chatbox height

Use **CHAT SETTINGS → HEIGHT** for **Compact / Normal / Large**, **Smaller −20px / Larger +20px**, and **Reset Size**. You can also drag the chatbox's bottom edge and release to save a custom height. Chat remains aligned above the main display; shrinking it expands that display.

Sizing is saved per profile and survives restarts, character changes, and updates without altering chat history or other preferences. Custom requests are bounded to 80–600 pixels; short panes may display less to protect the main console, while remembering your request for a larger window. Reset Size restores Normal only. The right-side Skills / Runes and Inventory layout is independent. See [chat sizing](CHATBOX.md#resize-the-chatbox).

## Hidden / Visible

**OPTIONS → DISPLAY & INPUT → HIDDEN / VISIBLE** starts ON. It shows a compact visibility row below Food and Water, using confirmed self hide/reveal messages and own INFO. Unknown and stale observations are explicitly labeled. Turn it OFF to hide the row; the setting saves independently of other display choices. It does not enable periodic INFO requests. See [Visibility](HUD_SCREEN_AND_CHARACTER_DATA.md#hidden-visible-and-unknown).

## Keybindings

Open **OPTIONS → KEYBINDINGS** to enable or customize the number pad. Standard movement follows the keypad compass: 8 north, 9 northeast, 6 east, 3 southeast, 2 south, 1 southwest, 4 west, and 7 northwest. Numpad 5 sends `look`, `+` sends `up`, and `-` sends `down`. The remaining keypad keys are editable and begin blank.

On Windows, keep Num Lock on. On macOS, use the actual numeric keypad; the number row above the letters is not the keypad. DGHUD creates temporary bindings that it owns and removes only those exact bindings when it reloads. If a requested key is already assigned in Mudlet, DGHUD leaves its whole keypad set inactive and reports the collision instead of replacing a personal key. Saved choices are stored outside the package and survive updates.

## Help & Commands

**HELP & COMMANDS** opens a scrollable, color-coded command list.

- Green commands are normal tools.
- Red commands can remove HUD-owned package or map data and deserve extra care.
- **COPY** copies the complete command list so you can paste it into notes or a message.

The same panel opens with:

```text
dghud help
```

For more explanation than the in-game panel can hold, see the [Command Reference](COMMAND_REFERENCE.md).

## Map Settings → Travel

[Choose a route, save home and view recent trips](AUTOMAPPER_AND_MAP_LIBRARY.md#travel-settings-and-shortcuts). These controls apply immediately for the current character and map.

## Refresh Character Data

Refresh Settings lists the last successful group check in local time and keeps up to 20 recent results for this session. It can distinguish a room change during TAC, a manual command taking priority, an unrecognized rune row and a missing header. A retry of a single report leaves the group timestamp unchanged. A missing enabled report can retry once while idle. Rest, manual commands and room changes still take precedence.

After login or **Refresh Character Data**, look for a green `[DGHUD] Refresh completed.` in the main display. DGHUD checks all eleven replies before confirming. A red message identifies a failed command, missing data or a timeout. Run `dghud refresh` to retry.

**Resting** pauses automatic checks, including tactical and delay checks. They resume when you see `You stir from your rest.` If a check is overdue, only one refresh runs. You can still type commands yourself.

Background checks skip these notices. DGHUD hides extra `>` prompts it can match to its own reports, including room and health prompts between automatic replies. After a full background refresh with ten matching health prompts, the HUD can also hide one identical final prompt. Changed vitals, typed commands and the final health prompt after login or manual refresh stay visible. If you act during an automatic refresh, DGHUD continues to hide standalone `>` prompts from newly recognized background reports. It leaves your action results and health prompts visible. Your typed TAC and rune replies stay visible. When a prompt cannot be matched safely to a background report, it stays visible.

**REFRESH CHARACTER DATA** and `dghud refresh` run the same [quiet group of commands](DGHUD_GUIDE.md#what-happens-after-character-login) as character login. Neither reinstalls the HUD or repeats the login roster. The HUD syncs the game clock automatically. Type `time` to see the full reply.

## Refresh Settings

Open **Options → Refresh Settings** to choose how this profile checks character data. The window has three tabs. Your choices save immediately.

- **Schedule** sets the interval to 15, 30, 60, 120 or 240 seconds. The default is 60 seconds. **OFF** in this row stops timed checks, event checks and automatic retries. **Smart refresh** can reuse recent results and check changes early. Switching off Smart refresh alone leaves the timer running.
- **Reports** lets you skip individual scheduled checks, including **Tactical**. A full refresh still requests all eleven reports.
- **History** shows the last 20 checks. If TAC is missing, check whether your location changed, your own command took priority or the rank list was incomplete.

**Seeing extra lines or prompts?** Click **Turn all off** on any tab. When you see **Manual only**, the timer, Smart refresh and login checks are off. A reply already in progress can finish. Login checks include the refresh on profile reload and the visible `who all` on character entry. You can still type `tac`, `dghud refresh` or any other command. To resume, choose an interval and turn **Login** on. Enable **Smart refresh** if you want it.

**Report stray output to Wizzy.** Send the full session log privately, along with the approximate time, HUD version and what you were doing. Remove passwords, account details and private conversations first. The HUD does not send your log automatically.

In **Schedule**, click **Profile** to cycle through five schedules. Each respects your report switches and interval. The **Login** switch controls the separate full check on entry and reload.

| Profile | Reports checked at the selected interval | Less frequent reports |
| --- | --- | --- |
| Normal | All enabled reports | None unless Smart refresh can reuse a recent result |
| Practice | Skills, Tactical, Combat status and Roundtime | Inventory and Character every 3 minutes. Religion, spells, Game Time and runes every 5 minutes |
| Hunting | Tactical, Combat status, Inventory, Roundtime and runes | Skills every 2 minutes, Character every 3 minutes, Religion, spells and Game Time every 5 minutes |
| Minimal | Uses longer intervals for all reports | Skills every 2 minutes and other reports every 5 minutes |
| Adaptive | Depends on your recent actions | While idle, each report waits at least 5 minutes |

The HUD checks each report on the next scheduled tick after its wait. A longer interval you chose still applies. A busy character, a recent manual reading or Smart refresh can change the timing. A game event or a failed read can trigger a separate check.

**Adaptive** is optional. Click **Profile** until you see **Adaptive**. It keeps your saved interval. For example, at 60 seconds, combat prioritizes Tactical, Combat status and Roundtime. Training prioritizes Skills, Combat status and Roundtime. Shopping prioritizes Inventory and Rune weaves. Moving around prioritizes Tactical. The HUD pauses automatic checks during rest. After a pause the next check covers what is due without repeating missed checks.

**Backpack checks** can reuse a confirmed first backpack for up to two minutes when Smart refresh or Adaptive is on. A different weight, position in your inventory or a command that changes the bag can trigger a new check. A full refresh checks again even with the same weight. Looking inside a bag yourself stays visible and leaves the saved list alone.

**Reports** shows the age and next check for each reading. Open **History** for the activity, the number of report commands sent in the past minute, the percentage of complete groups and the average time for groups that returned. Failures, retries and queue warnings count from the start of your character session. A manual command that interrupts a group is excluded from the success rate.

**Queue full** means the game rejected a command. The first warning pauses automatic checks for five seconds. Further warnings during recovery require a two-second gap after the latest rejection. After repeated warnings, DGHUD tries one due report first. Once it succeeds, DGHUD can send up to three at a time, at least two seconds apart, for the rest of the 30-second recovery period. Manual replies stay visible.

**Reduced load** appears when DGHUD detects repeated slow redraws or delayed ticks. It combines short bursts of health and map updates on screen, delays drawing hidden lists and spaces out routine character saves. Each individual health reading still reaches the healing tracker. Full drawing speed returns after 12 seconds without further slowdowns.

**Sidebar indicators** sit on the left edge of the Skills, Tactical, Runes and Spells tabs and the first inventory tab. Green means confirmed, amber means overdue or stale, red means a check failed, blue means checking and gray means no reading yet. Hover for the age. Click the colored edge to request just that report, even with automatic checks off. The rest of the tab still switches views.

**Smart refresh** starts off. Turn it on to reuse recent readings and check religion and prepared spells less often. At the default interval, those two reports normally refresh every three minutes. A skill gain or a notice that a skill is ready can bring the next skill check forward. Practice target changes can trigger an early tactical check while the Tactical tab is open. These extra checks wait for you to be idle and respect the individual report switches.

Open this page in the world to see the countdown and the most recent automatic result. For example, **11/11 · 4s ago · Next 26s** means all eleven requested reports updated four seconds ago. **Busy** means another operation needs to finish. **Timeout** means the full response did not arrive.

Movement and combat can delay a scheduled check by up to three seconds. A walk, a quick command or a pending reply can hold it longer. DGHUD skips a report you requested in the last five seconds. Missed checks never stack up. Commands you type keep their visible replies. If two requests overlap and the HUD cannot tell which reply is yours, you may see both.

**Game Time** starts on for scheduled checks. Turn it off to keep estimating from the last reading between full refreshes. A profile with all scheduled reports disabled keeps them disabled.

The **Roundtime** switch controls scheduled `delay` requests. A separate check can still reconcile an action delay after combat.

## Automatic Updates

Open **Options → HUD Updates**. The button shows whether automatic updates are **ON** or **OFF**. The default is off.

When enabled, DGHUD checks for and applies a newer verified release after character entry, then refreshes character data. With updates off, DGHUD goes straight to the login refresh. Your selection is saved outside the replaceable package and is not reset by an update.

For the most predictable experience, leave this off and use:

```text
dghud check
dghud update
```

See [Updates and Emergency Recovery](UPDATES_AND_RECOVERY.md).

## HUD Text

Open **Options → Display & Input** and click **HUD Text** to cycle through the available sizes.

- **Small**
- **Normal**
- **Large**

It changes text in HUD cards and lists. It does not change Mudlet's normal game-console font.

Equivalent commands:

```text
dghud text small
dghud text normal
dghud text large
dghud text status
```

The setting is saved and survives updates.

## Movement buttons

**OPTIONS → MOVEMENT & ROUTES → MOVEMENT BUTTONS** starts **OFF**. Turn it on for the compass and the four travel buttons below the map. This choice stays with your profile. It leaves keyboard movement, keypad bindings and map controls alone. If space is tight, enlarge your pane to show the controls.

<a id="pinned-lists"></a>
## List Order & Pins

Open **OPTIONS → List Order & Pins** under **Skills & lists**. Check the character name, then choose **Skills**, **Runes** or **Spells**. If your list is empty, run `skills`, `info magick` or `info runespells` and reopen the tab. Changes save immediately. The sidebar updates now and the main display uses your order on the next complete report.

### Put entries exactly where you want them

1. Click **Pin** to bring a favorite to the top. Click **Pinned** to unpin it. All pinned entries appear before the rest of the list.
2. Use **↑** or **↓** to move one place. For a longer move, click the entry's name and then the name at the destination. You can use **Prev** and **Next** to reach another page.
3. Moving a row fixes it in that position. Click **Auto** to hold a row where it already is. Click **Fixed** to let it sort again. The numbers in this editor show list positions. Your skill and spell numbers stay the same.
4. Use **Fix current order** to hold every current row in place. **Clear positions** lets all rows sort again and keeps your pins and sort rules. Both actions ask you to confirm.

Positions count separately within the pinned group and the rest of the list. To move between groups, pin or unpin the entry first. For example, pin **First Aid** and **Shield Use** and move **First Aid** to the first spot. Set **Shield Use** to **Fixed** in the second spot. You can now sort the rest without disturbing those two. Newly learned skills fill available spots automatically.

### Sort the other rows

Click **Sort…**. Pick the first field and its direction. The second field breaks ties in the first, and the third breaks remaining ties. Choose **None** to stop at an earlier field.

| List | Available fields | Where the rules apply |
| --- | --- | --- |
| Skills | Level, uses left, name, number, ready to train, category | Choose **Main** or **Sidebar**. Use **Copy to main** or **Copy to sidebar** to match the two. |
| Runes | Weaves and name | Both displays. A rune has two fields, so there are two sort choices. |
| Spells | Casts, name, number, alias, alignment | Both displays. |

For example, choose **1. Level** high to low, **2. Uses left** low to high, then **3. Name** A to Z. Level 5 comes before level 4. Within level 5, a skill with 10 uses comes before one with 80. Skills with the same level and uses appear alphabetically.

Skill sort rules belong to the Mudlet profile. Pins, fixed positions and magic sort rules belong to each character in that profile. Skill pins are shared with **Training Assistant**. Dodging sorts last by default. You can move it manually, but it cannot be pinned or raised by `trainall`.

Keep **Main Skills** on for sorted, formatted skills in the main display. With it off, an unfiltered report keeps the game's layout and order. A filter like `skill combat` still shows only matching skills. DGHUD leaves incomplete or ambiguous magic reports alone. List preferences preserve spell numbers, aliases and counts, and leave the selection and order of quick commands unchanged.

## Combined Skills / Runes

**OPTIONS → SKILL DISPLAY → COMBINED SKILLS / RUNES** starts **ON**. Inventory and the shared **Skills / Runes / Spells / Tactical** card split the right sidebar evenly. **Skills** opens initially. Choose a tab to see its last report without sending a command.

Turn it **OFF** to keep Skills separate below the Runes, Spells and Tactical tabs. The layout and selected shared tab are saved per profile. Short windows may still use compact tabs. See [Right sidebar](HUD_SCREEN_AND_CHARACTER_DATA.md#right-sidebar).

## Main-window word wrap

In **Options → Display & Input**, **Auto Main Wrap** defaults to **ON**. In that mode, DGHUD recalculates Mudlet's main game-window wrap width whenever the window is resized so room text follows the usable center display.

Turn **AUTO MAIN WRAP: OFF** when you want to control Mudlet's main-window wrap manually. Once it is off, DGHUD stops changing that value during resizing, reloads, and updates. Set your preferred wrap normally in Mudlet's profile preferences; the OFF choice is saved outside the package and survives updates.

## Skill Settings

Open **OPTIONS → SKILLS & RUNES** for skill display/filter/sort choices and the **Quick Commands** switches. `shoprenew`, `shoprenewall`, `shoprenewmissing` and `trainall` each default **ON** and can be turned off independently. **Save** keeps your choices across restarts and updates; **Cancel** discards this draft. Disabling a running shortcut stops its remaining queue only after Save.

Each renewal shortcut requests fresh `info magick`. `shoprenew` renews runes below 20 weaves, `shoprenewall` renews every rune and `shoprenewmissing` renews only runes below a known maximum. Renew normally to teach the HUD each maximum. `trainall` can use the skills from your latest complete character refresh once if it is less than 60 seconds old. If the list is missing, stale or has changed, it requests `skill`. It sends `train raise <game ID>` for zero-use skills except **Brawling** and **Dodging**. The lowest level trains first by default. With DGCore TrainAll installed, `trainall order` switches the priority for the next run. Ties go to the lower skill ID, regardless of pins or display order.

At a shop or trainer, requests run one per second and can spend game resources. Use `shoprenewstop` or `trainallstop` to cancel. [Full command details](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts).

**SKILL FILTERS: ON/OFF** is a control in **OPTIONS → Skills & Runes**. It defaults **ON** when no choice is saved (the boolean `display.skill_filter`). ON enables the HUD's group and name-prefix searches. Turn it **OFF** and click **Save** to send native staff commands such as `skill Rath` to the game.

With filters OFF, every `skill` command with an argument—including `all`, `weapons`, `combat`, `utility`, and `train`—is sent unchanged exactly once, retaining casing and spacing. DGHUD queues no local search and does not reject these commands because a skill refresh is busy or the local display is unavailable. Bare `skill` still captures the complete sidebar list and follows **MAIN SKILLS** formatting. Filtering and formatting are independent: turning MAIN SKILLS off alone keeps enabled filters active.

Changes remain a draft until **Save**, which applies filtering, formatting, and both sorting tabs together. **Cancel** or dismissing the panel discards the draft. **Reset to Defaults** restores filters ON in the draft and requires Save. A failed Save keeps the active choice unchanged; a successful Save to OFF cancels old pending filters. The saved choice survives other display changes, character changes, reloads, updates, and cold starts.

### Show just the skills you want

With **SKILL FILTERS ON**, enter `skill` or `skill all` for the full list. To narrow one main-console response, use an exact group name or the beginning of a skill name:

- `skill claw` or `skill clawing` — Clawing.
- `skill bite` — Biting.
- `skill weapons` — Sharp, Blunt, Pole, Throw, and Missile Weapons, plus Biting, Clawing, Breath Weapon, Webbing, and Stinging; only skills you have are shown.
- `skill combat` — all possessed combat rows, including ready-to-train zero-use rows; green for zero uses, otherwise blue by default.
- `skill utility` — all possessed utility rows, including ready-to-train zero-use rows; green for zero uses, otherwise yellow by default.
- `skill train` — all zero-use rows (green by default), from either category. Display only; sends no game training command.
- `skill c` — all your skills beginning with C.
- `skill id` — all your Identify skills; `skill id weapon` narrows to Identify Weapon Quality.
- `skill s` — all your skills beginning with S.
- `skill ste` — Stealth, plus any future skill beginning with Ste.

Matching ignores case and accepts full names or shortened display names. `weapons`, `combat`, `utility`, and `train` are exact group names; other arguments are literal name prefixes, not regular expressions. Longer prefixes narrow the result. No matches produces a clear message instead of a blank list. Each command requests fresh data and saves every skill to the right-hand list, even though the main output is filtered. Your sorting, columns, and skill colors still apply when formatting is on; with formatting off, all filters still narrow the raw game output while keeping the original row format and applying pin priority. The filter applies to one response only. If character data or a previous filtered list is still loading, wait for it to finish and try again.

Combat and utility membership uses skill category regardless of remaining uses; train membership uses zero remaining uses. Customizing or disabling colors does not change membership. Zero-use combat and utility rows appear in their category group and in `skill train`; `skill weapons` and name-prefix filters still include their matching zero-use skills.

The separate **MAIN SKILLS** setting stays on by default and formats complete `skill` responses in aligned **Number / Skill / LVL / USES** columns. Turn it off to keep future responses in the game's original layout.

**Main Display** and **Right Sidebar** have independent [sort rules](#list-order--pins). Choose up to three fields and a direction for each. Both displays default to **Level** descending, then **Uses** ascending. Add **Name** ascending as the third field to put tied skills in alphabetical order.

Saving **Right Sidebar** ordering immediately reorders its existing skill rows. **Main Display** ordering applies to the next complete `skill` output; previously printed tables stay as they are. Filtering, formatting, and sorting choices are saved for the whole Mudlet profile and survive character changes, reloads, restarts, and HUD updates.

**Number** is the game's fixed catalog ID used for training, not a display rank. All captured skills remain visible; Category and Ready to train sorting only change their order.

Rows with **0 uses remaining are green**, combat skills are **blue**, and utility skills are **yellow**. Zero uses overrides the normal category color. Use **COLOR SETTINGS → TEXT STYLES → Skills** to change the three styles, or the **SKILL ROW COLORS** category to switch their coloring off without disabling the aligned layout.

Tables ending in blank lines update on the next UI tick without waiting for a later prompt. Sidebar skill rows keep their existing fonts, columns, colors, sorting, and scrollbars in either the combined card or separate-box layout. See [Skills](HUD_SCREEN_AND_CHARACTER_DATA.md#skills).

Each filtered request still asks the game for fresh skill data, so wait for that response; filtering cannot display a result before the server sends it. v0.3.89 fixes the leftover blank gap after rows are hidden and refreshes the visible tail locally without sending extra Enter prompts or pulling you out of scrollback.

## Align command input

Turn **OPTIONS → DISPLAY & INPUT → ALIGN INPUT: ON** to line up the command input's **left edge** with the main game display. It follows the window as you resize it. The input ends before Mudlet's native Search and status controls, which stay visible together on the right. Search remains on the right; this does not align the input to the full width of the main display. The default is **OFF**, and your choice survives updates and restarts independently of automatic word wrap.

This keeps Mudlet's native input, command history, current draft, and aliases. Turn the option **OFF** to restore the prior input stylesheet and compact-input preference, including the previous visibility of Search and status controls. Requires Mudlet 5.0 or newer.

### Mudlet 5.1.0 input safeguard

Mudlet 5.1.0 has a [reported command-line margin bug](https://github.com/Mudlet/Mudlet/issues/12351): the input can grow vertically when you begin typing. DGHUD does not apply its alignment margin on that version, including test builds that identify as 5.1.0. It restores the original input stylesheet and compact-input preference from its recovery record.

If your saved alignment choice is ON, **Display & Input** shows **ALIGN INPUT: ON (PAUSED)**. Hover over it for the explanation. Your ON choice stays saved; click the button to explicitly choose OFF if you prefer. Resizing, reloading, or updating cannot reapply DGHUD's margin while the compatibility pause is active. If restoring the native input fails, DGHUD reports that failure and keeps the recovery record for another attempt.

Alignment also pauses if Mudlet's version cannot be read safely or is older than 5.0. Current compatibility policy permits 5.0.x and versions 5.1.1 or newer; this is not a claim that every future build has been GUI-tested. Default alignment remains OFF. The safeguard does not read, clear, or resend your typed text, history, or aliases.

## Color Settings

**COLOR SETTINGS** opens individual toggles for room titles, exits, currency, races, professions, travel objects, combat warnings, recovery, spell threats, discoveries, and illumination.

The **CUSTOM WORDS/PHRASES** section lets you add, edit, or delete your own literal text matches. Each one can have its own text color, background highlight, bold, underline, and on/off choice. Saved entries stay with your Mudlet profile across character changes and HUD updates.

You can save up to **1,000** custom entries. **TEXT STYLES** also separates travel objects, other room objects, and the `is here` / `are here` wording, so each can use a different color.

All highlights are enabled by default. Turning a highlight off changes only DGHUD's coloring; it does not suppress game text.

See [Color Highlighting](COLOR_HIGHLIGHTING.md).

## Map Settings

**Change Map** opens your maps and the included World Map. **Large Map** opens a separate window when supported. Use **Smaller** and **Larger** to resize the window and **−** and **+** to zoom. See [Choosing a map](AUTOMAPPER_AND_MAP_LIBRARY.md#choosing-a-map).

> 6,552 rooms across 32 areas. World Map layout and labels are in large part from the Merlin Client starter map, mapped by Daemon. Used with permission. See [merlinclient.com](https://merlinclient.com/).

To recover a blank or incorrect map, choose **Options → Map Settings → Map → Reset to World Map** and confirm with **Reset Map**. This turns mapping on, keeps your current map under **My Maps** and opens a fresh copy of the included World Map.

Open **Options → Map Settings** and choose a tab.

- **Map** lets you choose a map, open the Map Library, turn mapping on or off, set embedded map height and adjust timeouts for walking and special exits. Native zoom settings appear only when using the native mapper. On the World Map use **+** and **−** or scroll over the map to zoom.
- **Tools** lets you name areas, create separate submaps for selected types of travel and clean up your map. Separate submaps start off for all types of travel.
- **Insights** ranks the current character’s completed autowalk destinations and the steps from your current room. Click a room to preview it or click **☆** to pin it to the Large Map. You can also open this tab directly from **Options → Map Insights**.

Choose **Save changes** on Map or Tools to keep edited settings. Favorites save immediately for this character and map.

Map cleanup and replacement actions use previews and confirmations because they modify DGHUD-owned map data.

See [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md).

## Autoroller

**AUTOROLLER** opens all roller settings and controls in one place. You can set score targets, per-characteristic minimums, arranged-pool rules, safety limits, delay, output, and logging without editing a script. Use **WHAT IS IT WAITING FOR?** if rolling appears paused, and **SHOW SAVED SETTINGS** to verify the active configuration.

Open **OPTIONS → Autoroller** for rolling targets, minimums, arranged-pool behavior, and the live session breakdown. Scroll within that same window to **ALERTS**; there is no separate Alerts tab.

Choose **Three-Tone**, **Chime**, **Alarm**, **Horn**, or **CHOOSE WAV FILE…** for a personal sound. Use **PREVIEW**, **STOP PREVIEW**, and **VOLUME (1–100)** before clicking **SAVE**. Defaults are sound ON, Three-Tone, volume 75, and repeating alerts OFF. **REPEAT ALERT** gives reminders about every ten seconds, waits for longer sounds between plays, and stops after five minutes. Mudlet and system mute still apply.

The target-hit notice remains visual even when sound is off. **DISMISS / SILENCE** does not accept or discard the roll; you finish character creation manually. Custom sounds stay local, must be normal PCM or IEEE-float WAVs of at most 10 MiB and 60 seconds, and are copied outside the replaceable package. Preferences survive character changes, restarts, and updates; old notices and reminders are cleared on character exit and HUD shutdown. See [the Autoroller Guide](AUTOROLLER.md#completion-sounds-and-reminders).

Read [Autoroller](AUTOROLLER.md) before using it during character creation.

## Support

**SUPPORT** provides:

- **Feedback & Requests** for a detailed suggestion or feature request; and
- **Send Last Debug Report** for the newest privacy-safe diagnostic created after a DGHUD failure.

These submissions do not require a GitHub account or browser. See [Support, Privacy, and Saved Files](SUPPORT_PRIVACY_AND_FILES.md).

## Resizing and responsive behavior

DGHUD recalculates panel sizes, font-aware spacing, chat wrapping, list scrollbars, map height, and resource bars when the Mudlet window changes size. Main game-console wrapping also follows the window while **AUTO MAIN WRAP** is on.

Mudlet MultiView uses the size of each profile pane. Combat sits below the character details on the left. Its fields stack on narrow panes. Scroll the lists on the right to see longer names and columns.

In a very short window, Inventory keeps room for readable item rows. If the money and carry summary cannot fit below the list, it moves inside the list: scroll to the bottom to see it. It returns to its fixed position when you make the window taller.

Wide and medium layouts give each side panel about 17 percent of the window. Compact panes share a single tab strip across Inventory, Runes, Spells, Skills and Tactical. In exceptionally short windows, enlarge the pane to bring the strip back.

If something disappears after resizing:

1. Enlarge the window slightly.
2. Try **HUD TEXT: Small**.
3. Run `dghud reload` once.
4. If the problem remains, send a report through **OPTIONS → SUPPORT**.

For a layout problem, also enter `dghud layout` and include its privacy-safe output. It reports the chosen breakpoint, window and panel measurements, list mode, font sizes, wrap width, and short view compatibility ID without exposing character or game content.

Hidden optional panels have not been erased. They return when enough space is available.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

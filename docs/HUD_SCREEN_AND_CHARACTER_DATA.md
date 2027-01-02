# DGHUD Screen and Character Data

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

This guide covers DGHUD v0.4.82 including the [quiet character refresh](#refreshing-information).

DGHUD combines live GMCP information with complete responses to ordinary Dragons Gate commands. GMCP is preferred when the same value is available from both sources.

## Header

The header contains:

- the **OPTIONS** button;
- the installed DGHUD version;
- **DRAGONS GATE**;
- STR, INT, WIS, DEX, AGI, CON, CHA, WIL, PRE, PER, and LUK;
- your computer's local real time; and
- synchronized Dragons Gate time with **Day** or **Night**.

The HUD syncs the game clock automatically. Type `time` to see the full reply. Between readings, DGHUD estimates game time locally at twice real speed by default. It labels 6:00 AM through 7:59 PM as Day and 8:00 PM through 5:59 AM as Night.

## Main display and command input

Open **Options → Display & Input** to find **Align Input** just below **Auto Main Wrap**. Its tooltip describes **Align input with main display (left edge only)**. Input alignment is optional and off by default; click the row to turn it on or off. When on, Mudlet's main command input follows the main display's left edge as the window is resized. The input ends before the native Search and status controls, which stay visible together on the right. Search remains on the right; the input is not aligned to the full width of the main display.

Your normal native command input remains available with the same draft, command history, and alias behavior. Turning alignment **OFF** restores the previous input stylesheet and compact-input preference, so the Search and status controls return to their previous visibility. Your alignment choice survives updates and restarts.

Input alignment is independent of **AUTO MAIN WRAP**, which controls line wrapping in the main display.

## Right sidebar

**Inventory** occupies the top of the right sidebar. Use **Equipped**, **Carried**, **Backpack**, **Damaged** and **Repair** to check your gear and pickup times. Money and carry totals remain visible. Below it, **Skills**, **Runes**, **Spells** and **Tactical** share a second card. The two cards share the full height evenly. **Skills** opens first unless you have saved another choice.

Click a tab to see the latest captured list. Switching tabs sends no game commands. Use `skill`, `info magick`, `info runespells` or `tac` to update a specific list. Manual output stays visible in the main display.

**OPTIONS → SKILL DISPLAY → COMBINED SKILLS / RUNES** defaults to **ON**. Turn it off for a separate Skills card below the Runes, Spells and Tactical tabs. The layout and selected shared tab are saved per profile.

Short windows use compact tabs, labeled **INV**, **RUN**, **SPL**, **SKL** and **TAC** when space is tight. Scroll to see long names and additional rows. In the shortest layouts the Inventory totals scroll with the items. Enlarge the pane if there is too little space for the tabs. Each Mudlet MultiView pane adjusts independently.

## Character Insights

### Combat measurements

Under **Character Insights → Combat**, click a heading to open its details. Click it again to return. **Session**, **Since Reset** and **Lifetime** select the period for measurements. **Records** compares the character's history and current session.

- **Psionics** groups attempts by ability, Psionics level and stance. Focus rate divides paid casts by paid casts plus explicit concentration failures. Dead targets and unresolved attempts stay separate. Overlapping casts can remain unresolved. Spending PSI alone gives no hit or damage information.
- **Efficiency** pairs measured damage with an attack delay or a nearby fatigue drop. Healing per roundtime second uses matched self-heal estimates and delays. Time in roundtime counts overlapping seconds once. Low-energy recovery measures the time to the first observed fatigue gain within 90 seconds of an insufficient-energy message. Skill uses per 100 attacks can include practice outside combat. Weapon results are grouped by stance and recognized creature. Unknown targets appear as **Other**.
- **Maintenance** shows confirmed repair counts and fees. After three observed changes from intact to damaged or broken in the same slot, the HUD estimates remaining hits from the average incoming hits before damage. An inventory gap longer than five minutes interrupts a reading. Treat estimates as a reminder to check gear.
- **Records** shows the highest measured damage, largest uncapped self-heal estimate, best net hunt, fastest observed skill progress and longest survival in signed-in time. Block percentage includes full and partial shield blocks, excludes misses and requires 25 incoming hits in one session. Skill pace requires five uses of that skill over a session of at least one minute.

With **History** on, open **Account Info**, select the character, then **Tools → Sessions** to review completed sessions. A HUD update in the middle of play continues the same session. Net silver uses observed pickups and sales minus priced expenses. An unreadable receipt or missing observation can leave a gap. The HUD cannot reconstruct sessions from before tracking started.

Choose **Options → Character Insights** or enter `dghud insights`. **Summary** compares the current session and lifetime in this profile. **Gains** breaks improvements down by skill and stat. Room visits count arrivals and distinguish different rooms. Fumbles count messages you saw, since the game may omit the attacker. Kills, deaths and knockouts depend on recognizable game messages.

In **Gains → Stat gains**, each stat has session and lifetime counts. Each new raise gets its own line under that stat, newest first. For example, **Channeling · 2 → 3 · 12/24/26** under Intelligence means the trainer named Channeling and your personal skill reports showed level 2 before and level 3 after. A fatigue gain between the trainer's message and the stat increase is fine.

The HUD reads the trainer's confirmation even when you use `trainall`. **From 2** means the HUD only saw the starting level. **Lv 3** means it only saw the resulting level. Run `skill` to check the latest levels if automatic refresh is off. A matching report can confirm a raise for up to 24 hours, including after you log back in. If the HUD misses the trainer message, the raise still counts and shows **Unknown skill**. A dash marks a missing value.

With **History** on, the HUD keeps the most recent 1,024 raise details per character. Older raises still count toward lifetime totals. Earlier HUD versions saved only totals.

**Summary** also shows skills at zero uses, new training notices to check, and this session’s purchases, sales and renewals. **Known** includes only prices the HUD could read. **Unpriced** counts items without a confirmed amount.

Run `skill` once near the start of a session and again after practicing. In **Gains**, **Used** compares the first and latest complete personal skill lists. **Left** shows the latest count. A drop from 283 to 231 at the same level means 52 uses. When a skill levels up, **Level gains** shows the old and new levels instead. These comparisons reset with the session.

**Ready to Train** lists your skills with exactly zero uses in your last complete skill report. Type `skill` to refresh. A readiness notification counted in Gains stays part of your history even after the skill changes. The panel does not train or display a training timer.

A **New notices** entry means the game reported a skill ready after your last check. Run `skill` to confirm its current count. The HUD clears the notice when that skill appears in the refreshed list.

Tracking begins when the HUD identifies the character. The lifetime count includes the current session and starts when tracking begins. Older stat raises can be added with **Import logs**. History is on by default and saved locally by character first name in the current Mudlet profile. The same name after a reroll shares history. Switch **History** off for session-only tracking across this profile. Existing history remains saved. Profile-wide chat is separate.

### Import older stat raises

1. While playing the character you want to update, enter `dghud insights` and choose **Gains → Import logs**. Turn **History** on if needed.
2. Choose **Scan logs**. You can keep playing. The HUD reads dated plain-text logs from this Mudlet profile in small batches. It sends no game commands.
3. Review each row. **Add** increases the lifetime count. **Fill** supplies details for an existing count. If you scan again after another skill report, a unique matching entry can fill a missing level without counting the raise twice. **Already recorded** entries are skipped. For older totals with no dates or skills, the HUD matches by stat, using the newest unmatched examples first. Review those matches before saving.
4. Choose **Apply** to save the preview to lifetime history, or **Cancel** to leave it unchanged. The session count stays the same. Changing characters, turning History off or updating the HUD cancels the preview.

The date and time shown in the import preview come from the start of each log. The HUD looks for a character login or personal INFO, a named trainer confirmation and the stat increase. It can match a stat through an intervening fatigue notice. It skips uncertain sources and leaves unconfirmed levels blank. If a login or trainer message is missing, some raises may be absent. The same first name after a reroll shares history in this profile.

### See which skills contributed

Open **Gains → By skill** to see the skills associated with each stat, sorted by number of raises. The HUD recommends the skill with the most observed raises and shows all ties. **Unknown source** includes older totals without skill details. History on uses lifetime details. History off uses only this session.

**Confidence** describes how many examples contributed to a recommendation. Limited means 1–2 raises, Moderate means 3–5, and Strong means 6 or more. Training one skill more often gives it more opportunities to appear. These counts cannot tell you which skill gives the best chance per attempt. No training command is sent.

### Dashboard

Open **Summary → Dashboard**. Compare today with yesterday, the last seven local calendar days including today with the previous seven, or your session with lifetime totals. The change in parentheses is the newer period minus the older period. **Records** compares today with the best day for each measure. Different records can come from different days.

The HUD tracks signed-in time, explicit kills, hits, misses, measured damage, healing and skill uses. Healing combines reported healing done with isolated self-healing estimates that finish below maximum HP. Kills inferred from monster death messages stay in Hunting. The daily breakdown starts with this update and retains 14 days plus best-day totals. Older lifetime totals carry forward. Turn on **History** to save daily comparisons.

### Training Assistant

Open **Skills → Training Assistant**. Click **Pin** next to a skill to put it at the top for this character. Click **Unpin** to remove it from your favorites. The estimate describes practice time until you can train. You still decide when to visit a trainer.

To set a personal level goal, choose **+1** below a skill. At level 4, pressing it twice sets a goal of 6. Use **−1** to lower the goal or **Clear** to remove it. When a new skill list confirms the level, the row shows **Reached**. The estimate still covers the current level. Goals never issue training commands.

The HUD needs at least three personal skill readings over at least a minute and a drop in uses at the same level. The estimate uses up to 15 minutes of recent progress, including rests. Long gaps, a new level, a higher count or restarting practice reset the estimate. A dash means there is too little fresh data. If a skill drops from 30 to 26 in one minute, its pace is 240 uses per hour and its estimate rounds up to seven minutes.

**Practice since reset** tracks elapsed time, confirmed skill uses and observed fatigue loss and recovery. The HUD compares nearby fatigue readings across all activities, so recovery between readings can hide part of the cost. The skill results below show successes and failures separately from uses. Even a failed attempt can advance a skill. Reset practice to start a fresh comparison.

### Smart Alerts

Open **Alerts** or type `dghud insights alerts`. Click a mode to cycle through **Off**, **Visual** and **Sound**. Sound also prints the notice. It uses the bundled Combat Pulse and your chat sound volume. Each alert starts off. Click a limit to cycle through available values.

- HP and fatigue start at 25% and alert at or below the limit. Recovery requires both bars to be full.
- Runes start at 20 weaves and alert when a rune drops below that count.
- Gear alerts use damage descriptions on equipped items. The HUD cannot detect unmarked wear.
- Food and water follow changes in your reported condition. Ready to train alerts when a skill drops to zero uses at the same level.

The first reading establishes a baseline. Repeated refreshes of the same condition stay quiet. Alerts use existing reports and GMCP. They send no game commands.

### Combat and skill practice

Open **Options → Character Insights** and choose **Combat** or **Skills**. The shortcuts are `dghud insights combat` and `dghud insights skills`.

- **Session** starts when you enter the world. **Lifetime** includes prior sessions for this character while History was on. These counters start with v0.4.11, so hours played before the update won't dilute the rates.
- **Restart** starts a new timed interval for both tabs and selects **Since Reset**. The clock beside **Since Reset** shows hours, minutes and seconds. It measures the same time used for **Uses/hour**. It leaves Session, Lifetime, and the game’s own skill progress intact. Restart again to compare another practice period. Disconnecting ends the interval.
- **Combat** separates attacks you made from attacks against you. Hit rate uses confirmed hits and misses. Fumbles appear separately. The HUD only averages damage when the game reports a number. A dash means there is no measurement yet.
- **Skills** shows the number of uses recorded for each skill and the rate per hour. A drop in remaining uses at the same level counts once. A new level starts a fresh baseline. Once a skill reaches zero, the HUD can no longer measure more uses from that counter.

For example, open **Skills** and press **Restart** just before practice. Let the first skill list arrive. Restart requests a quiet reading when available. If the HUD is busy, wait for the next check or type `skills`. If **Shield Use** drops from 550 to 540 and **First Aid** drops from 303 to 300 over 30 minutes, the rates are 20 and 6 uses per hour. Rates include time spent resting while logged in. Short samples can fluctuate considerably.

### Compare stances

Open **Character Insights → Combat** or **Skills** and click **Stances** beside the current stance. Run `status` if it says **Unknown**. The HUD uses the last stance the game reported. Session, Since Reset and Lifetime work on both pages. Restart clears Since Reset for both. Turn History on to keep results between logins.

- **Combat** shows your hit rate and the percentage of incoming attacks that hit you. Compare the number of attempts, damage and shield defenses before drawing conclusions. Use **Back** and select **First Aid**, **Channeling (lay hands)** or **Turn Undead** to check the stance and level at the start of each group of attempts.
- **Skills** shows uses per hour of time spent in each stance, including idle time. For a clean comparison, run `skills` after switching stance, practice, then run `skills` again before switching. If either reading lacks a confirmed stance or you switched in between, **Mixed / unknown** keeps the uses without estimating an hourly rate.

Earlier totals stay in the overall report. Stance breakdowns start with new observations.

### Shield block percentage

Open **Character Insights → Combat → Shield blocks**. The first number is the number of shield or buckler defenses. The second is the total number of incoming hits, including blows the shield stopped completely. A partial defense counts as one block and one hit, even when a separate damage line follows. Misses and fumbles are excluded. A parrying dagger or armor absorption never earns a shield block.

The words **stopped**, **parried**, **blocked** and **deflected** all count when the game credits your shield or buckler. **Totally** means a full block. **Barely**, **partially** and **almost completely** each count as one partial block. For example, “barely stopped by your iron shield” adds one hit and one partial block. The separate **Skills** counter changes when the game reports fewer uses remaining.

For example, suppose 12 attacks include 2 misses, 3 full blocks, 2 partial blocks and 5 unblocked hits. The block rate is **5 / 10 = 50%**. The normal hit and miss report still treats full blocks as avoided attacks. A dash means there have been no hits to measure.

Select **Session**, **Since Reset** or **Lifetime**. Check the stance totals or scroll down to compare the same **Shield Use** level across stances. Select **A** and **B** to compare levels. Compare sample sizes alongside the percentages. The rate includes hits taken with no shield equipped, so press **Restart** after equipping a shield for a controlled comparison.

The breakdown begins with new results. Run `skills` and `status` before practice to confirm the level and stance. Unknowns stay separate. Turn on **History** to save observations per character. **Combat → Compare** also shows blocks per hit for newly saved practice runs. The existing figures per 100 swings use all incoming attempts.

### Compare two practice runs

Open **Combat** and select **Session** or **Since Reset**. For a shield comparison, equip your first shield and check your inventory, then press **Restart**. Practice for a while, open **Compare** and press **Save now**. Equip the second shield, check inventory again and restart the interval. **Compare** shows the new run beside the saved one. Use **Older** and **Newer** to browse up to ten saves for this character.

- Compare damage and full or partial shield defenses per 100 incoming attempts. Bucklers count too. Look at how many swings you faced before drawing conclusions.
- First Aid and Lay Hands rates use confirmed outcomes. HP estimates exclude treatments that reach full health.
- **Mixed** means the reported equipment changed during that period. **Unknown** means the HUD could not identify the equipped item.

### Check spell costs and gear wear

- **Combat → Upkeep** adds the fatigue payments the game reports for each spell you maintain on yourself. Select **Since Reset** to isolate a fight. A tick records one payment.
- **Combat → Gear** shows the last 20 times an equipped item became damaged or broken. The time estimates how long the HUD observed the same item name in the same slot before that change. It cannot predict when an item will break. A missing item, duplicate slot, gap over five minutes or new session starts a fresh observation.

Click **Back** to return to the combat totals. With **History** on, saved comparisons, gear changes and level goals stay with this character in this profile. With History off, new records last for the current session.

### Reading Combat Insights

Use `dghud insights combat` or open **Options → Character Insights → Combat**. Scroll inside the panel for the sections below. Click **Close** to return to the game.

| Section | How to read it |
| --- | --- |
| Combat | Outgoing covers your attacks. Incoming covers attacks against you. Total damage, the largest hit and damage per hour use reported amounts. A damage message can count toward the total even when the game omits the start of the attack. |
| Defense | Shield defenses include full and partial blocks, parries and deflections. An armor or natural protection message counts once per absorbing layer. Multiple layers can absorb damage from one attack. |
| Recovery | First Aid attempts, confirmed successes, failures and any unresolved attempts appear here. Success rate is successes divided by confirmed outcomes. Other heals include explicit restoration messages. Reported HP uses explicit amounts. The [self-healing estimates](#healing-estimates) appear separately. |
| Damage by location and type | The largest amount comes first. The percentages apply to the amounts the game identified in that group. For example, torso damage is a share of damage with a known body location. |

**Restart** clears the shared **Since Reset** interval for Combat and Skills. It preserves both the current session and lifetime data. The new breakdowns and peak values begin when v0.4.12 starts tracking. Existing hit counts and measured damage totals carry over. Passive HP gains never count as confirmed healing.

**Efficiency** shows move-closer notices, retreats required to reach the target, low-fatigue warnings and insufficient-energy messages. The hourly rates for these four rows start with this update.

### Compare success at different skill levels

1. Open **Character Insights → Combat**. The top rows show attempts and success at your current skill levels. All clerics see one **Channeling (lay hands)** row. It tracks the `lay hands` command at your **Channeling** skill level. If a level shows **?**, run `skills` for your own character.
2. Click a skill name. Use **Session** for this login, **Since Reset** for a practice run or **Lifetime** for saved results. Turn **History** on to keep new observations for the character across logins.
3. Pick **A** by the starting level and **B** by the level you want to compare. You can compare levels 7 and 15 even if you have observations for level 10. Click the selected skill again to go back.

For example, 5 successes out of 10 confirmed attempts at level 7 gives 50%. At level 10, 8 out of 10 gives 80%. The difference is **+30 percentage points**. Check the number of attempts before drawing conclusions. Targets and conditions can change, and a small sample can give misleading results.

The HUD takes the skill level at the start of an attempt. An attempt with no known level stays in the current practice totals. Older totals without level information cannot be assigned to specific levels. If no outcome can be confirmed, that attempt stays out of the success percentage.

**Turn Undead** separates dust, immobilization and fear from resistance. You can compare attempts per hour and see results for known creature types. **First Aid** and **Lay Hands** show estimated HP per second of delay using only observations with both a measured gain and a matching delay. Healing beyond maximum HP is unknown.

Open **Character Insights → Combat → Disarming** to compare results by skill level, starting stance and opponent. The success rate uses confirmed successes and failures. For example, three successes, one failure and one already unarmed target give a 75% success rate and 60% success per attempt. The latter includes unarmed targets and unconfirmed attempts. The HUD groups unfamiliar opponents under **other**. Turn on **History** to keep results with known levels across sessions.

**Armor effectiveness** shows absorption by equipment and natural protection, plus the reported damage by armor and body location. If a hit has no named armor, the HUD uses the last equipped body armor as context. **Upkeep** includes casting costs, maintenance and combined fatigue per spell when the payment can be matched. An unmatched payment still counts toward total fatigue.

### Comparing weapons

Open **Combat** and choose **Session** or **Since Reset**. Compare accuracy and sample sizes for attacks the game links to a weapon. For a short experiment, reset the interval before you start. The average fatigue drop is an observed change in the character’s fatigue between readings. Other actions or recovery can affect it.

DPS uses measured damage over gaps of 1–10 seconds between attacks with the same weapon. A miss contributes zero damage. A hit without a numeric amount leaves that gap out of the calculation. A dash means the HUD lacks measurements. Descriptive hits still count for accuracy.

### Healing estimates

Open **Character Insights → Combat** or type `dghud insights combat`. Scroll to **Recovery** for First Aid. All clerics also see **Self Lay Hands**, even if their skill list does not include Channeling. A successful treatment can mend multiple wounds, even when your HP is already full. The HUD counts the treatment once and tallies each confirmed wound separately. A prayer alone does not confirm a successful heal. Healing another character cannot be measured from your own HP.

**Clean gains only** shows First Aid and, for clerics, Lay Hands on yourself. When you send `treat` or `lay hands` on yourself, the HUD saves a recent GMCP health reading for that character. It looks for one HP increase around a confirmed success and waits about 2.5 seconds to rule out other changes. If the send was missed, the game’s treatment message can establish the starting point. This check sends no game commands.

- **Isolated samples** counts the gains used for minimum, average and maximum. **Avg HP / success** divides clean HP gained by measured successes. **Est. total HP** excludes treatments that reach full health. HP per hour divides this total by elapsed time in the selected period since tracking began. A dash means there is no measurement yet.
- **Capped at full HP** lists treatments that took you to full health. Going from 210 to 213 out of 213 adds 3 to **Capped HP gained**. The unused healing potential is unknown, so that gain stays out of the clean statistics.
- **Missing or mixed readings** leave the confirmed outcome intact. Damage, a second HP change, an overlapping heal or an old reading can disqualify a sample. After three similar, regularly spaced gains without a treatment, the HUD skips estimates near the next expected recovery times. GMCP supplies no cause for a change, so simultaneous natural recovery can still affect an estimate.

Choose **Session**, **Since Reset** or **Lifetime**. **Restart** clears only the shared practice interval. Lifetime history saves totals for that character when enabled. Older treatment counts carry forward without retroactive estimates. Previously saved summaries that combined capped and uncapped gains cannot be separated. Use **Restart** for a new comparison.

**Last heal HP** shows the last isolated before and after values in the current session or interval. A new attempt clears the previous reading for that treatment. **No vitals** or **Old HP** means there was no fresh starting reading. **Mixed HP**, **Overlap** or **Damage** means another change interfered. **No HP gain** means no increase arrived in time. **Full HP** means you already had maximum health. If a GMCP gain arrives just before the text, the HUD requires a self-directed command, the matching treatment start within 350 milliseconds and a confirmed success. **HP not measured** counts confirmed successes without a usable HP pair. A recent hit can establish starting HP if the reported damage matches the actual GMCP loss within one second. Damage during treatment still disqualifies the estimate. Puncture wounds and slashes count individually.

### Reading the new combat cues

Beside roundtime, **ADVANCE** means you need to move closer, **RETREAT** means you need to back up, and **IN RANGE** appears when you start an attack. **LOW ENERGY** warns that you lack energy for the action. These hints never move you. They clear after six seconds or a room change. Advancing or retreating also clears the movement hint. When the game asks you to move closer and immediately says you must advance, Combat Insights counts one positioning problem.

In **Character Insights → Combat**, estimated self-healing per minute divides uncapped gains by minutes online in the selected period. The last heal can show why the HUD skipped a measurement, such as overlapping treatments or a stale HP reading. Wounds by body part are available for this session and since the last practice reset.

### Tracking a hunt

Open **Options → Character Insights → Hunting** or type `dghud hunt`. Tracking starts **OFF** each character session. It reads game messages as you play and sends no game commands.

1. Click **Hunt OFF** to turn tracking on, or type `dghud hunt on` before leaving town.
2. Click **Hunt ON** or type `dghud hunt off` when you stop. Time and counts freeze. Turn it back on to resume. Collect the coins from your loot bags before pausing.
3. Review your results before logging out. To start fresh, click **Reset** twice. The shortcut `dghud hunt reset` clears the hunt immediately. Both keep the current on/off setting.

4. Click **Finish & save** or enter `dghud hunt finish`. This saves the hunt, stops its timer and clears its live counters. **Hunt history** keeps the ten most recent saved hunts for this character. Use the page controls to review each one. Turn on **History** in Summary to save hunts. A failed save leaves the current hunt intact.

Start at the hunting site so the starting room identifies the location. Compare net profit per hour across the list. For example, 150 silver in loot plus 40 silver in sales minus 20 silver spent gives 170 silver net. Only priced sales, purchases and renewals confirmed during active tracking count. Unpriced costs, trading, banking and wallet changes cannot establish profit. Records keep the most kills, highest kills per hour and highest gross loot per hour until you confirm **Clear history**.

An unfinished hunt lasts for this character session. Resetting it leaves saved hunts, Combat and Skills alone. Restarting a practice interval leaves the hunt alone.

- **Kills** include direct confirmations and estimates. The HUD looks for a known death message matching a creature you just hit or turned. The estimate count is part of the total. Group fights can make credit uncertain, and unfamiliar death messages can be missed. A corpse by itself adds no kills. Destroyed practice targets appear separately.
- **Gold and silver** count coins you pick up, including coins removed from matching containers picked up during the hunt. The bag rows show the portion already included. Identical bag descriptions can be ambiguous. Finding coins, selling items, trading and bank transfers do not add to gross pickups. These are gross pickups, so picking up coins you dropped can increase the count.
- **Value in silver** adds 100 silver per gold. A half-hour hunt with one gold and 50 silver is worth 150 silver, or 300 per active hour. With five kills that averages 30 silver per kill. Short samples can make hourly rates swing sharply.
- **Combat and travel** show hits, misses, reported damage taken, deaths, successful treatments (First Aid for everyone, plus Lay Hands for clerics), bodies stripped and rooms entered. Moving back into a room counts as another visit. Scroll down for the creature breakdown.

### Copy a hunt summary

Open **Hunt history**, choose the saved hunt and select **Copy report**. The preview shows the text you can paste into Discord. It includes the duration, kills, net silver, damage, successful heals, skill uses and equipment condition changes where available. It leaves out character and room names. Copying never posts the report.

Skill uses count decreases in remaining uses at the same level between two checks while tracking. Gear wear counts a change to damaged or broken on the same equipped item. Check your skills and inventory at the start and end of a hunt to capture changes between background checks. Pausing and resuming starts a fresh measurement. Older saved reports omit information they never collected.

### Read hunt results by room

Scroll down in **Hunting** or open a saved hunt to see kills, net silver, measured damage dealt and taken, and successful treatments (First Aid for everyone, plus Lay Hands for clerics) by room number. Use **Prev** and **Next** to browse six rooms at a time. The live view also shows room names when available. Existing saves keep their original totals. Only new observations can be assigned to individual rooms.

Coins count where you collect them, sales and purchases count where they occur, and confirmed repair fees use the recorded shop. Returning to a room adds to its totals. **Other / unknown** combines events without a known room and rooms beyond the first 64 with activity.

### Comparing hunting locations

Under **Hunting → Compare locations**, sort the last ten saved hunts by kills or net silver per hour. The HUD combines the time and results for each location before calculating the rate, so a one-minute hunt carries less weight than a one-hour hunt. Single-room hunts, trips through several rooms grouped by starting location, and older saves with only a starting room are shown separately. Missing locations stay unranked. XP rates require a reliable experience award from the game and are currently unavailable.

### Posture in Mudlet scripts

`standing` and `sitting` are Lua variables in this profile. A confirmed stand sets them to `true` and `false`. Sitting or lying down sets them to `false` and `true`. Check `unconscious` separately. Both posture values can be `nil` before confirmation or after changing characters. Sending a command alone does not confirm posture. A personal INFO or STATUS response can update it even during a quiet refresh.

Check **Combat** for posture, or the HP bar in compact mode. A trip while stepping back or a confirmed knockdown also counts as **Sitting**. A knockback on its own, a creature standing up or someone trying to help you up leaves your posture unchanged. DGHUD waits for your own confirmation and sends no automatic `stand` command.

Use `lua display({standing=standing,sitting=sitting,unconscious=unconscious})` to check the current values.

Scripts can check `DGHUD.controller.posture:needs("sit")` or `:needs("stand")` **before** clearing a queue. These return false for an unknown posture, unconsciousness, an already satisfied request or a posture command awaiting confirmation. `DGHUD.controller.posture:pending()` returns `sit`, `stand` or nil. A pending request expires after six seconds. Manual commands remain available.

## Shopping and rune renewals

Open **Options → Character Insights → Shopping** or type `dghud shop`. Small screens label this tab **Shop**. The page uses game replies received while playing the current character. Opening it never buys anything, refreshes your bags or starts walking.

### Reading a receipt

Each visit begins with a confirmed purchase, sale or renewal. Leaving the room, leaving the game, clicking **End Visit** or going two minutes without shopping closes the visit. A short summary appears once. A pending renewal can appear before you have a receipt.

- **Purchases**, **Sales** and **Renewals** are separate. Known spending combines purchases and renewals. Gold and silver stay separate.
- Consecutive identical purchases at the same unit price share a row. The quantity and amount include every confirmation. An unknown price stays unpriced. An explicit zero counts as free.
- **Newer** and **Older** browse receipts. **Preview** shows a route in Large Map if the room name and number match and the route is available. You choose whether to start walking. Your map selection stays unchanged.
- **Refresh Bags** requests `inventory` and checks your backpack if available. **Check Weaves** requests `info magick` once. Wait for the current refresh or shortcut to finish before requesting another.

### Rune checks

A completed send queue tells you how many renewal requests went out. Check the Shopping page for **Confirmed**, **Refused** and **Unanswered**. The HUD waits for an actual renewal reply and matches the rune by name when available. It leaves ambiguous replies unanswered. Check your weaves before deciding to try again. Silence never triggers another renewal.

The HUD learns a rune’s maximum after a successful `shop implant <rune>` or a renewal through `shop renew <rune>`, `shoprenew` or `shoprenewall`. When the HUD matches a success reply to your request, it checks `info magick` once after the batch. It saves each maximum by profile, character, class and rune, even with **Character History** off. There is no default cap. Wait for the updated count before casting.

A recognized refusal stops the remaining automatic renewals. Leaving a known room or clicking **End Visit** also stops pending renewal commands. Use `shoprenewstop` to cancel manually. A request already sent may still cost money.

The Runes tab marks **Empty** at 0 and **Low** at 1–19. Counts of 20 or more have no warning. The age shows when the game last reported the counts. A cast failure alone cannot identify an empty rune.

### Finding supplies

| Example | What happens |
|---|---|
| `dghud shop find wool` | Search receipts for purchases containing “wool”. See the latest known price per item at each location. Use **Older** or **Newer** to select one and **Back** to return. |
| `dghud shop want wool cap` | Add a supply to this session’s shopping list. A confirmed purchase with the matching full item name checks it off. |
| `dghud shop remove wool cap` | Check off the supply yourself. |
| `dghud shop budget 500sp` | Warn once per visit when confirmed silver spending reaches 500. Use `5gp` to track gold instead. |
| `dghud shop budget off` | Disable the reminder. The reminder never blocks purchases. |

A price is from a previous purchase. Stock and prices can change. If a bulk price cannot be divided evenly in the currencies paid, **Lot** shows the total for the quantity listed. Search shows up to 50 matches. The shopping list holds 32 items and the list and reminder reset on logout.

### Keeping or clearing receipts

**History** controls lifetime totals across this profile. **Save** is a separate choice for this character. It starts off. Turn it on before a new visit to save item names, prices and locations on this device. The HUD keeps up to 30 saved receipts per character and the last 30 visits of the current session. Oversized visits show the first 64 rows and count all confirmed spending, but the partial receipt stays out of saved history.

Click **Forget** twice to remove the selected closed receipt while keeping totals. Turning **Save** off asks you to confirm before erasing saved receipt details. This session’s receipts stay visible. To clear this character’s shopping totals and receipts together, type `dghud shop clear` and follow the confirmation prompt. Character history must be enabled to clear saved data. Other characters, maps and chat stay unchanged.

## Tactical

Choose **Tactical** and click **Refresh** or enter `tac`. Each refresh asks the game once. During combat the list can update without a prompt, even if you immediately run another command. The last complete report groups matching occupants by rank and marks old readings after movement, combat or 30 seconds. Entering another room clears the old ranks. The panel can show a recent reason an action failed, including distance, a full pair of hands or insufficient energy. You choose what to do next. The HUD never moves you into combat.

In a practice room, **Practice targets** counts targets and leaves spectators out. **Nearest** shows the distance to the closest one. Elsewhere, **Listed** counts the other occupants, including friendly characters. The change in parentheses compares two complete readings in the same room. When a target breaks or moves, **Targets changed** flags the last count until the next reading.

## Identity

The Identity section may show:

- full name;
- race and profession;
- a dragon's stage in place of a missing profession;
- age, sex, and height;
- deity, devotion level, and favor count together, such as **Unknown · Novitiate · 57,000**;
- Food and Water status;
- confirmed visibility, when its display option is on.

Religious balance and alignment are still tracked, but their combined line is not shown in the Identity section.

Food and Water begin unknown. A confirmed complete character INFO description updates both: any reported hunger or thirst status is shown, while an omitted status shows **Ok** in green. Wrapped INFO lines are still supported whenever the complete description appears, including outside the startup command sequence. Incomplete INFO responses do not clear previous warnings.

`You are satiated.` shows **Food: Satiated**, and `Your thirst is quenched.` shows **Water: Quenched**, both in green, including in wrapped INFO. Within INFO, only omission from a confirmed complete description sets the corresponding status to **Ok**; a partial response or lone notice does not reset the other status.

Explicit game messages update the corresponding status as follows:

| Exact game message | Identity status |
| --- | --- |
| `You're no longer ravenous, only hungry now!` | **Food: Hungry** |
| `You're no longer hungry.` | **Food: Ok** |
| `You're full, time to stop eating for a while.` | **Food: Full** |
| `You're no longer parched, only thirsty now!` | **Water: Thirsty** |
| `You're no longer thirsty.` | **Water: Quenched** |
| `You're sloshing, you've been drinking so much. Time to stop drinking for a while.` | **Water: Sloshing** — a stop-drinking warning |

Each explicit message replaces only its matching Food or Water status. Eating or drinking alone, burps, and reactions such as “not bad” or “hit the spot” never infer a status; the previous confirmed state remains until an explicit status message or confirmed complete INFO updates it. **Sloshing** is a warning to stop drinking, not a healthy/quenched status.

`You are dehydrated.` shows **Water: Dehydrated** in red, whether it appears by itself or within a complete INFO description. It is not treated as an absent thirst status or reset to Ok.

**Language** shows the language you are speaking. It updates when the game confirms a switch or labels your own speech, including a question or reply to another character. Other speakers and the list of known languages leave it unchanged. You can check it at any time with `info languages`.

Identity and characteristics come from GMCP plus `info` and `info religion`. When INFO includes an **MP** column, its confirmed rank also appears in the header. Numeric characteristic values are retained separately from the rank labels. Older INFO formats without MP remain supported; MP is not added to the eleven-characteristic autoroller.

## Hidden, visible, and unknown

The row below Food and Water shows **Visibility: Hidden**, **Visible**, or **Unknown**. It begins Unknown and resets on character changes. Hide it with **OPTIONS → DISPLAY & INPUT → HIDDEN / VISIBLE: OFF**; the saved choice survives reloads, updates, and restarts.

Confirmed self notices such as `You slip into the shadows!`, `You are already unable to be seen!`, and `You are hidden.` show Hidden. `You are invisible.` and `You are now invisible.` also show Hidden: this is a concealment indicator, not a distinction between hiding and magical invisibility. `You reveal yourself!` and `You are no longer invisible.` show Visible. Command echoes such as `set invis on` or `set invis off` do not change status before the game's confirmation. Quoted chat, NPC actions, failed hide attempts, and other characters' INFO do not change it.

A complete wrapped **own** INFO description can confirm Hidden. Missing concealment wording does **not** prove Visible, so it does not erase a prior confirmed state. After five minutes the row marks **last confirmed**, rather than pretending that an old observation is current. Run `info` or **Refresh Character Data** when you want a fresh observation; a fresh response must actually confirm the state to remove that uncertainty.

Food, Water, and visibility use independent current-character identity when reading INFO. Inspecting another character must not replace your indicators. Visibility uses the regular `info` response without sending another command.

## Equipment

The panel shows **RH** (right hand), **LH** (left hand) and **BA** (body armor) from the equipped section of `inventory`. A shield on your shield arm appears in **Left Hand** when that hand is free. Items in your bags and other characters’ equipment stay out of this panel. **None** means the slot is empty. Hold the pointer over the panel to read full names.

When you light a lantern or torch, or a refresh finds one already equipped, the HUD quietly checks it once with a command such as `look at lantern`. A matching response starts an estimated countdown in minutes and seconds. The timer uses real elapsed time. Refreshing the same item leaves the timer running. Removing or extinguishing the light clears it. The check waits while you rest. If the game does not confirm a matching light and a time, the panel keeps the item name without guessing the remaining minutes.

You can still type `look at lantern` yourself to see the game’s answer. Use `inventory` to refresh the slots after an equipment change.

Equipment is optional at shorter window heights and may hide before more important panels do.

## Location and navigation

The Location section uses GMCP Room information:

- room name and permanent room number;
- game area number;
- terrain or environment;
- number of players in the room;
- room flags; and
- available exits.

To show the optional compass and travel buttons, turn on **OPTIONS → MOVEMENT & ROUTES → MOVEMENT BUTTONS**. They start off. Available exits light up on the compass. The four travel buttons send `go portal`, `go door`, `go gate` and `go arch`. Your keypad settings and map controls work independently.

See [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md) for map controls.

## Combat

Combat appears on the left below your character information and above the room details. It shows the following information when available.

- armor percentage;
- stance and OR on the same row;
- roundtime and DR on the same row;
- tactical area position; and
- standing, sitting, or unconscious state when known.

The Combat panel shows your stance in color. Standing is green and Sitting is yellow. Customize these under [Combat panel colors](COLOR_HIGHLIGHTING.md#combat-panel-colors).

OR, DR, armor, stance and tactical position come from `status` or `stat`. Recognized combat fields are retained as they arrive, even if another command interrupts the response. Confirmed attack-strategy messages also update stance immediately. Posture begins unknown and changes only after recognized game messages.

The separate roundtime bar below the mapper controls remains empty at READY. Separate printed delay messages accumulate, including double attacks and fumble penalties. GMCP roundtime is a snapshot, not another delay to add: matching snapshots are reconciled with recent output, and unchanged cached values do not restart the countdown. Fresh changed snapshots can correct the remaining time. The local countdown accounts for elapsed time if Mudlet is busy. Because the game does not supply a delay/event ID, near-simultaneous text and GMCP are correlated within a short window rather than claiming perfectly identifiable events.

Each character refresh includes `delay`. After a burst of printed delays, DGHUD can also request a separate quiet check, at most once every three seconds. `You have 12 second(s) remaining!` sets the countdown to 12 seconds. Only a reply confirmed to belong to DGHUD's own check is hidden. Your manually entered `delay` results remain visible and also synchronize the bar. If manual and automatic checks overlap, or reply ownership is uncertain, the text stays visible. These extra checks pause after a timeout or failure and during character refreshes, autorolling or updates.

## Inventory, money, and carrying capacity

Inventory occupies the upper right card in the normal layout. The **Equipped** and **Carried** tabs use the latest complete inventory report. **Backpack** shows its contents separately. **Damaged** combines gear from all three lists. **Repair** tracks items left at shops. Switching tabs sends no game commands. **Carried** is selected initially, and your selected tab stays selected during refreshes and window resizing. Long names and large inventories use horizontal and vertical scrollbars rather than shrinking the text indefinitely.

Below the list, DGHUD shows:

- gold as `gp` in gold coloring;
- silver as `sp` in silver coloring; and
- carry current / maximum / percentage.

Items and total carried weight come from `inventory`. Both **Items equipped** and **Items carried** are retained, including the current unnumbered player output and numbered staff output. Equipped items show their reported location, such as **right hand**, **body armor**, or **shield arm**; identical names in different sections remain separate items. The Equipment readiness card still shows only weapon/shield readiness. Money comes from GMCP Vitals; the Carry figures use GMCP Vitals when available, with INFO values as a fallback. Gold, silver, and Carry remain your character's totals regardless of the selected Inventory tab. In very short panels, the section buttons and totals may be inside the scrollable area: scroll to the top to switch sections and below the items to find the totals.

### Backpack

Select **Inventory → Backpack** (**Pack** or **BP** on small screens). After login, **Refresh Bags**, `dghud refresh` or an automatic inventory check, DGHUD looks for the first backpack in the new inventory. If it is **An open large leather backpack**, DGHUD quietly sends `look in backpack`. It never opens a closed bag, selects a numbered bag or looks inside nested containers.

Every copy has its own line. The contents do not add extra weight to your inventory total. An empty reply clears the list. A confirmed closed or missing backpack clears its entries until the next check.

Your own `look in backpack`, `l in back` and `look in 2 backpack` remain visible and leave both tabs alone. During combat, attacks can delay the backpack check by up to three seconds after inventory finishes. Rest still pauses automatic checks.

If you or another script look in a bag first, DGHUD gives that reply ten seconds to clear before sending a queued check. If the HUD already sent its check and another look overlaps, it keeps the last confirmed contents. Use `dghud refresh` or wait for the next inventory check.

### Damaged and Repair

**Damaged** groups worn, carried and backpack gear under **Damaged** and **Broken**. Each item from the backpack has a **[Backpack]** label. A manual `inventory` updates worn and carried gear only. Backpack entries change on the next confirmed HUD check.

**Repair** records an item once the smithy confirms taking it and gives a wait time. A price quote or refusal leaves the list unchanged. The first pickup due appears at the top. Each entry shows the shop name and room number.

```text
Leather Mail: Pickup after Sat Dec 26 2026 20:56:38 EST.
- Location: The Hammer and Anvil - 1633
```

The Repair tab and Account Info show pickup times in your computer’s local time zone. This also applies to saved repairs. DGHUD still uses the server’s `time` to calculate when the item will be ready. In this example, a 13-hour repair started at 04:56:38 PST and finishes at 17:56:38 PST, which displays as 20:56:38 EST on an Eastern computer. If the tab says **Waiting for TIME**, type `time` or wait for a refresh that includes it. If the game did not provide a shop or room number, that part of the location is marked unknown.

If you left an item before installing the HUD or need to check a pickup time, return to the original shop and type `shop claim`. When the shop says `You can claim your leather mail in 1 hr, 57 mins, 58 secs.`, DGHUD adds that wait to the server time at the check. It creates a missing reminder or updates the matching one for this character and shop. If several items share a name at that shop, DGHUD updates the closest pickup time. The HUD never sends `shop claim` for you.

Repairs stay on this character's list across logins even while the item is absent from inventory. When the game says `You claim your leather mail.`, DGHUD clears the oldest ready **Leather Mail** reminder for this character in the original shop room. With four ready copies, two confirmations remove the first two logged and leave two. The list still displays pickup times in order. For repairs saved before v0.4.49, DGHUD uses their previous saved order because the original handoff order was not recorded. A countdown updates a separate copy, and items at other shops stay on the list. Your repair fees and lifetime totals stay intact.

When the proprietor replies `You have nothing waiting to be claimed at this shop.`, DGHUD clears this character’s remaining reminders for that room, even if a timer still has time left. This also updates Account Info. You keep your repair history and spending totals. A missing room number, an interrupted reply, or a shop that refuses repairs won’t clear your list.

If DGHUD misses the pickup, cannot confirm the room or has no server time yet, use **Mark picked up** once the reminder is ready. The button only changes the local list. If storage is unavailable, new reminders last only for this session.

### Repair history and pickup reminders

**Repair** shows a countdown, confirmed fees in silver and up to three frequently repaired items. A claim-time correction updates the timer without another expense. Old reminders with no known fee stay unpriced. Totals include recorded handoffs for this character. The breakdown keeps up to 128 distinct item names.

- **Walk to Smithy** previews the route when the current map confirms the shop and room. Previewing sends no movement command.
- **Add to hunt** counts that fee once against your current running hunt. Do this before collecting the item at the shop.
- In **Character Insights → Smart Alerts**, set **Gear condition** to sound for an audible pickup reminder. The same choice applies to damage alerts.

## Pin skills, runes and spells

Choose [OPTIONS → List Order & Pins](OPTIONS_AND_DISPLAY.md#list-order--pins) to pin favorites in a specific order, move entries to fixed positions and sort the remaining rows. Changes apply immediately in the sidebar and on the next main display report. Each character keeps its own pins and positions for skills, elemental runes and prepared spells. Dodging defaults to last. Display order leaves quick commands unchanged.

## Runes

Click **Runes** below Inventory. A tab can receive updates even while another list is visible.

Long rune names such as **Translocation** expand the scrollable content to fit the full name and weave count. In narrow windows, use the horizontal scrollbar rather than shrinking the text.

`info magick` fills the Runes list. You can still type `info mag` or `info magic` manually. The display has **Runes** and **Weaves Remain** columns: names on the left, all counts right-aligned in one column. DGHUD retains every elemental rune and shows pinned runes first, sorting each group by fewest weaves remaining and then by name. The list scrolls when it is longer than the visible space.

This puts the runes closest to needing renewal at the top.

The counts refresh as soon as a recognized modifier, shape, or corridor section confirms that the elemental table has ended; otherwise they refresh at the final prompt. Those later sections and recognized chat messages are not counted as elemental runes. The HUD keeps capturing the remaining output, and shortcuts wait for a completed, validated response before sending renewals.

Each new rune request clears the old exported values before saving the complete fresh list. Scripts can read `DGHUD.runes.values.disruption`, `DGHUD.runes.remaining.disruption`, or `DGHUD.runes.getRemaining("disruption")`. Simple rune names also become individual Lua variables, such as `disruption = 3`, unless that name belongs to an existing unrelated global. Multiword names use underscores in the direct variables. For Cure-all, use `DGHUD.runes.values.cure_all` or `DGHUD.runes.getRemaining("cure-all")`. Missing/unknown values are `nil`, not zero. The existing `items`, `by_name`, `get`, and `all` rune APIs remain supported. Rune values clear on disconnect/character exit and must be refreshed for the next character.

All three renewal shortcuts request fresh `info magick`. Use `shoprenew` for runes below 20 weaves, `shoprenewall` for every rune or `shoprenewmissing` for runes below a [known maximum](#rune-checks). It skips runes with unknown limits.

`trainall` can use the skills from your latest complete character refresh once if it is less than 60 seconds old. If the list is missing, stale or has changed, it requests `skill`. It raises known zero-use skills by game ID, skipping **Brawling** and **Dodging**. The lowest level trains first by default. With DGCore TrainAll installed, `trainall order` switches the priority for the next run. Ties go to the lower skill ID, regardless of pins or display order. Requests run one second apart and can spend game resources. Each shortcut defaults **ON** independently under **OPTIONS → Skills & Runes → Quick Commands**. Click **Save** to keep changes. See [shortcut commands and stopping rules](COMMAND_REFERENCE.md#rune-renewal-and-training-shortcuts).

## Spells

Choose **Spells** next to **Runes** to review the corridors you have prepared. Each row shows the corridor number, spell name, shortcut and cast count. The alignment column appears when space allows. For example, corridor 2 might show **Warrior’s agility**, shortcut **or**, with **4** casts.

Use `info runespells` to update Spells. The shorter `info rune` also works when typed manually. Every grouped refresh requests the full command. A character change clears the previous character’s spell list. An incomplete response keeps your last confirmed list.

**Runes** tracks elemental weaves from `info magick`. **Spells** tracks prepared spells. Cast counts never trigger shop renewals.

## Skills

**Skills** is the initial tab in the combined card below Inventory. Choose **Runes** to see the rune list and **Skills** to return without rerunning either source command. The selected tab is remembered per profile; existing sidebar skill sorting, columns, colors, fonts, and scrollbars are unchanged. Turn **COMBINED SKILLS / RUNES OFF** for the separate Skills box.

**OPTIONS → Skills & Runes → SKILL FILTERS** defaults **ON** for HUD name/group filtering. Save it **OFF** to use native staff commands such as `skill Rath`: every argument form, including `all`, `weapons`, `combat`, `utility`, and `train`, passes unchanged to the game exactly once with the original casing and spacing, without a queued local filter or busy/display-unavailable rejection. Bare `skill` still fills the complete sidebar and follows the independent **MAIN SKILLS** formatting setting.

Save applies filtering, formatting, and sorting together; Cancel or dismissing the panel discards the draft. Reset restores filters ON in the draft until Save. Failed saves leave active settings unchanged, while saving OFF cancels pending local filters. The choice survives other display changes, character changes, reloads, restarts, and updates.

`skill` fills the Skills list. **OPTIONS → Skills & Runes** gives **Main Display** and **Right Sidebar** independent sorting choices. Pick up to three fields and a direction for each. Available fields are **Level**, **Uses**, **Name**, **Number**, **Ready to train** and **Category**. Both displays default to highest level first, then fewest uses.

Saving sidebar sorting immediately reorders existing rows. Main sorting changes apply to the next complete `skill` output and leave previously printed tables as they are. Choices are saved for the whole profile and survive character changes, reloads, restarts, and HUD updates. Category and Ready to train sorting keep every captured skill visible.

The sidebar shortens names for readability, such as `Identify` becoming `ID`, while the captured skill record remains available to the HUD. The formatted main table shortens weapon names to `Sharps`, `Blunts`, `Piercing`, `Thrown`, and `Missiles`. **Shield Use** keeps skill ID **7**. Older Pole Weapons, Throw Weapons, and Shield Parry output and filters remain compatible with the same IDs and combat categories. Columns stay aligned, and scrollbars appear when needed.

The **MAIN SKILLS** toggle in **Skills & Runes** is on by default. It formats complete `skill` responses in the main game console using the **Main Display** order, for example:

```text
Number  Skill   LVL  USES
     2  Sharps    4   400
    46  Biting    4   414
```

The leading catalog number is the game's fixed training skill ID, not a display rank. Sharp Weapons stays `2` regardless of its level or where it sorts. Every skill in your response is included; skills you do not possess are not added. Future unrecognized skill names show `?` rather than an invented number. Turning **MAIN SKILLS** off keeps future responses in the game's original layout. This toggle does not change the sidebar's layout, send training commands, or replace unrelated game output.

With **SKILL FILTERS ON**, to narrow one response in the main display, enter `skill <prefix>`, for example `skill claw`, `skill bite`, `skill c`, `skill id`, or `skill ste`. Matching ignores case and checks the start of the name, including supported shortened names; the text is not a wildcard or pattern. Enter `skill` or `skill all` to show the full list again. Each request fetches the full table, so the Skills sidebar retains all your skills even when the main response is filtered.

`skill weapons` shows only your possessed Sharp, Blunt, Piercing, Thrown, and Missile Weapons and natural attacks: Biting, Clawing, Webbing, Breath Weapon, and Stinging. The group uses catalog IDs 2–6, 46–49, and 57. It does not include Identify Weapon Quality, Weapon Smithing, or every combat skill. A filter with no matches prints `No skills match: <prefix>`.

Enabled filters also work with **MAIN SKILLS** off, keeping the game's row format and order. With filters ON, if another refresh or skill request is loading, wait for it to finish and try again. Filtering finishes when the complete table ends, without needing Enter. DGHUD redraws removed rows locally so they do not leave a blank gap at the bottom, and preserves your position when reading scrollback. A filter applies to one response only; canceled or expired requests do not carry their filter into the next request.

`skill combat` shows all possessed combat skills and `skill utility` shows all possessed utility skills, including ready-to-train zero-use rows in each category. With default colors and MAIN SKILLS on, zero-use rows stay green; other combat rows are blue and other utility rows are yellow. `skill train` remains a zero-use-only display from either category and never sends a game training command. Group names ignore case. Combat and utility membership uses category regardless of remaining uses; train membership uses zero remaining uses. Customizing or disabling colors does not change membership. All filters still work with MAIN SKILLS off, preserving the game's row format and order. `skill weapons` and name-prefix filters still include matching zero-use skills, and every request saves the full list to the sidebar.

Whole rows with **0 uses remaining are green**, combat skills are **blue**, and utility skills are **yellow**. The green ready-to-train color takes priority. Combat includes weapons, Focus Force, Biting, Clawing, First Aid, and other combat abilities; Identify skills, Swimming, Riding, and other utility skills stay yellow unless they have zero uses. Change or disable these styles under **OPTIONS → COLOR SETTINGS → TEXT STYLES → Skills**. These choices are saved with your profile.

## Resource bars

The bars immediately above Mudlet's command line show:

- Health;
- Fatigue;
- PSI when a positive maximum is known, or your profession is Psion or Psycian;
- Web when a positive maximum is known, or your race is Arachnian; and
- both PSI and Web when both apply.

The bars divide the main-display width according to how many are visible and may use two rows in compact layouts. Profession- or race-based bars can appear before their values arrive. Health, Fatigue, PSI, and Web prefer GMCP Vitals, with INFO values as a fallback. Carry is shown under Inventory instead of taking a resource bar.

## Refreshing information

After login or **Refresh Character Data**, look for a green `[DGHUD] Refresh completed.` in the main display. DGHUD checks all eleven replies before confirming. A red message identifies a failed command, missing data or a timeout. Run `dghud refresh` to retry.

**Resting** pauses automatic checks, including tactical and delay checks. They resume when you see `You stir from your rest.` If a check is overdue, only one refresh runs. You can still type commands yourself.

Background checks skip these notices. DGHUD hides extra `>` prompts it can match to its own reports, including room and health prompts between automatic replies. After a full background refresh with ten matching health prompts, the HUD can also hide one identical final prompt. Changed vitals, typed commands and the final health prompt after login or manual refresh stay visible. If you act during an automatic refresh, DGHUD continues to hide standalone `>` prompts from newly recognized background reports. It leaves your action results and health prompts visible. Your typed TAC and rune replies stay visible. When a prompt cannot be matched safely to a background report, it stays visible.

On an enabled login check or a manual `dghud refresh`, DGHUD sends `skills`, `tac`, `status`, `inventory`, `delay`, `info`, `info religion`, `info runespells`, `info languages`, `time` and `info magick` together in that order. At login only, `who all` follows the group and shows the roster once. The HUD syncs the game clock automatically. Type `time` to see the full reply.

Open **Options → Refresh Settings** to choose how this profile checks character data. The window has three tabs. Your choices save immediately.

- **Schedule** sets the interval to 15, 30, 60, 120 or 240 seconds. The default is 60 seconds. **OFF** in this row stops timed checks, event checks and automatic retries. **Smart refresh** can reuse recent results and check changes early. Switching off Smart refresh alone leaves the timer running.
- **Reports** lets you skip individual scheduled checks, including **Tactical**. A full refresh still requests all eleven reports.
- **History** shows the last 20 checks. If TAC is missing, check whether your location changed, your own command took priority or the rank list was incomplete.

**Seeing extra lines or prompts?** Click **Turn all off** on any tab. When you see **Manual only**, the timer, Smart refresh and login checks are off. A reply already in progress can finish. Login checks include the refresh on profile reload and the visible `who all` on character entry. You can still type `tac`, `dghud refresh` or any other command. To resume, choose an interval and turn **Login** on. Enable **Smart refresh** if you want it.

**Report stray output to Wizzy.** Send the full session log privately, along with the approximate time, HUD version and what you were doing. Remove passwords, account details and private conversations first. The HUD does not send your log automatically.

**Smart refresh** starts off. Turn it on to reuse recent readings and check religion and memorized spells less often. At the default 60-second interval, those two reports normally refresh every three minutes. A skill progress notice can trigger an earlier skill check. A change to practice targets can trigger an earlier tactical check while the Tactical tab is open. Repeated changes share a check and the HUD waits for a quiet moment. Disabled sections stay off for background checks. You can still type any command to see its reply.

Background checks wait briefly during movement and combat. If you just requested a report, DGHUD skips that report for the current interval. Missed checks never stack up. Commands you type keep their visible replies. If two requests overlap and the HUD cannot tell which reply is yours, you may see both.

To see a report, type its command yourself. Both `skill` and `skills` show your skills. Both `stat` and `status` show combat details. Manual results, unrecognized output and messages interleaved with refresh replies stay visible.

Combat fields update as DGHUD recognizes them. A complete skill table ending in blank lines updates without waiting for another prompt. A header or a pause between rows does not finish the table.

**Refresh Settings** shows the age of each successful reading. A dash means no confirmed current reading. Missing enabled reports can retry once when idle. If an automatic group starting with skills gets no reply at all, the HUD waits for the next cycle instead of sending the whole group twice. For up to 10 extra seconds, it can hide a delayed group that starts with the exact skills heading. This late reply cannot supply data for training. A new room cancels an obsolete tactical check. Purchases, sales, repairs, training confirmations and some inventory changes can request a smaller update. Nearby events share a check and the normal interval stays in place. Turning automatic refresh off also stops these extra checks.

A confirmed free rune renewal counts as zero silver. If a separate personal trigger already sends two reports on each renewal, remove those two sends or replace them with `DGHUD.controller.quiet_refresh:afterRenewal()` on this build. The replacement groups the enabled spell and rune reads after the queue finishes. It respects **OFF** and does not change the commands you type.

Open **Refresh Settings → History** to review the last 20 checks for this session. Each row shows local time, the result and the elapsed seconds. **Auto** means a timed check, **Event** follows an action such as a purchase, and **Retry** means a missing section was requested again. For example, a result of **10/11** with **Missing TAC** means ten reports succeeded. The list contains no game text and opens without sending extra commands.

## Data that updates immediately through GMCP

The currently used structured data includes:

- `Char.Status`: name, surname, race, class, and alignment;
- `Char.Vitals`: health, fatigue, PSI, Web, carry, money, position, roundtime, weapon readiness, and shield readiness;
- `Room.Info`: room number, name, area, environment, exits, and flags;
- `Room.Players`; and
- `Room.WrongDir`.

Fields not supplied through GMCP are filled from the command responses listed above.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

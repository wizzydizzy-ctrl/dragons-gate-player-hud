# DGHUD Autoroller Guide

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

DGHUD v0.4.4 introduced nine-rank scoring. Run `rr show` and look for `/ 99` on the **Target total** line to check whether your HUD uses this scale.

The DGHUD autoroller watches the current Dragons Gate Character Creator, scores each complete set of 11 characteristics, and sends one `reroll` when the set does not meet your saved rules.

**Background refreshes pause during character creation.** This starts when DGHUD recognizes the creator or you start the roller. The pause continues after a match, after `rr stop`, through both name prompts and at the character menu. When the game welcomes you into the world, your saved login and refresh settings apply again. You do not need to change the timer.

The autoroller never sends `done`. When it finds a result to keep, the creator prompt remains waiting for you.

## Completion sounds and reminders

Open **OPTIONS → Autoroller** and scroll down to **ALERTS** inside the same settings window. It is a scrollable section, not a separate tab or submenu.

1. Leave **ALERT SOUND: ON**, or switch it off if you only want the visual notice.
2. Choose **Three-Tone**, **Chime**, **Alarm**, or **Horn**. For your own sound, click **CHOOSE WAV FILE…** and select a local `.wav` file; the **CUSTOM WAV** choice becomes available.
3. Set **VOLUME (1–100)** to a whole number from 1 to 100, using the field or the −/+ buttons.
4. Click **PREVIEW** to hear the draft choice and **STOP PREVIEW** to stop it. Preview works even with alerts OFF and does not start the roller or accept a result.
5. If wanted, switch **REPEAT ALERT** on.
6. Click the existing **SAVE** button to keep your choices. Closing without saving leaves the previous preferences in place, and cancelling the file picker leaves the draft unchanged.

Defaults are **ALERT SOUND: ON**, **Three-Tone**, **volume 75**, and **REPEAT ALERT: OFF**. The 1–100 setting is relative to Mudlet's media volume and your computer's volume; the HUD never overrides mute. If Preview is quiet, check Mudlet's **Mute all media**, its media volume, and your computer's output device and volume.

A confirmed qualifying roll opens a persistent **AUTOROLLER TARGET HIT** notice and, if alert sound is ON, plays your selected sound. The notice still appears with sound OFF. In **LET ME PLACE**, review and place the held pool yourself before accepting it. Automatic stat placement must be confirmed before its completion alert sounds. Errors, disconnects, and reaching your maximum-roll limit are not announced as successful rolls. Repeated redraws of the same held result do not create another success alert.

Turn **REPEAT ALERT** on if one alert is easy to miss. Reminders run approximately every ten seconds, waiting for longer sounds between plays, for up to five minutes from the original result. At that limit, repeating alert audio stops but the visual notice remains. **DISMISS / SILENCE** stops alert audio and closes the notice without accepting or discarding your roll. Starting a new rolling session, manually rerolling or continuing character creation, stopping the roller, disconnecting or changing characters, and shutting down, reloading, or updating the HUD clear old alerts and cancel their reminders. Saved sound preferences are retained.

These alerts do not prevent the game's idle timeout and send no anti-idle commands. Return to the game, review the result, and finish character creation yourself.

Your chosen WAV is validated and copied into private profile storage under `DGHUDData/autoroller-sounds-v1`, outside the files replaced during updates. Moving the original afterward will not break the saved sound. The original source path is not saved in your preferences, and WAV contents are not included in shared maps, feedback, diagnostics, or releases. Nothing is uploaded by choosing or playing a sound. As with other local profile files, someone with access to your computer or a copied profile may be able to read them.

Choose a normal PCM or IEEE-float WAV of at most **10 MiB** and **60 seconds**. Compressed or unsupported WAV formats and damaged files are rejected with a helpful message; convert the audio to a standard WAV first if necessary. If a saved custom sound becomes unavailable or cannot be played, the HUD tries its built-in Three-Tone sound and tells you to choose the file again. Playback still depends on Mudlet's audio support and mute settings.

Alert settings stay with the Mudlet profile across character changes, restarts, and HUD updates. **RESET SOUND TO DEFAULTS** changes only the sound options in the draft, not rolling targets or minimums; click **SAVE** to apply the reset.

## Rare latent psion alert

If character creation reports `Something stirs behind your eyes. You have a latent psionic gift.`, DGHUD immediately cancels every pending automatic reroll and disables further automatic input. It sounds an alert when Mudlet supports it and opens a persistent warning over the HUD. The warning is detected even if the autoroller is not currently active.

Do not reroll unless you intentionally want to discard the rare result. DGHUD leaves the Profession screen untouched so you can choose the profession manually. Dismissing the warning only closes the message; it does not send a command or restart the roller.

## Important safety rules

- Use the roller only on the characteristic-rolling step of character creation.
- Set a maximum-roll limit when testing new rules.
- Do not run another standalone Dragons Gate roller at the same time.
- You may type `rr stop` at any time.
- Entering a normal player command while automatic rolling is active cancels the queued automatic action.
- Always inspect the final characteristics and profession fit before entering `done` yourself.

## Current characteristics and score

The current creator has exactly 11 characteristics:

```text
STR INT WIS DEX AGI CON CHA WIL PRE PER LUK
```

Each characteristic contributes 1–9 points. Add all 11 ranks for the total. The theoretical maximum is **99** (11 × 9) for both Roll in place and Roll and arrange.

| Displayed label | Score |
| --- | ---: |
| Awful | 1 |
| Poor | 2 |
| Low | 3 |
| Aver or Average | 4 |
| Fair | 5 |
| Good | 6 |
| Great | 7 |
| Excel or Excellent | 8 |
| Super or Superb | 9 |

**How DEX changes the total**

Suppose the other ten characteristics total 54 points (six Fair and four Good). Only DEX changes between rolls.

- Great DEX gives 54 + 7 = **61**.
- Excel or Excellent DEX gives 54 + 8 = **62**.
- Super or Superb DEX gives 54 + 9 = **63**.

With the default hard stop of 62, Excel DEX reaches the cutoff and Superb DEX exceeds it. With Great DEX, the normal rules still apply. The scoring fix leaves your saved target total, hard stop, characteristic minimums and pool counts unchanged.

The current creator excludes MP. DGHUD still recognizes older 12-value screens, but current settings and limits use 11 characteristics.

The game now shows **PRE** and **LUK** in the positions previously labeled **VOI** and **APP**. Existing saved VOI/APP minimums carry over to those positions once; review the PRE/LUK values in **Options → Autoroller** after updating. Older screens can still be read. Typed `rr set VOI` and `rr set APP` remain aliases for PRE and LUK; use the new names going forward.

## The two current rolling methods

Dragons Gate may let you choose between two workflows. DGHUD supports both.

### Roll in place

The game displays each characteristic in its final position over two rows, followed by:

```text
reroll  done  ? help
```

DGHUD adds all 11 ranks. A normal qualifying roll must reach the target total and satisfy enabled per-characteristic minimums when **Require minimums to stop** is on.

If it does not qualify, DGHUD sends one `reroll`. If it qualifies, DGHUD stops and leaves the prompt waiting for your manual `done` or manual reroll.

### Roll and arrange

The game provides a pool of 11 labels that you can place into characteristics. DGHUD scores the pool before placement.

Choose what should happen to a qualifying pool in **OPTIONS → AUTOROLLER**. Scroll past **ALERTS** and **SESSION BEST** to the arranged-pool choices:

- **LET ME PLACE** — DGHUD stops and leaves all values for you. When enabled, it also verifies that your configured minimums can be satisfied by the pool.
- **GAME AUTO** — DGHUD sends `auto` and waits for the game to finish placing the pool. Per-characteristic minimums cannot promise final positions in this mode, so qualification uses total and optional pool-count rules.
- **MY MINIMUMS + AUTO** — DGHUD places the configured minimum characteristics first, then sends `auto` for values that remain.

For automatic placement, DGHUD confirms every placement message, the matching reduction in the pool, and the next exact creator prompt before sending another command. If confirmation is incomplete, it stops and leaves the prompt for you instead of guessing.

Racial and profession adjustments may change the final labels shown after raw pool values are placed. Minimums in **MY MINIMUMS + AUTO** apply to the raw pool labels available to DGHUD, not to a guaranteed post-modifier final sheet.

## Quick start from the settings box

1. Reach the characteristic-rolling screen.
2. Click **OPTIONS → AUTOROLLER**.
3. Choose the arranged-pool mode you want.
4. Set a **Target total**.
5. Set a **Maximum rolls** value while testing.
6. Enable or disable characteristic minimums.
7. If minimums are enabled, set each characteristic to `1`–`9` or `off`.
8. Review the hard stop carefully.
9. Click **SAVE**.
10. Click **START ROLLER**, or close the panel and enter `rr start`.

With auto-start enabled, DGHUD can begin when it recognizes the exact current rolling screen. `rr start` is the clearest way to resume after you manually stopped or interrupted it.

Before starting a long run, enter `rr show`. It prints every current roller setting in clearly labeled groups, including all 11 characteristic minimums and a separate **Roll-and-arrange only** group. While a run is in progress, enter `rr status` to see exactly what the roller is waiting for without stopping it.

## Every setting explained

### Target total

The normal minimum total a roll must reach. Valid values are 1–99 or `off`.

A target is not the only rule. Enabled minimums and arranged-pool counts may still reject a roll that reaches the target.

Default: `53`.

By default, characteristic minimums are enabled and required, with Fair (`5`) in all 11 positions. That makes the lowest normally qualifying Roll-in-place total 55, even though the saved target is 53. The hard stop can bypass those minimums.

### Minimums Only preset

Open **OPTIONS → AUTOROLLER** and click **MINIMUMS ONLY (DRAFT)** near the top. Keep or edit the individual characteristic minimums you want, then click **SAVE**. You must enable at least one numeric characteristic minimum. Cancel discards the draft; the preset never starts the roller or sends game commands by itself.

The preset sets:

- Normal target total: **1**, so the total gate does not block a valid minimum-based result.
- Keep any roll at/above (hard stop): **OFF**, so a high total cannot bypass your minimums.
- Enable stat minimums and Require minimums to stop: **ON**.
- Both arranged-pool counts (`greats` and `goodplus`) are **OFF**.
- Arranged-pool placement: **MY MINIMUMS + AUTO**, so your raw pool-label minimums are placed before the game fills the remaining positions.

Your individual stat targets, sounds, maximum-roll safety cap, delay, and logging preferences remain unchanged. The cap and other safety checks may still stop the session without a qualifying result. Racial/profession modifiers can change the final displayed ranks after raw pool values are assigned.

Turning **hard stop OFF alone** only removes the unconditional high-total shortcut. The normal total still applies. Turning **normal target OFF** does not make a minimum-only mode; normal qualification is disabled. **GAME AUTO** does not enforce individual stat minimums even with both switches ON. Use the preset for strict minimum-based qualification.

### Hard stop

Set a hard stop of 1–99 or `off`. A roll at or above this total qualifies immediately before normal minimum and pool-count filters are considered.

Use this when you would rather keep an unusually high total even if its distribution is not ideal. If **MY MINIMUMS + AUTO** cannot actually place the configured minimums, DGHUD still leaves the pool untouched instead of sending an impossible sequence.

Default: `62`.

Set it to `off` if you never want total alone to bypass normal filters.

### Maximum rolls

Stops the session after this many complete rolls. `off` means unlimited.

This is the best safety control while experimenting with strict settings. Reaching the limit does not accept the current roll and does not send `done`.

Default: `off`.

### Reroll delay

Seconds DGHUD waits before sending the next `reroll` after a rejected set.

Default: `0.1` seconds.

Raise this slightly if the connection is lagging or the game is producing incomplete-looking redraws. A delay around `0.2` to `0.5` is easier on a slow connection.

### Minimum Great or better

In Roll and arrange, `greats` counts every value ranked **Great or better** (7–9). Set the required count to 1–11 or `off`.

### Minimum Good or better

In Roll and arrange, `goodplus` counts every value ranked **Good or better** (6–9). Set the required count to 1–11 or `off`.

Both counts are inclusive. A pool with one Great, one Excel, one Superb, two Good and six Fair has **3** values toward `greats` and **5** toward `goodplus`. The same three values count toward both requirements.

### Characteristic minimums

Each of the 11 fields accepts a numeric minimum of **1–9** from the [score table](#current-characteristics-and-score) or `off`. A minimum of `7` still means Great or better. For example, `rr set DEX 8` requires Excel or better, while `rr set DEX 9` requires Super or Superb.

These apply directly to Roll-in-place results. For Roll-and-arrange, they are used by **LET ME PLACE** to test whether the pool is capable of satisfying them, and by **MY MINIMUMS + AUTO** to make the placements.

Use `off` to disable a minimum. A value of `1` enables an Awful minimum. In **MY MINIMUMS + AUTO**, an enabled field reserves a qualifying pool value and may receive a higher rank.

Presence (**PRE**, formerly VOI) and Luck (**LUK**, formerly APP) now keep their current and older saved names in sync. Setting either field to `off` clears both names, so an older target cannot turn it back on after saving or restarting. Numeric settings and old `rr set VOI` / `rr set APP` commands remain supported.

### Auto-start when roll screen appears

When on, DGHUD begins only after it recognizes a complete supported roll and its exact decision prompt. When off, use `rr start`.

Default: **ON**. The default arranged-pool mode is **LET ME PLACE**; both pool-count requirements are **off**.

### Enable stat minimums

Master switch for all per-characteristic minimum fields. Turning it off leaves saved numbers available but ignores them.

### Require minimums to stop

For Roll in place and manual arranged placement, this determines whether the enabled minimums are required before a normal target can stop the roller.

In **MY MINIMUMS + AUTO**, the pool must still support the requested placement plan.

### Print every roll

When on, DGHUD prints its score line for every captured roll. Turn it off for a quieter main display; session statistics and logs can still retain useful results.

### Enable roll logging

Writes a timestamped session log and a continuing master log. See [Roll logs](#roll-logs) below.

### Log folder and master filename

These are names inside DGHUD's profile data directory. They may contain letters, numbers, underscores, periods, and hyphens, but not a path.

Defaults:

```text
og_dg_roller
og_dg_rolls_master.txt
```

## Settings that work together

Qualification follows this order:

1. If **Maximum rolls** has been reached, stop safely at the visible prompt.
2. If **Hard stop** is enabled and reached, keep the roll.
3. Otherwise, require **Target total**.
4. Apply relevant per-characteristic or pool rules.

This means a hard stop of 62 can keep a 62-point roll even when one normal minimum is missed. Turn hard stop off when distribution rules must never be bypassed.

The maximum-roll check happens first. If the final roll at the cap would otherwise qualify, DGHUD still reports that the cap was reached and leaves the visible prompt untouched. Set the cap above the amount you truly intend to search.

## Suggested setups

These are starting points, not promises of a particular profession fit.

### Learn the roller safely

- Target total: `50`
- Hard stop: `off`
- Maximum rolls: `100`
- Minimums: off
- Reroll delay: `0.2`
- Arrange mode: **LET ME PLACE**

This is easy to observe and always leaves placement to you.

### Balanced Roll in place

- Target total: `55`
- Hard stop: `62`
- Maximum rolls: `5000`
- Enable minimums.
- Start important characteristics at Fair (`5`) and less important ones at Low (`3`) or `off`.

Requiring Fair in all 11 positions means the minimum possible matching total is already 55. Combining that with an even higher target can make rolls rare.

### Hunt for a strong arranged pool

- Target total: `55`
- At least `2` values ranked Great or better (`greats`).
- At least `5` values ranked Good or better (`goodplus`).
- Maximum rolls: `10000`
- Arrange mode: **LET ME PLACE**

Raise the counts gradually. Combining strict pool counts with a high target total can make qualifying rolls rare.

### Place a few priorities, then auto-fill

- Arrange mode: **MY MINIMUMS + AUTO**
- Enable minimums.
- Set only the most important characteristics, such as two or three values.
- Set every non-priority field to `off`.
- Use a maximum-roll limit.

DGHUD assigns the strictest requested minimum first. Equal minimums follow the normal characteristic order. It assigns the strongest available qualifying pool value to each request.

## Commands

### Session controls

```text
rr start
rr stop
rr status
rr show
rr stats
rr insights
rr history
rr build Usil Elf / RuneMage
rr last
rr reset
rr help
```

- `rr start` starts a new observed rolling session.
- `rr stop` cancels queued rolling and suppresses automatic action until you explicitly restart.
- `rr status` gives a short, non-sensitive live report: active or inactive state, detected rolling protocol, current phase, what DGHUD is waiting for, session roll count, and auto-start state.
- `rr show` displays the live status plus every current setting in grouped form. `rr config` and `rr settings` are equivalent aliases.
- `rr stats` shows roll count, average, best and worst complete rolls, and each characteristic's highest observed rank beside its saved minimum.
- `rr last` shows the newest captured roll.
- `rr reset` clears the current session statistics and state. It does not erase old log files.
- `rr help` prints the short command summary.

### Understanding `rr status`

The status report does not print character names, raw game output, filesystem paths, or credentials. It reports only the roller's operational state.

- **State** is `ACTIVE` while DGHUD is controlling or observing a requested rolling session. `INACTIVE` means it will not send a reroll at that moment.
- **Protocol** is **Roll in place**, **Roll and arrange**, **Legacy body roller**, or **Not detected yet**.
- **Phase** distinguishes observing, capturing a roll, waiting for the exact prompt, waiting through the reroll delay, waiting for the next roll, arranging a pool, and holding a result.
- **Waiting** explains the next game output DGHUD needs. This is the most useful line when the roller appears to have stopped.
- **Session rolls** is the number of complete rolls captured since the last start or reset.

Example while waiting for a new result:

```text
Autoroller status
State: ACTIVE
Protocol: Roll in place
Phase: Waiting for next roll
Waiting: Reroll sent or observed; waiting for the next complete roll.
Session rolls: 24
Auto-start: ON
Safety: DGHUD never sends done; final acceptance is always manual.
```

### Understanding `rr show`

`rr show` begins with the same live status, followed by these groups:

- **Roll rules** — target total, hard stop, maximum rolls, reroll delay, and the fixed reroll command.
- **Characteristic minimums** — whether minimums are enabled, whether they are required to stop, and every current STR-through-LUK minimum with its label.
- **Roll-and-arrange only** — the qualifying-pool action and the counts for Great or better (`greats`) and Good or better (`goodplus`). These counts do not affect Roll-in-place results.
- **Startup, output, and logs** — auto-start, per-roll output, logging, and profile-local log names. Full filesystem paths are not printed.

Use `rr show` after changing settings to verify what was actually saved. It only reports information: it does not start, stop, reset, reroll, or save anything.

### Numeric settings

```text
rr set total 55
rr set hard 62
rr set max 5000
rr set delay 0.2
rr set greats 2
rr set goodplus 5
```

Use `off` to disable an optional target, hard stop, maximum, or pool-count setting:

```text
rr set hard off
rr set max off
rr set greats off
rr set goodplus off
```

At least one of target total, hard stop, or maximum rolls must remain enabled.

### Arrange modes

```text
rr set arrange manual
rr set arrange auto
rr set arrange minimums
```

`auto` is saved internally as the game-auto mode.

### Per-characteristic minimums

```text
rr set STR 5
rr set INT 7
rr set WIL 6
rr set LUK off
```

Use the settings panel when you want to change many minimums or toggle the master minimum controls.

## Understanding roller output

Roll in place:

```text
[DGHUD Roller] Roll #24  Total=62/99  STR 5  INT 6  WIS 5  DEX 8  AGI 6  CON 5  CHA 5  WIL 6  PRE 5  PER 6  LUK 5
```

Roll and arrange:

```text
[DGHUD Roller] Roll #24  Total=66/99  Pool: Great Excel Superb Good Good Fair Fair Fair Fair Fair Fair
```

`TARGET HIT` means DGHUD has stopped sending rerolls. It does not mean the character was accepted. Inspect the game screen and enter `done` yourself only when satisfied.

## Roll Insights

**Estimating a wait.** In `rr insights`, select an in-place build with a known race and class, a normal total and at least one enabled stat minimum. The estimate counts comparable rolls that met your total, all chosen minimums and any required Fit together. High-total overrides alone do not count.

After at least 100 comparable rolls and five matches, the HUD estimates the average number of rolls per match. For example, five matches in 200 rolls gives an estimate of 40 rolls. Five timed rerolls for this build in the current session also give a rough wait at your current pace. Actual waits vary. Changing the preview leaves the roller’s stopping rules alone.

Open **Options → Autoroller → Roll Insights** or type `rr insights`. The panel updates as you roll. Use `rr stats` for a text report and `rr history` to browse saved builds.

### Reading the numbers

- **Average** is the mean of the numeric scores. **Typical** is the most frequent rating. A tie means several ratings share first place.
- **Best** shows the highest rating seen for that stat. **First** gives the first roll that reached it. On narrower screens, use `rr stats` for extra columns.
- **Hits** counts rolls that met or exceeded one target. **All together** counts actual complete rolls that met every selected minimum at once.
- **Minimum** adds the selected targets and counts each disabled stat as one point, the lowest rating. **Closest** adds up the missing points on the same roll. Extra points in one stat cannot make up for a shortfall in another.
- For example, suppose all eleven targets have appeared over 417 rolls, but the targets add up to 68 and your best total was 58. The best total was at least 10 points short. None matched the entire build. This observation does not establish a racial limit or predict your next roll.
- Choose **Sorted pools** for Roll and arrange. Slot 1 is the highest unassigned rating in each pool. The panel sorts the requested minimums the same way. No stat is credited with a pool value. Game placement and modifiers may change the final ratings.

### Comparing saved builds

Save two named presets with `rr build save Name`, using a different name for each. In **Roll Insights**, choose **Compare saved builds** to run both against the same set of past offers. For more than two builds, change either side with its selection controls. This reads your presets without loading one into the live roller.

- **Criteria** counts offers meeting the ordinary rules selected in that build. **Override only** counts offers that needed the high-total rule. A roll meeting both counts once under Criteria.
- Change one minimum in the preview to see its effect on those counts. For example, if five rolls met your normal rules and three more stopped only on total, eight offers stopped the roller and five passed the rules.
- After at least 100 eligible offers, a total suggestion can show a target that met the other requirements on at least 10% of the sample. A suggestion is based on past results. It cannot establish a racial cap or guarantee a future roll.

### Trying a build

1. Use **−** or **+** beside a target. The preview checks the same rolls again. A one-step suggestion shows how many matches changing just that one target would produce. **Reset preview** returns to saved minimums.
2. After 100 assigned rolls in a build, try **Realistic**, **Balanced**, **Class primes** or **Exceptional**. They raise targets one step at a time, keeping at least 10%, 5%, 5% or 1% of the selected sample respectively. These are starting points. Class primes uses only the priorities reported by the game. The sample can change as you roll.
3. **Back to Settings** discards the preview. **Copy to Draft** transfers the preview changes into the form. Check your other options, then use **Save** to apply. The preview never changes your live targets by itself.

Roll Insights shows both minimum matches and full qualification. The first hold uses the actual stop order, including the roll limit. A hard stop bypasses normal rules. Use **Minimums Only** in the settings draft if you want strict minimums without the high-total override.

### Fit and preview

Compare the best total with the best profession Fit. The game supplies Fit. Missing Fit is unknown and an unassigned pool has no usable Fit. To require Good or better for ordinary in-place rolls, use `rr set fit 6`. Disable this rule with `rr set fit off`. When enabled, a missing or ambiguous Fit pauses rolling for review. A hard stop still overrides the normal checks. Set hard stop to off if Fit is mandatory.

For **In place** rolls, choose **Fit breakdown**. If you see `Good 2/10`, ten offers had Good Fit and two would stop the roller under your preview rules. **Unknown** counts offers without a confirmed grade. The example shows one actual qualifying roll with the highest Fit, using total score to break ties. An example marked **total override** qualified through the hard stop. You can also see this breakdown for each eligible race in **Compare races**.

For a pool, wait until the game shows both completed stat rows and an empty pool. **Final Fit** appears in the completion message, the current pool session in Roll Insights, and `rr last`, `rr stats` and `rr status`. If the game omits the grade or gives conflicting grades, the HUD shows **unknown**. This result stays separate from the original pool score and the in-place statistics. Review your placement before entering `done`.

Click a stat to lock it while testing other targets. The panel shows what a single observed offer would need to meet your targets. Pin a preview to compare changes until you close the panel. **Copy to Draft** and **Save** are separate actions. Sample frequencies appear only with at least 100 offers and five qualifying results, with no unresolved Fit reviews. They describe the past and cannot predict the next result.

### Named builds

Use `rr build save Psion Focus` to store the current saved targets, thresholds and placement rules. `rr build list` shows your saved names. Stop rolling and use `rr build load Psion Focus` to open an editable draft. Review it and press **Save** to apply. `rr build remove Psion Focus` removes this preset. Reusing a name replaces the preset. You can save up to 64 in the current profile. Alert choices, logging and reroll delay stay independent.

### Assign

The character creator notice reports the available methods. During Assign, click the notice for details about the potential bar, class primes and recent changes. An unaffordable raise differs from a confirmed limit. Watch for the unspent potential warning before continuing. Assign stays manual and does not enter roll history.

### Saved history

**Session** shows the current run for this build and method. **History** includes the current saved rolls and previous runs in this profile. Use **Previous build** and **Next build** to compare race and class pairs. History numbers refer to retained rows within that build and method.

In **History → In place**, select a build for the class you want and click **Compare races**. Each race needs 100 comparable rolls. Once two reach that mark, you can see how often your preview minimums and ordinary criteria were met, how many additional rolls stopped on total alone, how often Fit was Good or higher, and the average scores for the class primes. Change the preview targets to compare the same goals across races. **All builds** returns to the usual history view.

The comparison uses your local rolls with a recorded session, the same class and the same set of prime stats. It skips pools and excludes rolls with missing Fit when you set a Fit minimum. The selected build's detailed totals below the comparison include its full history and can be higher. The game version isn't recorded, so the results describe your past rolls and can't predict future odds or prove racial limits.

DGHUD reads the creator's race and profession confirmations. If you joined late and the build is unknown, type `rr build Usil Elf / RuneMage` with your own race and class before the next roll. This labels future results only. The game supplies the class primes.

With **Enable roll logging** on, DGHUD saves confirmed modern 11-stat results with a known race and class in `DGHUDData/roll-history.tsv`. The file holds up to 10,000 rows per profile. The oldest 500 make room for new results at capacity. The session comparison also limits each method to 10,000 recent rows. The original session counters continue for the whole run. Turning logging off stops new history writes and preserves existing history. Old text logs are left alone. The new file contains race, class, method, scores and primes. No character names, chat or community uploads are included.

## Tips and tricks

### See which minimums you have actually rolled

Open **Options → Autoroller** while rolling and scroll past **ALERTS** to the live **SESSION BEST** table. It updates automatically, showing each characteristic's **Target**, **Best seen**, and the first roll that reached that high. A roll contributes only after its matching rolling decision prompt is confirmed, not from an incomplete table or assignment-method screen. You can leave this window open while the roller continues; updates to this display do not overwrite settings you are editing. The **SESSION BEST** button, or `rr stats`, prints the same breakdown in the main console.

For example, after 425 rolls you might see **STR — Target: Great — Best seen: Good**. Unreached minimums are highlighted. After every 100 complete named-stat rolls, the roller also prints a reminder about any saved minimum it has never observed. This can help you investigate a race or profession restriction, but **the highest observed roll is not a confirmed limit**: a rarer higher result might still be possible. DGHUD does not lower your minimums or stop rolling because of this reminder. Review your settings yourself if the target appears unrealistic.

Each characteristic's high may come from a different roll. These highs are not one character you can accept. Stopping preserves the breakdown for review; starting a new run after stopping, or using **RESET SESSION** / `rr reset`, clears it. After changing race or profession, use **STOP ROLLER**, then **START ROLLER** so you are comparing the right character. Pressing Start while already running does not reset the session. A change in the characteristic format resets that format's highs and sample count, so old VOI/APP or 12-slot samples cannot imply a limit for a newer screen. HUD reloads and profile restarts begin a fresh observed session. Old roll log files are not deleted.

**Roll-and-arrange pools:** values have not been assigned to characteristics, so the display tracks the highest observed value in each sorted pool slot instead. Slot 1 means the highest value in a pool, not STR. It never uses an unassigned pool to claim a characteristic's limit, and pool-only sessions do not trigger per-stat minimum warnings.

- Start broad, then tighten one rule at a time. This makes it obvious which setting makes a search too rare.
- Use `rr stats` to judge whether a target is realistic for the rolls you are seeing.
- A high total does not guarantee the values are in useful positions.
- In arranged mode, use `greats` and `goodplus` for overall pool quality and characteristic minimums for specific placements.
- Keep **LET ME PLACE** selected while testing new arranged-pool settings.
- Use **Print every roll** when diagnosing capture; turn it off for long unattended-looking sessions.
- Increase the reroll delay when connected through a slow or unstable network.
- If you manually enter `reroll`, DGHUD observes that one game command and re-arms capture. It does not intentionally send a second copy.
- If you type another creator or game command, DGHUD yields control and stops automatic sequencing.
- Keep the final `done` decision manual. It is the simplest protection against accepting the wrong character.

## Roll logs

With logging enabled, DGHUD writes:

- one `session_YYYY-MM-DD_HH-MM-SS.txt` file for the current run; and
- one continuing master file.

Default location:

```text
<Mudlet home>/DGHUDData/og_dg_roller/
```

Logs contain timestamped roller status and score lines. Resetting the session or updating DGHUD does not erase old logs.

## Troubleshooting

### It says “Already running”

The roller is active even if it is waiting for the next exact screen. First use:

```text
rr status
```

The **Waiting** line tells you whether DGHUD needs the rest of a roll, the exact decision prompt, the configured delay, the next roll, or arrangement confirmation. To restart intentionally, use:

```text
rr stop
rr start
```

### It does not send another reroll

Check these points:

1. The complete 11-characteristic set appeared.
2. The exact `reroll  done  ? help` or arrangement prompt appeared.
3. `rr stats` shows that DGHUD captured the roll.
4. Maximum rolls was not reached.
5. DGHUD did not print `TARGET HIT`.
6. No normal command canceled automatic rolling.

Enter `rr status` to inspect the protocol, phase, and wait reason, then use `rr start` if the state is inactive. If the issue continues, update DGHUD and send the exact creator output plus the `rr status` report through Support.

### It stops after only a few rolls

Look for one of these messages:

- target or hard stop reached;
- maximum rolls reached;
- player command canceled rolling;
- placement could not be confirmed;
- configured total cannot be reached; or
- standalone roller conflict.

`rr status` explains the current wait, while `rr stats` and `rr last` show what DGHUD most recently captured. Use `rr show` to check whether a maximum, hard stop, pool count, or minimum is configured differently than expected.

### One typed reroll produces two rerolls

Only one roller should be active. Disable or uninstall the older standalone `og-dg-roller` package. DGHUD refuses to start when it can detect that package, but an unrelated personal trigger can also send another command.

### Settings are impossible or extremely rare

- Every characteristic minimum applies at the same time.
- Every value counted by `greats` also counts toward `goodplus`.
- Eleven Fair minimums already require at least 55 points.
- Eleven Good minimums require at least 66 points.
- Eleven Great minimums require at least 77 points. Higher ranks can raise the total to 99.

Add a maximum-roll limit, lower one requirement, and test again.

### The roller reports a standalone conflict

Open Mudlet's Packages/Scripts tools and disable or uninstall the old standalone roller. Keep only DGHUD's built-in roller active.

### The creator wording changed

DGHUD intentionally waits for exact safe prompts. Copy the full new output, including headings and the final prompt, and send it through **OPTIONS → SUPPORT → FEEDBACK & REQUESTS**.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

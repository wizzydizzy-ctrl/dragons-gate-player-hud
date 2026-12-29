# DGHUD Support, Privacy, and Saved Files

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

Applies to DGHUD v0.4.0.

## Feedback and feature requests

Open **OPTIONS → SUPPORT → FEEDBACK & REQUESTS**.

1. Choose Feedback or Request.
2. Enter a short summary.
3. Describe what you saw, what you expected, and how to repeat it.
4. Submit it.

The form sends through the DGHUD service without opening a browser or requiring a GitHub account. A successful submission returns a reference.

Feedback is submitted anonymously to the DGHUD GitHub project. The summary and description you enter are sent as written; they do not receive the same automatic redaction as a failure report. Review both fields before submitting.

Please include exact game or DGHUD wording when the request concerns a parser, chat line, color matcher, or error. Do not include passwords, private account information, private chat, access tokens, or API keys.

## Debug reports

When an updater, mapper, map library, or related operation fails, DGHUD records a small local report. It is not sent automatically.

To send the newest report:

1. Open **OPTIONS → SUPPORT**.
2. Click **SEND LAST DEBUG REPORT**.
3. Keep the returned reference number.

For a mapper-specific report, use **Map Settings → Map Library → REPORT A PROBLEM** or:

```text
dghud map debug
```

To keep a local mapper diagnostic and open its folder:

```text
dghud map debug folder
```

`dghud map debug` uploads a mapper diagnostic immediately. `dghud map debug folder` saves it locally and opens the folder without uploading it. **SEND LAST DEBUG REPORT** and **REPORT A PROBLEM** send the latest general failure report when clicked; no GitHub account is needed.

## What privacy-safe reports remove

General failure reports are bounded in size and sanitize or remove:

- URLs;
- email addresses;
- IP addresses;
- local user paths;
- token, authorization, API-key, and password-like values;
- quoted text; and
- unsupported control characters.

They include only a short recent list of DGHUD failure events and approved technical context such as operation, stage, scope, counts, schema, HTTP status, and Mudlet version.

Mapper diagnostics explicitly exclude credentials, chat, room descriptions, character names, IP addresses, and command history.

## Autoroller sound privacy

Autoroller completion sounds are local-only. Personal WAV files are validated and copied into the profile's `DGHUDData/autoroller-sounds-v1` folder and selected by a checksum-based filename. Saved preferences contain that identifier and a short display filename, not the original source path. WAV contents are not included in shared maps, feedback, debug reports, or package releases. Sound files and preferences stay outside the replaceable package and survive updates, restarts, and character changes. Old active alerts are cleared on character exit and HUD shutdown; this does not delete the saved preferences or WAV files.

These files are local profile data, not encrypted private storage: anyone with access to the computer account, backups, or a copied profile may be able to read them. See [completion sounds and reminders](AUTOROLLER.md#completion-sounds-and-reminders).

## Chat privacy

The top chatbox saves recognized communication locally, including private categories such as whispers, MENTAL (ESP/contact/generic links), Dragon links, Psycian links, and Secian links. Older saved categories are displayed under the updated tabs without rewriting the original records.

**CAPTURE OUTGOING CONTACTS** defaults ON after a confirmed character session. Complete CONTACT requests are saved locally with their target and message, labeled as outgoing requests rather than delivery confirmations. It does not record arbitrary commands or authentication input. Turn it OFF in Chat Settings to stop new outgoing records; previously saved entries remain until you explicitly clear saved history. The standard combined LINK view does not change what is stored or uploaded.

Default location:

```text
<Mudlet home>/DGHUDData/chat/profile/YYYY-MM-DD.jsonl
```

These are plain local files. Anyone with access to the Mudlet profile, computer account, backups, or copied profile directory may be able to read them.

DGHUD does not include chat logs in diagnostics and does not upload chat history.

See [Chatbox](CHATBOX.md).

## Character and shopping history

Daily totals and records are part of character history. **Finish & save** writes the starting room name and number, finish time, duration, kills and silver totals to a separate local hunt file. New hunts also save room numbers and totals for kills, silver, damage and successful treatments in each room. **Hunting → Hunt history → Clear history** removes that character’s saved hunts and hunting records after confirmation. Alert choices and per-character skill pins are preferences in `DGHUDData/alerts.tsv`. These choices persist independently of the history switch. Individual before and after HP pairs stay in memory.

Character Insights uses the character’s first name within the current profile. **History** starts on. Turn it off to keep new activity and totals in the current session only. Existing saved history stays on this device. Shopping details have their own **Save** switch for each character. With **Save** off, the shopping file can contain totals and the setting, without saved item names or shop locations. A matching first name after a reroll uses the same history.

**Gains → Import logs** reads only the current profile’s dated Mudlet text logs when you choose **Scan logs**. Source files are read locally and stay unchanged. Scanning skips links, files larger than 128 MiB and other file types. **Apply** saves only the selected character's structured raise details and updated totals. It does not save chat or raw log lines. Imports stop if the 1,024-detail limit would be exceeded.

When you enable detailed receipts, the HUD can store up to 30 completed visits including timestamps, room numbers, locations, item names, quantities and confirmed prices. The shopping list and budget reminder last only for the session. Use [Shopping](HUD_SCREEN_AND_CHARACTER_DATA.md#shopping-and-rune-renewals) to forget individual receipts or clear this character’s shopping data. Treat copies of the profile folder as private. The encoded filenames are reversible.

In Account Info, **Shops → Save listings** starts off. Saving listings requires **History** and is independent of detailed receipts. Turning off **Save listings** asks for confirmation before clearing that character’s saved listings. Current session observations may remain visible. New saved hunts include the death count. Older hunts keep an unknown count.

## Main DGHUD data directory

Enter:

```text
dghud config
```

DGHUD prints the exact persistent data location for the active profile. It is normally:

```text
<Mudlet profile home>/DGHUDData/
```

This directory may contain:

| Location | Purpose |
| --- | --- |
| `character-history.pref` | Profile-wide Character Insights history preference. |
| `account-notices.tsv` | Return and pickup alert preference for this profile. Off by default. |
| `plans-<id>.tsv` | Manually entered item and savings goals and branch groupings for one character. These preferences are independent of History. |
| `listed-<id>.tsv` | Optional shop listings for one character, with the shop, room number, date, item, condition, quantity and price. Up to 32 shops and 256 rows per shop. |
| `sheet-<id>.tsv` | Local Account Info readings per character. Includes last reported rooms and times, vitals, attributes, religion, skills, gear, currency, spells, runes, teller balances, inspected boxes and up to 25 recent deposits or withdrawals per bank room. History off stops new detail saves. No raw game lines, account logins or credentials are saved here. |
| `character-roster.tsv` | Characters seen on this profile. Only character names, race and class are saved. The roster stores no account identifiers, usernames or passwords. |
| `training-returns.tsv` | Profile-wide return reminders. Each entry stores the character’s first name, skill or timeout type, real-world return time and, when known, the target level and total training seconds. The next welcome for that character clears the entry. |
| `repairs-<id>.tsv` | Local pickup reminders per character, including item name, pickup time, shop and room number. Each confirmed pickup at the original shop clears one ready reminder. **Mark picked up** remains available for missed confirmations. |
| `character-<id>.tsv` | Character activity totals, visited room numbers, skill and stat gains, and the date, training skill and observed levels for up to 1,024 stat raises. |
| `practice-<id>.tsv` | Personal skill goals, the last ten saved practice comparisons and the last twenty observed gear changes, including equipment names and slots. |
| `stances-<id>.tsv` | Time, combat totals and skill uses by stance for this character. |
| `levels-<id>.tsv` | Shield hits and full and partial block counts by Shield Use level and stance. Per-level and per-stance attempts, outcomes, delay and healing totals for First Aid, Channeling and Turn Undead. Known undead types have separate counters. |
| `hunt-<id>.tsv` | Up to ten saved hunts per character, including observed skill uses, gear condition changes and personal hunting records. |
| `journal-<id>.tsv` | Character History saves up to 20 session summaries, character records, PSI ability codes, skill levels, stances, combat totals, known creature types and equipment wear and repair totals. This local file excludes raw commands, target arguments, chat, account names and passwords. |
| `shopping-<id>.tsv` | Shopping totals and optional detailed receipts for one character. |
| `chat/profile/` | Dated local chat history. |
| `map-collections/` | Named local map collection snapshots and index data. |
| `maps/` | Private map exports, downloads, and transfer files. |
| `diagnostics/` | Local privacy-safe failure and mapper reports. |
| `og_dg_roller/` | Autoroller session and master logs by default. |
| `roll-history.tsv` | Up to 10,000 confirmed rolls with race, class, method, scores and class priorities. Turning off roll logging stops new entries. |
| `roller-settings.lua` | Saved autoroller preferences. |
| `mapper-settings.lua` | Saved automapper preferences. |
| `update-settings.lua` | Saved automatic-update choice. |
| `display-settings.lua` | Saved HUD text-size choice. |
| `keybindings-settings.lua` | Saved opt-in number-pad commands. |

File names or exact internal structure may expand in later releases. Use the built-in settings and library controls when possible.

## What updates do not remove

Updating or recovering DGHUD does not intentionally delete the persistent data directory. It also does not intentionally alter:

- personal triggers;
- personal aliases;
- personal scripts or timers;
- key bindings;
- unrelated packages;
- unrelated Mudlet settings; or
- personal/unowned map content.

## Backups

For maps, use **Map Settings → Map Library → MY MAPS → BACKUP** before a major edit, combine, or replacement. This creates a dated local collection, not an off-computer backup. Backing up an inactive collection switches to it first.

For a local JSON export of HUD-owned rooms in the active map, enter `dghud map export my_backup local-export`, then `dghud map folder` to open the transfer folder. Exporting does not upload the map. Copy backups outside the profile for protection against profile loss.

For full profile protection, periodically back up the Mudlet profile while Mudlet is closed. Include `DGHUDData` if you want to retain chat, collections, settings, logs, and diagnostics.

## Deleting local data

Use specific in-HUD cleanup controls whenever possible:

- map commands remove only previewed DGHUD-owned map data;
- deleting a map collection affects only that selected collection;
- `dghud chat clear` clears the visible chatbox while keeping saved logs; `dghud chat clear saved confirm` permanently deletes saved DGHUD chat logs, so back them up first; and
- package recovery should use `dghud recover`, not deletion of the entire data directory.

Before deleting files manually, close Mudlet and make a backup. The operation may not be recoverable after backups are removed.

## Community map submissions

Maps can be uploaded through the built-in library without a GitHub account. Sharing starts the upload directly, using map data and creator/publisher credit derived from the character displayed by the HUD, with a fallback if unavailable. Anonymous submission means no GitHub login is needed; it does not mean the map has no creator credit. A successful submission enters owner review before public publication. Local **BACKUP** and export commands do not share maps.

Downloaded maps become separate local collections or new combined copies. Editing and reuploading a downloaded map does not silently overwrite the original creator's publication.

See [Automapper and Map Library](AUTOMAPPER_AND_MAP_LIBRARY.md).

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

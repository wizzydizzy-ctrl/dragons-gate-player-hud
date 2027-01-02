# DGHUD Automapper and Map Library Guide

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

Applies to DGHUD v0.4.79. To check for an update without installing it, enter:

```text
dghud check
```

If a newer release exists, run `dghud update`. For an existing map problem, use the specific steps below rather than reinstalling the HUD.

## Choosing a map

The **Dragons Gate World Map** comes with DGHUD.

> 6,552 rooms across 32 areas. World Map layout and labels are in large part from the Merlin Client starter map, mapped by Daemon. Used with permission. See [merlinclient.com](https://merlinclient.com/).

**New coverage** includes Sky Lake, the Wolf Trap tunnels, Ice Crevasse, Pirate Island and the revised Rathan gate, gardens and library. Tanga Jungle is mapped for reference. Only Barren Beach is currently open. Search for a room or a map label in the Large Map.

**Spur – Administration Building** has a separate map for the eight rooms inside. Enter with `go build` on Shoteron Way (1327). The lobby (1328) leads southwest to the governor’s office and southeast to reception. From reception, go northeast to the council room or southeast to the clerks. Either route reaches the mayor’s office. Use `go door` in either office or retreat, and `go exit` in the lobby to return to Shoteron Way.

Every HUD update includes the World Map. When a new edition arrives and the standard **Dragons Gate World Map** is active, DGHUD saves and verifies your current map, then opens a separate editable copy of the new edition. Your own changes stay on the earlier map under **Options → Change Map → My Maps**. You can switch back and DGHUD will remember your choice. Updating the HUD with the same map edition creates no extra copy.

To keep using your edited map through future releases, rename it under **My Maps**. Personal maps, renamed copies, forks and community maps stay selected. Run `dghud map world preview` to look around or `dghud map world use` to open the included edition. Finish walking or editing first. If verification fails, check **My Maps** before retrying.

**Orange dashed lines** mark drops between rooms on the same map and floor. Hover over the starting room for known landing numbers. DGHUD clears the attempted step when you slip and records each room the server reports during a fall. Drops never become travel commands. The mapper also recognizes explicit crossings such as `jump gap`, `squeeze through crack` and `swim across river` when a room change follows.

The World Map includes **Saldaea**, **Tazanda'ar Keep**, **Spur – Sky** and **Spur – Twin Towers Mansion**. Search for `Sky over` to find the streets and landmarks beneath 348 Sky rooms. Two rooms lack a confirmed ground name. The map also adds the Palace Road and City Hall in Rathan and new paths outside the Spur.

Plan ship travel yourself. Go to Silverwake Landing, make the crossing in game and start a new walk on arrival. The World Map leaves scheduled crossings and falls out of automatic routes.

All 6,552 rooms are available offline after installation. The shipyard, warehouse, dry-docked boat and sewers are grouped under **Emjedah**. The ladder down from the warehouse, the grate and the trap have only been recorded in one direction. Check the return route before setting off. The map is a starting point for exploring. Some exits may have changed since they were recorded.

Open **Options → Change Map** or type `dghud map change`. You can also use **Map Settings → Change Map**. The small toolbar shows **⇄** when space is limited.

| What you want | What to choose |
| --- | --- |
| Look around without moving or replacing your map | **Preview World Map**. Search and browse, then close the preview. |
| Start using the included map | **Use World Map**. DGHUD saves your current map and opens an editable copy in this profile. |
| Return to a map you already use | **My Maps**, select your map, then choose **Use**. |
| Explore from scratch | **New Blank Map**. Your previous map stays under **My Maps**. |
| Download a map another player shared | **Community Maps** to open the shared library. |
| Edit rooms in Mudlet | **Native Editor**. Choose **Embedded Map** to bring back the HUD view. |

New profiles with an empty map and mapping enabled start on the World Map. If you turned mapping off, it stays off. Run `dghud mapper on` when you want to resume. The new edition opens once mapping is enabled and it is safe to switch.

### Switching from a hand-drawn or imported map

1. Finish moving. Choose **Use World Map** or enter `dghud map world use`. Wait for the confirmation message. If verification times out, use **Map Library → Report a Problem**.
2. DGHUD saves the full Mudlet map in this profile, including rooms created outside the HUD. It checks the saved file and room count before switching. Your map stays separate from the World Map.
3. To go back, choose **Options → Change Map → My Maps**, select your original map and click **Use**. Mudlet's native view shows all your rooms. The HUD drawing and walker still use only DGHUD rooms.

If a backup fails verification, keep the current map open. You can still browse with `dghud map world preview`. Do not clear or delete a map to fix a switching problem.

## Travel settings and shortcuts

Open **Map Settings → Travel** while logged in. Changes on this tab save immediately for your character and the selected map. **Standard** prefers routes around Town Square Center, sewer entrances, one-way crossings between areas, concealed passages and flights. It can use those paths when necessary. You can still select Town Square Center as your destination. **Shortest** counts steps. **Fastest** estimates the cost of crossing water. **Avoid swimming** excludes known swim exits and rooms marked as water. If no dry route is available, choose a different mode. You can keep **Avoid Fall Risks** enabled in Options with any mode.

**To keep a room out of your routes**, right-click its box on the embedded map or Large Map while logged in and stationary. A red slash marks the room. Right-click it again to clear the flag. These flags apply even when there is no alternative. You can unflag a room by number with `dghud map travel danger 1234`. Flags are saved per character and map. A read-only preview cannot change them.

**Wings** mark flights with a mapped destination. Hover over the room to see the direction and distance. Search for `flight` or use the icon legend. A flight on the map does not guarantee that your character can fly.

**Hidden passages** are remembered after a successful search and crossing. If a route needs one, the walker can still search up to three times. A failed search never creates a connection. If you lose your balance before a fall, the intended direction is discarded so the landing cannot replace that exit.

Travel estimates start at half a second per step and five seconds per swim. As you autowalk, the HUD learns separate walking and swimming times for this character on this map. **Travel** shows each average once it has samples. **Fastest**, the preview and the progress display use the same estimates. A shallow crossing or a named exit like `go shore` counts as an ordinary step unless the command calls for swimming. Delays, searches, combat and incomplete map data can change it. New deep-water notices can add an aqua marker to a confirmed room. The walker still learns the actual swim direction from a successful crossing. Unmarked water may still require a swim.

Below **25% fatigue**, new routes favor land. When water is unavoidable, the walker prefers fewer water steps and warns you before crossing. **Avoid swimming** still blocks ordinary routes through known water.

If you are in water, use `walkstop` to end any active walk, then choose **Map Settings → Travel → Find shore**. Check the destination, step count and swims. **Emergency Shore** starts that one trip if you confirm within 30 seconds. It leaves your saved route mode alone, respects room flags and locks, and refuses a marked fall. If the route changes or the offer expires, preview again.

**Auto detour** starts on. After a confirmed blocked passage, a matching wrong direction or a confirmed unexpected arrival, the walker can try one new path. It checks the current room, requires a mapped return and skips automatic detours through marked falls. Multi-stop walks keep their waypoints and stop for your input. A timeout alone never authorizes another move. Resolve a creature block before selecting **Resume walk**.

### Travel commands

| Command | What it does |
|---|---|
| `dghud map travel sethome` | Saves your current room. Add a mapped room number to use that room instead. |
| `dghud map travel home` | Walks to the saved room. |
| `dghud map travel return` | Walks back to the start of your most recent completed trip. |
| `dghud map travel via 1049 1058 1054` | Visits the mapped rooms in order, up to ten. Replace the example numbers with your own. The HUD checks every leg before starting. |
| `dghud map travel bank` | Walks to a reachable bank. You can also use `healer`, `trainer`, `merchant` or `repair`. Repair locations include the Hammer and Anvil and shops identified by your open repair tickets. |
| `dghud map travel shore` | Preview a route to the nearest known land without moving. |
| `dghud map travel escape 1047` | Confirm the one-time trip within 30 seconds. Replace 1047 with the exact room number from the preview. |
| `dghud map travel danger 1234` | Flags room 1234 for avoidance. Repeat to clear that flag. Omit the number for your current room. |
| `dghud map travel flags` | Lists flagged rooms. |
| `dghud map travel history` | Shows up to ten recent origin and destination pairs. Times cover completed trips while that pair remains in the list. |
| `dghud map travel recent 2` | Walks to the destination in history row 2. |
| `dghud map travel auto` | Toggles automatic detours. |
| `dghud map travel fastest` | Changes mode. Other choices are `standard`, `shortest` and `dry`. |

Travel totals count confirmed autowalk steps, including steps taken before a stop. Coverage counts distinct mapped rooms seen since this feature was installed. **Map Insights** still counts only completed autowalk destinations. The blocked exit summary uses the active map’s recorded failures. Travel settings and history stay on your device.

## Finding a location and walking there

1. Open **Large Map** using **↗** or `dghud map large`. Drag the window title bar to move it to another screen. If Mudlet cannot open a separate window, the map opens inside Mudlet.
   - Drag the green right or bottom edge, or use the gold lower-right corner to resize both ways.
   - **Smaller** and **Larger** (shown as **Less** and **More** in a narrow window) resize the window. **−** and **+** zoom the map.
   - Double-click the green title to enlarge or restore the window. When the map opens inside Mudlet, dragging the enlarged title restores the smaller window and moves it. If search disappears, make the window wider or taller.
   - On either DGHUD map, drag the map itself to pan. Use a mouse wheel or scroll up and down with two fingers on a trackpad to zoom. Scrolling sideways pans horizontally. Use **Recenter** or **◎** to follow your character again.
2. Search by room name, room number or service. Try `bank` and press Enter. **Icon legend** filters the list by symbol. **Areas** lets you browse another area.
   - Scroll over the results or drag the scrollbar to move through the full list. **↑** returns to the top. Scrolling over the map itself changes the zoom.
   - On your active map, click **☆** beside a room to pin it. Matching favorites come first. Click **★** to unpin. The star at the bottom filters the list to favorites. **Clear** resets the search and filters.
3. Hover over a room to see its details. Click a destination to preview the route, distance and special commands from your current room. Short marks on a room show exits with unknown destinations. A landmark label only centers the map.
4. Double-click a room on either map or in the Large Map results to start walking. This accepts the displayed return or fall warning for that walk. A single click still previews the route. After a single click, choose **Walk** or **Walk anyway?** to continue. If the route changes between clicks, check the new preview before starting. **Avoid Fall Risks** still applies.
   - To accept the same return warning on future trips, check **Remember**, then choose **Walk anyway?**. DGHUD saves the choice when the walk starts. It checks the starting room, destination, intermediate rooms, commands and warning again each time.
   - Click the same room from the same starting point and select **Forget route** to restore the prompt. Marked falls, detours and routes with repeated failures do not offer **Remember**.
5. Click **Stop** or enter `walkstop` to cancel. If the HUD offers **Find detour**, check the alternate path before starting again.

A single click previews a route on an active map. Double-clicking a selected room can start a walk. Use **Preview World Map** for browsing with movement disabled. The game must report your location before the HUD can plan a walk from it.

### Casting while walking

You can cast Vigor or another spell during an autowalk. DGHUD waits for the current step to finish and the spell delay to clear, then continues to the same destination. If the spell gives no delay, the walk continues after a short pause. Use `walkstop` to stay where you are.

### Falls and interrupted walks

If you slip and fall down during an autowalk, DGHUD waits out any delay, sends **stand** once, and waits for the game to confirm you are standing. If you are still in the same room and the exit is unchanged, it retries the step and continues to your destination. It retries up to three times per step. Use **walkstop** to cancel.

Check the room number in the fall warning. To review a marked crossing before walking, click once. Double-clicking to walk accepts the warning for that trip. Turn on **Options → MOVEMENT & ROUTES → Avoid Fall Risks** to look for a route around marked rooms. If none exists, the HUD stays put. This setting starts off. It cannot detect unmarked hazards.

An unexpected arrival stops the walk and keeps the destination. Wait for the game to confirm the new room, then review **Retry route** or **Find detour**. If the fall takes you to another room, DGHUD stops so you can check where you landed. A preview can show an exit that failed at least twice on this map. Use `dghud map review failures` to check the list.

### Hidden passages

If the game cannot see a named passage during an automatic walk, DGHUD searches for it up to **three times at this step**. For example, if `go shaft` fails, the HUD sends `search room for shaft`. When the game reports **You find a dark shaft.**, the walker waits out the search delay, verifies your location and route, and retries `go shaft`. It keeps your original destination. Numbered passages keep their number when crossed.

On the way to Emjedah, the path in the Thicket and the slightly hidden trail in the Brambles get separate search attempts. If Mudlet misses a movement notification, DGHUD can still search when the game confirms your position and the saved route matches a known hidden crossing.

If another command interrupts a move, the mapper waits for the outstanding room changes before tracking new exits. Once those moves have finished, you can start a walk immediately.

A different object does not count as a discovery. If three attempts miss, the response never arrives, the exit changes, or your location is uncertain, the walker stops. **Stop**, `walkstop`, manual movement or a disconnect cancels pending attempts. Ordinary compass failures and locked doors stay manual. No keys, combat actions or unlock commands are sent.

### Crossing deep water

An **aqua wave (≋)** marks a room where swimming or treading water has been observed. Look for it on either map. In the Large Map, search for `swim` or `aqua`, or select **Swimming (aqua)** in the icon legend. A water source alone does not qualify. When you leave a marked room, the walker sends `swim` before each compass direction, even on a route you have never taken. Directions from land or unmarked shallows stay ordinary. Special exits such as `go lake` and `go shore` keep their own commands.

When the game tells you to swim in an unmarked room, DGHUD retries the blocked direction once. For example, if the game rejects `sw` at New South Lake, the walker sends `swim sw`. It waits for the next room and any movement delay before continuing your route. DGHUD marks the room when it can confirm your location. A successful swim also saves that specific crossing.

If the game refuses the swim, the walk stops. You can cancel a pending swim with `walkstop`. Directions you type yourself stay manual.

### Recovering a walk and browsing the map

If a walk stops because you need to stand, open a door or resolve a failed swim, handle the obstacle and choose **Retry route** to review the walk from your confirmed room. **Find detour** avoids the blocked step. Clicking your current room also stops a walk.

Search the large map by room number, name, service or a word on a map label. A label takes you to its position on the map. Select an actual room to plan a route. Use `dghud map area Emjedah` to browse the embedded map and `dghud map area here` to return. Drag to pan, scroll vertically to zoom or use a horizontal trackpad gesture to pan.

When you pan away, **Browsing** means that view stays where you put it as you move. Each map follows your room independently. Click **Recenter** on the Large Map or **◎** above the embedded map to return to your latest room and follow it again. Recentering leaves your walk running.

Your existing collection stays selected after an update. Open **Change Map** to preview the revised World Map before choosing it. Each new map revision gets a separate editable copy. A connection in the map is not a guarantee that the passage is open in game.

## Using the automapper

The automapper works automatically while you explore. Move normally and the HUD saves each room using its unique Dragons Gate room number.

It understands:

- `n`, `ne`, `e`, `se`, `s`, `sw`, `w`, and `nw`
- `up`, `down`, `in`, and `out`
- Commands such as `swim north`
- Doors, gates, portals, arches, paths, and other special travel commands
- Named or abbreviated objects: `go store`, `go pawnshop`, `go tav`, `go hole`, and `go exit`

Revisiting a room updates the existing mapped room instead of creating a duplicate.

Special travel stays on the current map by default. A newly discovered destination is placed beside the room you left; the mapper prefers continuing in your direction of travel, avoids ordinary exits and occupied coordinates, and then chooses the next deterministic adjacent space. Existing rooms keep their saved coordinates. If a travel type should begin a separate submap, enable it under **Options → Map Settings → Tools**. Gates, portals, doors, arches, paths, and other special travel can each be enabled independently. The return connection is learned after you travel back through it.

### Finding services and drops

Search by the current room name or room number. In Rathan, try **Central Plaza, Rathan** (5641) or **Bank, Rathan** (5649). The trainer at Temple Elindale is in **1702**. Fort Tarath and Rathan have pawnshops in **5521** and **5627**.

A **!** marks a known drop or fall risk. Check the preview in either map size before starting a walk. On Demon Slope near **5601**, a slip can take you into the Icy Crevasse. If the game moves you to a different room, check your position before continuing. The warning never creates a walk command.

For the current package's revision, use **Options → Change Map → Preview World Map**, then **Use World Map** if you want an editable copy. The old copy and your own edits remain in **My Maps**.

### What the connecting lines mean

- **Solid lines:** ordinary directional exits, such as north or southwest.
- **Dotted teal lines:** a saved connection that needs a command such as `go door` or `go portal`. The exact command is saved for automatic walking; it is not replaced with a compass direction.
- A dotted line does **not** promise a return trip. Travel back normally to teach the mapper the return command.

Existing saved special connections receive dotted lines when their current area is activated. A room that was never connected cannot be repaired by guessing from its position: revisit it through its entrance, then use its exit to teach both routes. There is no need to clear the map.

The HUD leaves hand-drawn custom lines and existing room positions alone. If you edit or delete one of its dotted lines, it respects that choice. After manually moving rooms, use the **Center button** to refresh any unchanged HUD-generated dotted connections. Different areas or levels keep their saved travel links, but do not get a misleading line drawn across the current floor.

For very large areas, decorative line generation is limited to 1,000 rooms and 4,096 special exits per area. This safety limit does not remove rooms or travel connections.

## Map controls

The controls above and below the embedded map are:

- **−** — Zoom out.
- **Center button** — Recenter on your current room.
- **+** — Zoom in.
- **Compass buttons** — Turn on **OPTIONS → MOVEMENT & ROUTES → MOVEMENT BUTTONS** for the compass and the four GO buttons. They start off. Your map and keyboard controls remain available.
- **MAP SETTINGS** — Open all mapper controls.
- **Click a known room** — Preview a route on your active map.
- **Change Map** — Switch maps or open a read-only preview.
- **Large Map** — Browse locations, search by service and view the icon legend.

You can also enter:

```text
walkto 176
```

Replace `176` with a known mapped room number.

```text
walkstop
```

Stops an automatic walk.

```text
mapcenter
```

Centers the map on your current room.

```text
dghud mapstatus
```

Shows the mapper's current room, walking status, and latest error.

## Naming areas and subareas

Stand inside the map you want to name, then open **OPTIONS → MAP SETTINGS → TOOLS**.

1. Enter the main area name, such as `Spur`.
2. Click **NAME CURRENT AREA**.
3. Enter the smaller subarea name, such as `Town Square`.
4. Click **NAME CURRENT SUBAREA**.
5. Click **SAVE**.

The mapper should then display:

```text
Spur - Town Square
```

Names are friendly labels only. The game's permanent room numbers remain unchanged.

If you manually move a mapped room to another area in Mudlet, newly discovered rooms reached from it follow that room's **current area**. You do not need to clear or restart the mapper. Rooms already mapped elsewhere keep their existing area and position. An explicitly enabled separate-submap option still applies to newly discovered special-travel destinations.

## Special-travel settings

Use **Map Settings → Tools** to choose which kinds of travel create a separate submap.

- Gates
- Portals
- Doors
- Arches
- Paths
- Other special travel

All six settings default to **OFF**. Turn a setting **ON** only when that travel type should lead to a separate map.

Changing this setting affects newly discovered destinations. It does not move rooms that were already mapped.

You can also adjust map height, map height percentage, zoom limits, zoom step, autowalk timeout, special-travel detection timeout, and whether automapping is enabled.

Turning automapping off hides or pauses the mapper without deleting saved maps:

```text
dghud mapper off
dghud mapper on
dghud mapper status
```

## Review your routes and favorite rooms

Open **Options → Map Insights**, **Map Settings → Insights** or type `dghud map insights`. Each character has a favorite list for the current World Map in this Mudlet profile. The list survives World Map updates and resets. Walk counts, older saved maps and personal copies keep their own records.

**Recovering favorites after a map update** is automatic. When the current World Map is active, DGHUD checks this character’s saved stars once, starting with the current map and then earlier bundled maps, newest first. It adds matching rooms up to the 32-star limit. The old files stay intact. Keep the previous maps in **My Maps** until you have checked each character. Older stars cannot be recovered if the earlier map record or personal favorite data is gone. Once the list is saved, removing stars is permanent, even when you remove the last one.

- **Walks** counts completed autowalks. A 30-step walk adds one to the destination. The starting room and the 29 rooms along the way get zero. Manual movement, teleports, canceled walks and interrupted walks you finish yourself add nothing.
- **Steps** estimates how many mapped moves it takes to get there from the room shown at the top. **Here** is your current room. A dash means the HUD could not confirm a route. Click **Refresh** after moving.
- Click a room name to preview it without moving. Use **☆** beside a room to pin it in the Large Map. The star in the heading switches between favorites and the full ranking. You can star a room before walking there. It appears in favorites with zero walks until you complete an autowalk to it.

**Updating from v0.4.57**

Old visit totals included every room along a route, so walk counts start fresh. To keep the old shared stars for a character, log in with that character, select the map and type `dghud map favorite import`. This adds missing favorites up to the 32-room limit. Other characters keep their own choices.

Type `dghud map review` for a summary of the current map. The review remembers recent observations in this profile, separately for each map collection. It never walks, teleports or changes the map for you.

| Command | What to look for |
| --- | --- |
| `dghud map insights` | Open destination rankings, step estimates and favorites. |
| `dghud map review failures` | Exits that repeatedly failed and any confirmed alternative command for the same destination. |
| `dghud map review areas` | Newly discovered rooms where a reported area differs from the matching World Map entry. Check before moving a room. |
| `dghud map review branches` | Directions reported in a room that still lack a mapped connection. Add a page number, for example `dghud map review branches 2`. |
| `dghud map review frequent` | Your character’s most frequent completed autowalk destinations. |
| `dghud map favorite` | While stationary, add or remove this room. Use `dghud map favorite 2579` for a specific mapped room. |
| `dghud map favorite list` | Show this character’s favorites on the active map. |
| `dghud map favorite import` | Copy old shared stars to the active character without changing walk counts. |

Each character can save 32 favorites per map and walk counts for 512 recent destinations and up to 16,384 older destinations. Each map keeps 64 failure records and 128 remembered routes. Map exports exclude these personal notes. Replacing the native map outside the collection manager can leave old notes attached to the same collection.

For the overgrown passage between rooms 8454 and 8455, seeing **You find an overgrown path.** now lets the walker continue after the delay. It tries up to three searches. A failed special exit can also learn a different command during the session when you try it yourself and the map and game confirm the same destination. Switching maps clears those walking preferences. Always review one-way warnings before continuing.

## Using the Map Library

Open **OPTIONS → MAP SETTINGS → MAP LIBRARY**, or enter:

```text
dghud map library
```

The library has two sections: **MY MAPS** and **SHARED LIBRARY**.

### Reset to World Map

If the map is blank or looks wrong after an update, finish walking and open **Options → Map Settings → Map → Reset to World Map**. You can also use **Options → Change Map → Reset to World Map** or type `dghud map world reset`. All three show the same confirmation.

Choose **Reset Map** to turn on the mapper and open a fresh copy of the World Map included with your installed HUD. The HUD saves your current map and checks the backup first. Your edits stay on the previous copy. To switch back, open **Options → Change Map → My Maps**, select that copy and choose **Use**.

Each reset adds a separate map to this profile. **Use World Map** reopens your existing copy if you just want to switch maps.

### My Maps

This section contains the map collections saved in your Mudlet profile.

Select a map and choose:

- **USE** — Switch to that map collection.
- **RENAME** — Give it a clearer name.
- **DUPLICATE & EDIT** — Create an editable copy without changing the original.
- **BACKUP** — Create a dated backup collection in **MY MAPS**. Selecting an inactive map for backup switches to that map first.
- **SHARE SELECTED MAP** — Submit it to the community library.
- **DELETE** — Delete that saved collection. You must switch away from an active map first.

Use the name field near the top before choosing **RENAME** or **DUPLICATE & EDIT**.

For a portable local JSON export of HUD-owned rooms in the active map, enter `dghud map export my_backup local-export`, then `dghud map folder` to open its folder. Exporting does not submit anything for review. Copy important backups outside the profile for protection against losing the profile itself.

### Finding community maps

Open **SHARED LIBRARY**, then click **FIND SHARED MAPS**.

You can search by map name, area name, subarea name, or creator. You can also filter the results by **ALL**, **FULL MAPS**, **AREAS**, or **SUBAREAS**.

Select a result before choosing a download action.

### Download as New — recommended

**DOWNLOAD AS NEW** creates and activates a separate editable map collection. Your previous collection is saved, and you can switch back under **MY MAPS**.

### Add to Current Map

**ADD TO CURRENT MAP** creates a new combined editable collection containing your current map and the downloaded map. Your original collections remain available.

If the same room number exists in both maps, choose:

- **CURRENT MAP WINS** — Keep your version of overlapping rooms.
- **DOWNLOADED MAP WINS** — Use the downloaded version.
- **SKIP COLLISIONS** — Do not import overlapping areas.
- **CREATE COMBINED MAP** — Finish creating the new collection.

Room numbers are permanent game identifiers, so review collision choices carefully.

### Replace Current

**REPLACE CURRENT** replaces the active map with the downloaded map. DGHUD creates a backup first and requires a second warning click. Use this only when you intentionally want to replace everything in the active collection.

### Update My Copy

**UPDATE MY COPY** downloads the newest library version of a map you previously downloaded. Select the same shared map entry first. Be careful if you have made personal changes to your copy.

DGHUD finds a matching downloaded collection, switches to it if needed, creates a dated backup, and replaces that copy with a fresh download. Personal additions are preserved in the backup, not merged into the refreshed copy.

### Importing a local backup

Enter `dghud map folder` to open the transfer folder. Place a DGHUD JSON export there using a simple filename such as `my_backup.json`, then enter:

```text
dghud map import my_backup
```

Read the preview. For overlaps, choose **KEEP MY MAP**, **USE SHARED MAP**, or **SKIP THIS AREA**, then **FINISH INSTALLING**. These labels are also used for local-file imports. **USE SHARED MAP** can replace overlapping HUD-owned rooms; unrelated personal rooms are protected. This import updates the active map rather than creating a separate collection, so back it up first. Enter `dghud map import cancel` to cancel the preview.

## Editing downloaded maps

Downloaded maps are editable. To protect your work:

1. Select the map under **MY MAPS**.
2. Choose **DUPLICATE & EDIT**.
3. The copy becomes active automatically. Use **RENAME** if you did not enter a name before duplicating.
4. Continue exploring and making additions.

Your changes never alter the original creator's uploaded map.

## Sharing a map

Under **MY MAPS**:

1. Select the map you want to share.
2. Click **SHARE SELECTED MAP**.
3. Wait for the upload result and keep its submission reference.

No GitHub account is required. Clicking **SHARE SELECTED MAP** starts the upload directly; there is no separate name-and-creator form. DGHUD uses the current character name supplied by the game as creator credit, or `Unknown` if unavailable. Map data and that credit are submitted for owner review before public publication. Review the selected collection and your current character before clicking Share.

If you downloaded someone else's map, improved it, and want to share your version:

1. Use your editable copy.
2. Find its original entry under **SHARED LIBRARY**.
3. Select it.
4. Click **UPLOAD MY VERSION**.

Your upload becomes your own submitted version. It does not overwrite the original creator's map.

## Fixing a bad map

Before deleting map data, stop any active walk:

```text
walkstop
```

Open **Map Settings → Tools** to find the cleanup controls.

- **DELETE CURRENT MAP** — Remove only the map or submap containing your current room.
- **Clear all maps…** — Remove every DGHUD-owned map and start fresh.

Cleanup uses a two-step confirmation. Read the preview, wait at least one second when clearing everything, and click the confirmation button again within 30 seconds.

DGHUD only deletes rooms it can verify belong to the HUD. It will not intentionally delete unrelated personal Mudlet maps.

Advanced cleanup commands include:

```text
dghud map delete room 176
dghud map clear current
dghud map clear submap 900
dghud map clear area Dragons Gate - Training Grounds
dghud map clear all
dghud map cancel
```

## Reporting a mapper problem

If mapping, downloading, uploading, or cleanup fails:

1. Open **MAP SETTINGS → MAP LIBRARY**.
2. Click **REPORT A PROBLEM**.
3. Wait for the report result and keep its reference. Clicking the button sends the newest sanitized failure report directly.

No GitHub account is required, and chat logs or passwords are not included.

You can also enter:

```text
dghud map debug
```

This sends a sanitized mapper report and gives you a reference number.

For a local mapper report without uploading it, enter `dghud map debug folder`. DGHUD saves the diagnostic and opens its folder.

[Back to the Complete DGHUD Guide](DGHUD_GUIDE.md)

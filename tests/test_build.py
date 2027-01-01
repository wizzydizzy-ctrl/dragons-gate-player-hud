import hashlib, json, re, subprocess, sys, tempfile, unittest, zipfile
from xml.etree import ElementTree
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
EXPECTED_EDITION='player'
EXPECTED_REPOSITORY='dragons-gate-player-hud'
EXPECTED_VERSION='0.4.74'
class BuildTest(unittest.TestCase):
    def test_packed_comments_leave_literals_and_source_lines_intact(self):
        import runpy
        package = runpy.run_path(str(ROOT/"scripts/build.py"))["package_module"]
        self.assertEqual(package('-- intro\n  -- note\nreturn "--content"\n'), '\n\nreturn "--content"\n')
        self.assertEqual(package('  if a then\n\treturn "   keep   "\n  end'), 'if a then\nreturn "   keep   "\nend')
        for literal in ('[=[\n-- literal\n]=]', '"abc\\\n-- part"', '"abc\\z\n-- part"'):
            self.assertEqual(package('return '+literal), 'return '+literal)

        pattern = '  return "\\27%[[%d;]*m"'
        self.assertEqual(package(pattern),pattern.lstrip())
        for block in ("[=[  \n  hi\n]=]", "--[[\n  hi\n]]"):
            code=pattern+'\n  '+block
            self.assertEqual(package(code),code)

    def run_lua(self, source, cwd):
        completed=subprocess.run(['lua','-'],input=source,text=True,cwd=cwd,capture_output=True)
        self.assertEqual(completed.returncode,0,completed.stdout+completed.stderr)

    def test_reviewed_world_map(self):
        # Before replacing this pin, record the outgoing digest and room count
        # in PREVIOUS in src/world_map.lua so default copies can upgrade.
        payload=(ROOT/'data'/'WorldMap.json').read_bytes()
        # Change the pin only after reviewing the next public data revision.
        self.assertEqual(hashlib.sha256(payload).hexdigest(),
                         'f12d58d1fe62aaa356829215cfee6e7f7754d73944814b990aadc634d6fc5beb')
        doc=json.loads(payload)
        self.assertEqual((doc['format'],doc['game'],doc['version']),('dghud-world','dragons-gate',1))
        self.assertEqual(len(doc['zones']),32)
        self.assertEqual(sum(len(z.get('labels',[])) for z in doc['zones']),685)
        rooms=[r for z in doc['zones'] for r in z['rooms']]
        ids={str(r['id']) for r in rooms}
        self.assertEqual((len(rooms),len(ids)),(6552,6552))
        indexed={r['id']:r for r in rooms}
        zones={r['id']:z['zone'] for z in doc['zones'] for r in z['rooms']}
        self.assertEqual(len({(zones[r['id']],r['x'],r['y'],r['z']) for r in rooms}),len(rooms))
        for room_id in (261,262,265,2568,2569,2570,*range(2573,2580),2587,2588,
                        *range(2624,2633),2634,2635,2638,*range(2640,2656)):
            self.assertEqual(zones[room_id],'Emjedah')
        self.assertEqual(zones[286],'Spur – Sewers')
        for room_id,name in ((5632,'Southern Plaza'),(5641,'Central Plaza'),
                             (5642,'Eastern Plaza'),(5648,'Northeastern Plaza'),(5649,'Bank')):
            self.assertEqual(indexed[room_id]['name'],name+', Rathan')
            self.assertEqual(zones[room_id],'Rathan')
        self.assertIn('water',indexed[5641]['callouts'])
        self.assertIn('bank',indexed[5649]['callouts'])
        self.assertIn('train',indexed[1702]['callouts'])
        hazards={r['id'] for r in rooms if 'fall' in r.get('callouts',[])}
        self.assertEqual(hazards,{982,984,1295,1676,5145,5154,5160,5166,5404,5601,5844,5904,8611,8614,8618,9590,11944,12109})
        self.assertFalse(any(e['cmd']=='fall' for r in rooms for e in r.get('special',[])))
        for outside,inside in ((5515,5521),(5635,5627)):
            self.assertIn('shop',indexed[inside]['callouts'])
            self.assertIn({'cmd':'go pawnshop','to':inside},indexed[outside]['special'])
        for room_id in (4205,4206,4207,4209,4210):
            self.assertEqual(zones[room_id],'Spur – Outskirts')
        def passages(room_id):
            return {e['cmd']:e['to'] for e in indexed[room_id].get('special',[])}
        self.assertEqual(zones[1327], 'Spur')
        self.assertEqual(indexed[1327]['exits'], {'east':12609, 'west':1326})
        self.assertEqual(passages(1327), {'go build':1328})
        self.assertEqual(passages(1328), {'go exit':1327})
        building = {i for i,zone in zones.items() if zone=='Spur – Administration Building'}
        self.assertEqual(building, set(range(1328,1336)))
        # Check the entire loop and the two distinct, bidirectional office doors.
        diagonal = {'southeast':('northwest',1,1), 'southwest':('northeast',-1,1)}
        for source,direction,target in ((1328,'southwest',1334),(1328,'southeast',1329),
                (1330,'southwest',1329),(1330,'southeast',1331),
                (1329,'southeast',1332),(1331,'southwest',1332)):
            a,b = indexed[source], indexed[target]
            reverse,dx,dy = diagonal[direction]
            self.assertEqual(a['exits'][direction], target)
            self.assertEqual(b['exits'][reverse], source)
            self.assertEqual((b['x']-a['x'], b['y']-a['y'], b['z']-a['z']), (dx,dy,0))
        for office,retreat in ((1331,1333),(1334,1335)):
            self.assertEqual(passages(office), {'go door':retreat})
            self.assertEqual(passages(retreat), {'go door':office})
        self.assertEqual(sum(len(indexed[i].get('exits',{})) for i in building),12)
        self.assertEqual(sum(len(passages(i)) for i in building),5)
        self.assertEqual(sum(len(r.get('falls',[])) for r in rooms),19)
        for row in rooms:
            for landing in row.get('falls',[]):
                self.assertIn(landing,indexed)
                self.assertNotEqual(row['id'],landing)
                self.assertIn('fall',row['callouts'])
        self.assertEqual(indexed[8613]['exits'], {'west':8612, 'east':8614})
        self.assertEqual(indexed[8613]['walked'], {'west':True, 'east':True})
        self.assertEqual(indexed[5919]['exits'], {'north':5920, 'south':5918})
        self.assertEqual(indexed[5919]['walked'], {})
        self.assertEqual(indexed[1043]['exits'], {'north':1006, 'east':1044, 'south':1122})
        for i, key in ((1006,'south'), (1044,'west'), (1122,'north')):
            self.assertEqual(indexed[i]['exits'][key], 1043)
        self.assertEqual(indexed[5611]['name'], 'Main Gate, Rathan')
        self.assertEqual(indexed[3324]['drink'], 'black marble fountain')
        self.assertEqual(sum('Silverwake Landing' in l['text'] for z in doc['zones']
                             for l in z.get('labels', [])), 2)
        self.assertNotIn('northeast', indexed[5904]['exits'])
        self.assertEqual(indexed[5904]['falls'],[5906])
        self.assertEqual(indexed[5601]['falls'],[8611])
        self.assertEqual(indexed[8611]['falls'],[8613])
        self.assertEqual(indexed[5601]['exits']['northwest'],5602)
        self.assertNotIn('go ladder',passages(5601))
        self.assertEqual(passages(8613)['go ladder'],5601)
        self.assertEqual(passages(8634),{'go 2nd stair':8631,'go stairs':8637})
        self.assertEqual(passages(8640),{'go stair':8637})
        self.assertEqual(passages(12323)['go stairway'],12332)
        self.assertEqual(passages(12336)['go portal'],12340)
        self.assertEqual(zones[12341],'Tarath Bends')
        self.assertEqual(indexed[8626]['exits']['southwest'],8625)
        self.assertEqual(indexed[5624]['exits']['north'],12004)
        self.assertEqual(indexed[12004]['exits'],{'north':12005,'south':5624})
        self.assertNotIn('south',indexed[5632]['exits'])
        self.assertEqual(passages(5632)['go gate'],12005)
        self.assertEqual(passages(12005)['go gate'],5632)
        self.assertEqual(indexed[12005]['exits']['south'],12004)
        self.assertFalse({5652,5681,5682}.intersection(indexed))
        self.assertEqual(passages(5679)['go double doors'],5680)
        self.assertEqual(passages(5680)['go double doors'],5679)
        self.assertEqual(indexed[10036]['altarOf'],'Odarous')
        self.assertEqual(indexed[12109]['falls'],[12110])
        self.assertEqual(zones[2318],'Tanga Jungle')
        self.assertEqual(indexed[2318]['name'],'Barren beach')
        self.assertEqual(passages(2318)['go archway'],5641)
        self.assertEqual(passages(5641)['go archway'],2318)
        self.assertNotIn(2352,passages(2339).values())
        self.assertEqual({(r['id'],e['cmd'],e['to']) for r in rooms
                          for e in r.get('special',[]) if e['cmd'].startswith('fly ')},
                         {(9897,'fly up 20',2587),(2587,'fly down 10',9897),
                          (12109,'fly down 50',12110),(1436,'fly up 40',4285),(4238,'fly down 40',1491)})
        for label in ('Sky Lake','Pirate Island','Hithual Tunnel','Thief Training','Dry Docked Boats'):
            self.assertTrue(any(l['text']==label for z in doc['zones'] for l in z.get('labels',[])),label)
        for start,area in ((11598,"Saldaea"),(3457,"Saldaea - Tazanda'ar Keep"),
                           (4285,"Spur – Sky"),(2163,"Spur – Twin Towers Mansion")):
            self.assertEqual(zones[start],area)
        self.assertEqual(indexed[4285]['name'],'Sky over Town Square South')
        self.assertEqual(sum(r['name'].startswith("Sky over ") for r in rooms),348)
        self.assertEqual(indexed[2739]['exits']['southwest'],2742)
        self.assertEqual(indexed[5678]['exits']['northwest'],12000)
        self.assertEqual(passages(5642)['go hall'],5643)
        self.assertEqual(passages(5612),{'go portcullis':5611,'go gate':5613})
        self.assertEqual(passages(5647)['go gate'],5655)
        self.assertNotIn('north',indexed[5647].get('exits',{}))
        self.assertEqual(passages(1279)['go gate'],2163)
        self.assertEqual(passages(2163)['go gate'],1279)
        for room,command in ((1451,'go trapdoor'),(11597,'go gangway'),(11598,'go gangplank'),
                             (3223,'go stairs'),(2204,'go mirror')):
            self.assertNotIn(command,passages(room))
        for r in rooms:
            self.assertNotIn(r['id'],r.get('exits',{}).values())
            self.assertEqual(len(passages(r['id'])),len(r.get('special',[])))
            self.assertFalse({'heardBy','keyed','notWays','held','pinned','refused'}.intersection(r))
        self.assertNotIn('go rope',passages(2587))
        self.assertEqual(passages(2587)['go door'],2630)
        self.assertEqual(passages(1775)['go book'],1779)
        for start,cmd,end in ((2624,'go ladd',2579),(2568,'go grate',261),(265,'go trap',253)):
            self.assertEqual(passages(start)[cmd],end)
            self.assertNotIn(start,passages(end).values())
        self.assertNotIn(4209,passages(4208).values())
        for room in rooms:
            for dest in room.get('exits',{}).values():
                if dest is not None:
                    self.assertIn(str(dest),ids)
            for edge in room.get('special',[]):
                self.assertIn(str(edge['to']),ids)
                self.assertFalse(edge.get('guess'))
                self.assertNotRegex(edge['cmd'],r'[;|\r\n]')

    def test_build_emits_verified_owned_package(self):
        with tempfile.TemporaryDirectory() as td:
            defaults=(ROOT/'src/defaults.lua').read_text()
            self.assertEqual(re.search(r'version\s*=\s*"([^"]+)"',defaults).group(1),EXPECTED_VERSION)
            self.assertEqual(re.search(r'edition\s*=\s*"([^"]+)"',defaults).group(1),EXPECTED_EDITION)
            owner=re.search(r'github\s*=\s*\{\s*owner="([^"]+)"',defaults).group(1)
            repository=re.search(r'github\s*=\s*\{[^}]*repository="([^"]+)"',defaults).group(1)
            self.assertEqual(repository,EXPECTED_REPOSITORY)
            subprocess.run([sys.executable,str(ROOT/'scripts/build.py'),'--output',td,'--owner',owner,'--repository',repository],check=True)
            self.assertEqual({path.name for path in Path(td).iterdir()},{'DragonsGateHUD.mpackage','DGHUDRecovery.mpackage','DGHUDMigration.mpackage','manifest.json'})
            package=Path(td)/'DragonsGateHUD.mpackage'; manifest=json.loads((Path(td)/'manifest.json').read_text())
            recovery=Path(td)/'DGHUDRecovery.mpackage'; self.assertTrue(recovery.exists())
            migration=Path(td)/'DGHUDMigration.mpackage'; self.assertTrue(migration.exists())
            with zipfile.ZipFile(recovery) as z:
                self.assertEqual(z.read('config.lua'),b'mpackage = "DGHUDRecovery"\n')
                recovery_xml=z.read('DGHUDRecovery.xml').decode()
                self.assertIn('<packageName>DGHUDRecovery</packageName>',recovery_xml)
                self.assertIn('<version>1.7.0</version>',recovery_xml)
                self.assertIn(f"local runtime={{version=&#x27;1.7.0&#x27;,owner=&#x27;{owner}&#x27;,repository=&#x27;{repository}&#x27;}}",recovery_xml)
                self.assertIn('^dghud recover$',recovery_xml)
                self.assertIn('pcall(tempAlias',recovery_xml)
                self.assertIn('runtime.alias=alias',recovery_xml)
                self.assertNotIn('<AliasPackage>',recovery_xml)
                self.assertIn('hud._update_reinstall_pending=true',recovery_xml)
                self.assertIn(f'https://github.com/{owner}/{repository}/releases/latest/download/DragonsGateHUD.mpackage',recovery_xml)
                recovery_script=ElementTree.fromstring(recovery_xml).findtext('.//Script/script')
                recovery_probe=Path(td)/'recovery-probe.lua'; recovery_probe.write_text(recovery_script)
                self.run_lua('assert(loadfile('+json.dumps(str(recovery_probe))+'))',td)
                self.assertIn('hud._view_handoff=nil',recovery_script)
                self.assertIn('controller.update_preserve_view=nil',recovery_script)
                self.assertNotIn('controller.update_preserve_view=true',recovery_script)
                self.assertIn('recovery.."/DragonsGateHUD.mpackage"',recovery_script)
                self.assertNotIn('tempTimer(0.15',recovery_script)
                self.assertIn('hud~=retired',recovery_script)
                self.assertIn('Reinstalled and verified DragonsGateHUD',recovery_script)
                self.assertIn('removeThenInstall(300)',recovery_script)
                self.assertIn('Personal data preflight failed; nothing was removed',recovery_script)
                self.assertIn('DGHUDMigration',recovery_script)
                self.assertGreaterEqual(recovery_script.count('preserveData()'),2)
                self.assertIn('Final personal data sync failed; nothing was removed',recovery_script)
                self.assertIn('type(lfs.symlinkattributes)~="function"',recovery_script)
                self.assertIn('could not prove the legacy HUD data directory is absent',recovery_script)
                self.assertLess(recovery_script.index('preserveData()'),recovery_script.index('uninstallPackage("DragonsGateHUD")'))
                self.assertNotIn('Reinstalled DragonsGateHUD.',recovery_script)
            with zipfile.ZipFile(migration) as z:
                self.assertEqual(z.namelist(),['DGHUDMigration.xml','config.lua'])
                self.assertEqual(z.read('config.lua'),b'mpackage = "DGHUDMigration"\n')
                migration_xml=z.read('DGHUDMigration.xml').decode()
                self.assertIn('<packageName>DGHUDMigration</packageName>',migration_xml)
                migration_root=ElementTree.fromstring(migration_xml)
                bridge_source=(ROOT/'src/migration_bridge.lua').read_text()
                bridge_version=re.search(r'Bridge=\{version="([^"]+)"',bridge_source).group(1)
                self.assertIn(f'<version>{bridge_version}</version>',migration_xml)
                self.assertEqual({node.text for node in migration_root.findall('.//packageName')},{'DGHUDMigration'})
                migration_script=migration_root.findtext('.//Script/script')
                self.assertEqual(migration_script,bridge_source)
                self.assertIn('^dghud safe update$',migration_script)
                self.assertIn('copyVerified',migration_script)
                self.assertIn('.dghud-migration',migration_script)
                self.assertIn('state=="committed"',migration_script)
                self.assertIn('_G.uninstallPackage=wrappedUninstall',migration_script)
                self.assertIn('symlinkattributes',migration_script)
                self.assertIn('DGHUDMigration=Bridge',migration_script)
                self.assertIn('tempTimer(0,Bridge.run)',migration_script)
            self.assertEqual(manifest['package'],'DragonsGateHUD')
            self.assertEqual(manifest['archive_url'],f'https://github.com/{owner}/{repository}/releases/download/v{manifest["version"]}/DragonsGateHUD.mpackage')
            self.assertEqual(manifest['view_schema'],5)
            self.assertRegex(manifest['view_contract'],r'^[0-9a-f]{64}$')
            expected_contract=hashlib.sha256()
            for filename in ('view.lua','options_view.lua','list_order_view.lua','refresh_view.lua','map_panel.lua','map_list.lua','inventory_care_view.lua','account_view.lua','account_reports.lua','journal_view.lua','roll_insights_view.lua','character_insights_view.lua','insight_details_view.lua','navigation.lua','skill_settings_view.lua','chat_channels.lua','chat_sounds.lua','chat_size.lua'):
                payload=(ROOT/'src'/filename).read_bytes()
                expected_contract.update(filename.encode('utf-8')+b'\0')
                expected_contract.update(len(payload).to_bytes(8,'big'))
                expected_contract.update(payload)
            self.assertEqual(manifest['view_contract'],expected_contract.hexdigest())
            self.assertEqual(manifest['sha256'],hashlib.sha256(package.read_bytes()).hexdigest())
            with zipfile.ZipFile(package) as z:
                names=z.namelist(); self.assertEqual(names,['DragonsGateHUD.xml','DGHUDRuntime.lua','WorldMap.json','config.lua'])
                self.assertEqual(z.read('config.lua'),b'mpackage = "DragonsGateHUD"\n')
                xml=z.read(names[0]).decode(); self.assertIn('<name>DragonsGateHUD</name>',xml)
                runtime=z.read('DGHUDRuntime.lua').decode()
                self.assertIn(f'view_contract = "{manifest["view_contract"]}"',runtime)
                self.assertNotIn('__DGHUD_VIEW_CONTRACT__',runtime)
                world=z.read('WorldMap.json')
                self.assertEqual(world,(ROOT/'data'/'WorldMap.json').read_bytes())
                self.assertIn(hashlib.sha256(world).hexdigest(),runtime)
                self.assertNotIn('__WORLD_MAP_SHA256__',runtime)
                self.assertLessEqual(len(z.read('DGHUDRuntime.lua')),3*1024*1024)
                self.assertIn('DGHUD.start',runtime)
                self.assertNotIn('package.preload[&quot;layout&quot;]',xml)
                self.assertIn('package.preload["layout"]',runtime)
                self.assertIn('package.preload["chat_controller"]',runtime)
                self.assertIn('package.preload["chat_size"]',runtime)
                for module in ('repairs','server_time','inventory_care_view','character_sheet','bank_observer','account_view'):
                    self.assertIn(f'package.preload["{module}"]',runtime)
                self.assertIn('package.preload["wealth_display"]',runtime)
                self.assertNotIn('&lt;/green&gt;',xml)
                self.assertIn('[DGHUD Update]<reset> Installed version',runtime)
                self.assertIn('if not SHA256 then SHA256=require("sha256") end',runtime)
                self.assertIn('pcall(Adapter.prepareDataDirectory)',runtime)
                self.assertIn('/DGHUDData',runtime)
                root=ElementTree.fromstring(xml)
                scripts={node.findtext('name'):node.findtext('script') for node in root.findall('.//Script')}
                self.assertEqual(list(scripts),['DGHUD Bootstrap'])
                bootstrap=scripts['DGHUD Bootstrap']
                self.assertIn('/DragonsGateHUD/DGHUDRuntime.lua',bootstrap)
                self.assertIn('HUD startup is still loading',bootstrap)
                self.assertLess(len(xml),20000)
                probe_home=Path(td)/'bootstrap-probe'; probe_package=probe_home/'DragonsGateHUD'; probe_package.mkdir(parents=True)
                (probe_package/'DGHUDRuntime.lua').write_text('DGHUD_BOOTSTRAP_PROBE=true\n')
                self.run_lua('getMudletHomeDir=function() return '+json.dumps(str(probe_home))+' end\n'+bootstrap+'\nassert(DGHUD_BOOTSTRAP_PROBE)\n',td)
                self.assertIn('local limit=3145728',bootstrap)
                for n in (0,3*1024*1024+1):
                    (probe_package/'DGHUDRuntime.lua').write_bytes(b' '*n)
                    self.run_lua('getMudletHomeDir=function() return '+json.dumps(str(probe_home))+' end\nlocal ok,msg=pcall(function()\n'+bootstrap+'\nend)\nassert(not ok and msg:find("invalid size"))\n',td)
                entry=(ROOT/'src/entry.lua').read_text()
                self.assertTrue(runtime.endswith(entry))
                module_bundle=runtime[:-len(entry)]
                required=set()
                for path in (ROOT/'src').glob('*.lua'):
                    required.update(re.findall(r'require\(["\']([^"\']+)["\']\)',path.read_text()))
                bundled=set(re.findall(r'package\.preload\["([^"]+)"\]',module_bundle))
                self.assertEqual(required-bundled,set())
                # Every packaged module needs to be invalidated during a hot update.
                resets=entry.split("for _,name in ipairs(moduleNames)",1)[0]
                self.assertEqual(bundled-set(re.findall(r"""['"]([a-z0-9_]+)['"]""",resets)),set())
                self.run_lua('package.path=""; package.cpath=""\n'+module_bundle+'\nassert(require("main"))\n',td)

                self.assertIn('DGHUD startup failed:',entry)
                self.assertIn('tempTimer(0,maintainRecoveryCompanion)',entry)
                reload_probe='''
package.path=""; package.cpath=""
getMudletHomeDir=function() return "/profile" end
local generation=1
package.loaded["special_transition"]={generation=0}
package.preload["special_transition"]=function() return {generation=generation} end
package.loaded["chat_size"]={generation=0}
package.preload["chat_size"]=function() return {generation=generation} end
package.loaded["wealth_display"]={generation=0}
package.preload["wealth_display"]=function() return {generation=generation} end
package.preload["defaults"]=function() return {} end
package.preload["settings"]=function() return {resolve=function(defaults,user) return defaults,user end} end
package.preload["mudlet_adapter"]=function() return {new=function() return {} end} end
package.preload["main"]=function()
  local special=require("special_transition")
  local chatSize=require("chat_size")
  local wealth=require("wealth_display")
  return {
    new=function() return {special=special,chatSize=chatSize,wealth=wealth,start=function() return true end,shutdown=function() return true end} end,
    installChatApi=function() end,
  }
end
package.preload["updater"]=function() return {new=function() return {} end} end
package.preload["chat_storage"]=function() return {mudletApi=function() return {} end} end
local function run_entry()
ENTRY
end
run_entry()
assert(DGHUD.controller.special.generation==1,"entry retained stale special_transition on initial load")
assert(DGHUD.controller.chatSize.generation==1,"entry retained stale chat_size on initial load")
assert(DGHUD.controller.wealth.generation==1,"entry retained stale wealth_display on initial load")
generation=2
package.preload["wealth_display"]=function() return {generation=generation} end
package.preload["special_transition"]=function() return {generation=generation} end
package.preload["chat_size"]=function() return {generation=generation} end
run_entry()
assert(DGHUD.controller.special.generation==2,"entry retained stale special_transition on reload")
assert(DGHUD.controller.chatSize.generation==2,"entry retained stale chat_size on reload")
assert(DGHUD.controller.wealth.generation==2,"entry retained stale wealth_display on reload")
'''.replace('ENTRY',entry)
                self.run_lua(reload_probe,td)

            readme=(ROOT/'README.md').read_text()
            self.assertIn(f'https://github.com/{owner}/{repository}/releases/latest/download/DGHUDMigration.mpackage',readme)
            self.assertIn(f'https://github.com/{owner}/{repository}/releases/latest/download/DragonsGateHUD.mpackage',readme)
            self.assertIn(f'gh attestation verify DragonsGateHUD.mpackage --repo {owner}/{repository}',readme)
            self.assertIn(f'gh attestation verify DGHUDMigration.mpackage --repo {owner}/{repository}',readme)

    def test_developer_package_has_its_own_identity_and_profile(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            output=Path(temp_dir)
            subprocess.run(
                [sys.executable,str(ROOT/'scripts/build.py'),'--dev-build','7','--output',temp_dir],
                check=True,
            )
            self.assertEqual({path.name for path in output.iterdir()},{'DragonsGateHUDDev.mpackage'})
            with zipfile.ZipFile(output/'DragonsGateHUDDev.mpackage') as archive:
                self.assertEqual(archive.read('config.lua'),b'mpackage = "DragonsGateHUDDev"\n')
                package=ElementTree.fromstring(archive.read('DragonsGateHUDDev.xml'))
                self.assertEqual(package.findtext('./PackageInfo/version'),f'{EXPECTED_VERSION}-dev.7')
                self.assertEqual({node.text for node in package.findall('.//packageName')},{'DragonsGateHUDDev'})
                runtime=archive.read('DGHUDRuntime.lua').decode()
                bootstrap=package.findtext('.//Script/script')
            (output/'bootstrap.lua').write_text(bootstrap)
            fake_home=output/'DragonsGateHUDDev'
            fake_home.mkdir()
            (fake_home/'DGHUDRuntime.lua').write_text('loaded = true\n')
            expected_profile=f'DGHUD Dev {EXPECTED_EDITION.title()}'
            self.run_lua(f'''
local profile = "Live profile"
local installed = {{"DragonsGateHUDDev"}}
getMudletHomeDir = function() return {json.dumps(temp_dir)} end
getProfileName = function() return profile end
getPackages = function() return installed end
cecho = function(message) assert(message:find("DGHUD DEV",1,true)) end
local launch = assert(loadfile("bootstrap.lua"))
launch()
assert(not loaded and not DGHUD)
profile = {json.dumps(expected_profile)}
for _, live in ipairs({{"DragonsGateHUD","DGHUDRecovery","DGHUDMigration"}}) do
  installed[2] = live
  launch()
  assert(not loaded and not DGHUD)
end
installed[2] = nil
launch()
assert(loaded)
''',temp_dir)
            (output/'dev-modules.lua').write_text(runtime.removesuffix((ROOT/'src/entry.lua').read_text()))
            self.run_lua(f'''
dofile("dev-modules.lua")
local defaults = require("defaults")
local settings, user = require("settings").resolve(defaults,{{schema=1,developer_build=99,update={{auto_apply=true}}}})
assert(settings.developer_build == 7)
assert(settings.version == {json.dumps(EXPECTED_VERSION+'-dev.7')})
assert(settings.package_name == "DragonsGateHUDDev")
assert(settings.update.auto_apply == false)
assert(user.update.auto_apply == true)
''',temp_dir)

    def test_build_rejects_version_different_from_defaults(self):
        with tempfile.TemporaryDirectory() as td:
            completed=subprocess.run(
                [sys.executable,str(ROOT/'scripts/build.py'),'--output',td,'--owner','ricwall','--repository','dragons-gate-hud','--version','9.9.9'],
                text=True,capture_output=True,
            )
            self.assertNotEqual(completed.returncode,0)
            self.assertIn('does not match defaults.version',completed.stderr)
if __name__=='__main__': unittest.main()

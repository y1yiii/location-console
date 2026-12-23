from pathlib import Path
import subprocess, plistlib, shutil, hashlib, json
project=Path(__file__).resolve().parents[1]
out=project/'.build/ui-checks'
app=out/'UIIntegration.app'
(app/'Contents/MacOS').mkdir(parents=True,exist_ok=True)
res=app/'Contents/Resources'
res.mkdir(exist_ok=True)
shutil.copytree(project/'Resources/Fonts',res/'Fonts',dirs_exist_ok=True)
with (app/'Contents/Info.plist').open('wb') as f:
    plistlib.dump(dict(CFBundleIdentifier='local.locationconsole.integration',CFBundleExecutable='UIIntegration',CFBundlePackageType='APPL',NSHighResolutionCapable=True,LSMinimumSystemVersion='14.0'),f)
sdk=subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
sources=sorted(p for p in (project/'Sources').glob('*.swift') if p.name!='Main.swift')+[project/'Tests/RouteRenameChecks.swift',project/'Tests/RoutePlaybackMotion.swift',project/'Tests/PlaybackControlChecks.swift',project/'Tests/ProgressContinuityChecks.swift']
subprocess.run(['xcrun','--sdk','macosx','swiftc','-D','UI_INTEGRATION_TESTING','-swift-version','5','-O','-parse-as-library','-target','arm64-apple-macos14.0','-sdk',sdk,'-module-cache-path',str(project/'.build/module-cache'),*[str(p) for p in sources],str(project/'Tests/UIIntegration.swift'),'-o',str(app/'Contents/MacOS/UIIntegration')],check=True)
subprocess.run(['codesign','--force','--sign','-',str(app)],check=True)
pause_binary=out/'PauseChecks'
pause_sources=sorted(p for p in (project/'Sources').glob('*.swift') if p.name!='Main.swift')+[project/'Tests/PauseChecks.swift']
subprocess.run(['xcrun','--sdk','macosx','swiftc','-D','UI_INTEGRATION_TESTING','-swift-version','5','-parse-as-library','-target','arm64-apple-macos14.0','-sdk',sdk,'-module-cache-path',str(project/'.build/module-cache'),*[str(p) for p in pause_sources],'-o',str(pause_binary)],check=True)
print(subprocess.check_output([str(pause_binary)],text=True))
data=Path.home()/'Library/Application Support/LocationConsole'
def route_hashes():
    paths=list((data/'SavedRoutes').glob('*.json'))+[data/'route-library.json']
    return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in paths if p.exists()}
before=route_hashes()
result=subprocess.run([str(app/'Contents/MacOS/UIIntegration'),str(out/'evidence')],capture_output=True,text=True)
print(result.stdout)
if result.returncode:
    print(result.stderr)
    result.check_returncode()
assert before==route_hashes(),'Production route data changed'
(out/'validation.json').write_text(json.dumps(dict(passed=True,productionRouteFilesUnchanged=True,routeFileCount=len(before),output=result.stdout),ensure_ascii=False,indent=2))
print('PASS: production route files unchanged')

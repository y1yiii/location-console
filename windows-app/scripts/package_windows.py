import argparse,hashlib,json,shutil,zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--commit',required=True);args=p.parse_args()
version=json.loads((root/'package.json').read_text())['version']
installer=root/'src-tauri/target/release/bundle/nsis'/f'Bifrost_{version}_x64-setup.exe'
if not installer.is_file():
 raise SystemExit(f'Current-version installer missing: {installer.name}')
out=root.parent/'dist/windows-app';out.mkdir(parents=True,exist_ok=True)
folder=out/f'Bifrost-Windows-{version}-{args.commit[:8]}';folder.mkdir()
shutil.copy2(installer,folder/installer.name)
shutil.copy2(root/'README.md',folder/'使用说明.md')
shutil.copy2(root.parent/'LICENSE',folder/'LICENSE.txt')
shutil.copytree(root/'licenses',folder/'licenses')
shutil.copytree(root.parent/'Resources/Fonts',folder/'fonts')
manifest={'version':version,'commit':args.commit,'target':'windows/amd64','installer':installer.name,'installer_sha256':hashlib.sha256(installer.read_bytes()).hexdigest(),'device_validation':'requires_user_windows_phone_test','signature':'unsigned'}
(folder/'build-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
archive=out/(folder.name+'.zip')
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
 for f in sorted(folder.rglob('*')):
  if f.is_file():z.write(f,f.relative_to(out))
digest=hashlib.sha256(archive.read_bytes()).hexdigest()
archive.with_suffix('.zip.sha256').write_text(digest+'  '+archive.name+'\n',encoding='ascii')
print(json.dumps({'archive':str(archive),'sha256':digest}))

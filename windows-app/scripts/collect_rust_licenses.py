"""Preserve license files from the resolved Rust source packages before bundling."""
import argparse,json,os,shutil,subprocess
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--target',default='x86_64-pc-windows-msvc' if os.name=='nt' else 'aarch64-apple-darwin');args=p.parse_args()
target=args.target
data=json.loads(subprocess.check_output(['cargo','metadata','--locked','--format-version','1','--filter-platform',target],cwd=root/'src-tauri',text=True,encoding='utf-8'))
out=root/'licenses/rust';out.mkdir(parents=True,exist_ok=True)
inventory=[];missing=[]
for p in data['packages']:
 if p.get('source') is None:continue
 folder=Path(p['manifest_path']).parent;name=p['name']+'-'+p['version'];dest=out/name
 files=[f for f in folder.iterdir() if f.is_file() and any(f.name.upper().startswith(x) for x in ('LICENSE','LICENCE','COPYING','NOTICE','COPYRIGHT','UNLICENSE'))]
 if p.get('license_file'):
  f=folder/p['license_file']
  if f.is_file() and f not in files:files.append(f)
 override=root/'license-overrides'/name
 if not files and override.is_dir():
  files=[f for f in override.iterdir() if f.is_file()]
 dest.mkdir(exist_ok=True)
 for f in files:
  target_file=dest/f.name
  if target_file.exists():target_file.chmod(0o644)
  shutil.copyfile(f,target_file)
  target_file.chmod(0o644)
 if not files:missing.append(name)
 inventory.append({'name':p['name'],'version':p['version'],'license':p.get('license'),'repository':p.get('repository'),'files':[name+'/'+f.name for f in files]})
(out/'inventory.json').write_text(json.dumps(inventory,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
if missing:raise SystemExit('License texts need review: '+', '.join(missing))
print('Preserved Rust dependency notices:',len(inventory))

"""Build and stage the existing Go engine with its license inventory."""
import argparse,json,os,platform,shutil,subprocess,sys,time
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--go',default='go');p.add_argument('--commit',default='local');args=p.parse_args()
target='windows/amd64' if os.name=='nt' else 'darwin/arm64'
out=root/'.engine-packages'/(args.commit[:8]+'-'+str(time.time_ns()))
out.mkdir(parents=True,exist_ok=True)
subprocess.run([sys.executable,str(root.parent/'windows-probe/package.py'),'--go',args.go,'--target',target,'--commit',args.commit,'--out',str(out)],check=True)
manifest=next(out.glob('*/build-manifest.json'));package=manifest.parent
triple='x86_64-pc-windows-msvc.exe' if os.name=='nt' else 'aarch64-apple-darwin'
name='BifrostProbe.exe' if os.name=='nt' else 'BifrostProbe'
(root/'src-tauri/binaries').mkdir(exist_ok=True)
shutil.copy2(package/name,root/'src-tauri/binaries'/('bifrost-engine-'+triple))
licenses=root/'licenses/go';licenses.mkdir(parents=True,exist_ok=True)
for f in licenses.rglob('*'):
 if f.is_file():f.chmod(0o644)
shutil.copytree(package/'licenses',licenses,dirs_exist_ok=True,copy_function=shutil.copyfile)
for name in ['COREDEVICE-NOTICES.md','LICENSE.txt','build-manifest.json']:shutil.copyfile(package/name,licenses/name)
print('Staged engine and notices:',target)

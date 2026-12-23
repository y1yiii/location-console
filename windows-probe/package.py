#!/usr/bin/env python3
"""Build the standalone probe and preserve dependency licenses. No device access."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parent


def json_stream(text):
    decoder = json.JSONDecoder()
    while text.strip():
        value, end = decoder.raw_decode(text.lstrip())
        yield value
        text = text.lstrip()[end:]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--go', default='go')
    parser.add_argument('--out', type=Path, default=ROOT.parent / 'dist' / 'windows-probe')
    parser.add_argument('--target', help='GOOS/GOARCH; defaults to the native platform')
    parser.add_argument('--commit', default='local')
    args = parser.parse_args()
    if not re.fullmatch(r'(?:[0-9a-f]{7,40}|local)', args.commit):
        raise SystemExit('Commit must be a Git SHA or local.')
    env = os.environ.copy()
    env['CGO_ENABLED'] = '0'
    env['GOTOOLCHAIN'] = 'local'
    version = re.search(r'const probeVersion = "([0-9.]+)"', (ROOT / 'storage.go').read_text(encoding='utf-8')).group(1)
    def go(*parts):
        return subprocess.check_output([args.go, *parts], cwd=ROOT, env=env, text=True, encoding='utf-8').strip()
    native_os, native_arch = go('env', 'GOOS', 'GOARCH').splitlines()
    target_os, target_arch = (args.target or f'{native_os}/{native_arch}').split('/')
    if (target_os, target_arch) not in {('windows', 'amd64'), ('darwin', 'arm64')}:
        raise SystemExit('Initial probe targets are windows/amd64 and darwin/arm64.')
    name = f'BifrostProbe-{target_os}-{target_arch}-{version}-{args.commit[:8]}'
    output = args.out.resolve()
    directory = output / name
    if directory.exists():
        raise SystemExit(f'Output already exists: {directory}; use a new output directory.')
    directory.mkdir(parents=True)
    executable = directory / ('BifrostProbe.exe' if target_os == 'windows' else 'BifrostProbe')
    env.update(GOOS=target_os, GOARCH=target_arch)
    subprocess.run([args.go, 'build', '-mod=readonly', '-trimpath', '-buildvcs=false',
                    '-ldflags', f'-s -w -X main.buildCommit={args.commit}', '-o', str(executable), '.'],
                   cwd=ROOT, env=env, check=True)
    # Only modules actually linked into this target belong in the binary's
    # license inventory; the full module graph also contains upstream test tools.
    linked = {}
    for package in json_stream(go('list', '-mod=readonly', '-deps', '-json', '.')):
        module = package.get('Module')
        if module:
            linked[module['Path']] = module
    modules = [linked[key] for key in sorted(linked)]
    licenses = directory / 'licenses'
    licenses.mkdir()
    manifest = []
    for module in modules:
        if module.get('Main'):
            continue
        source = Path(module['Dir']) if module.get('Dir') else None
        copied = []
        if source:
            target = licenses / (module['Path'].replace('/', '_') + '@' + module['Version'])
            for path in source.iterdir():
                if path.is_file() and re.match(r'^(licen[sc]e|notice|copying|copyright|patents)(?:[._-]|$)', path.name, re.I):
                    target.mkdir(exist_ok=True)
                    shutil.copy2(path, target / path.name)
                    copied.append(str((target / path.name).relative_to(directory)).replace('\\', '/'))
        if not copied:
            raise SystemExit(f'No license text found for {module["Path"]}; inspect before distributing.')
        manifest.append({'module': module['Path'], 'version': module['Version'], 'licenses': copied})
    goroot = Path(go('env', 'GOROOT'))
    shutil.copy2(goroot / 'LICENSE', licenses / 'Go-LICENSE.txt')
    if (goroot / 'PATENTS').exists():
        shutil.copy2(goroot / 'PATENTS', licenses / 'Go-PATENTS.txt')
    shutil.copy2(ROOT.parent / 'LICENSE', directory / 'LICENSE.txt')
    readme=(ROOT / 'README.md').read_text(encoding='utf-8').replace('../docs/WINDOWS-SPEED-RESEARCH.md','研究说明.md')
    (directory / '使用说明.md').write_text(readme,encoding='utf-8')
    research=(ROOT.parent / 'docs/WINDOWS-SPEED-RESEARCH.md').read_text(encoding='utf-8').replace('../windows-probe/COREDEVICE-NOTICES.md','COREDEVICE-NOTICES.md')
    (directory / '研究说明.md').write_text(research,encoding='utf-8')
    shutil.copy2(ROOT / 'COREDEVICE-NOTICES.md', directory / 'COREDEVICE-NOTICES.md')
    if target_os == 'windows':
        (directory / '启动验证工具.cmd').write_bytes(
            b'@echo off\r\nchcp 65001 >nul\r\ncd /d "%~dp0"\r\n"%~dp0BifrostProbe.exe"\r\necho.\r\npause\r\n')
        (directory / '仅检查连接.cmd').write_bytes(
            b'@echo off\r\nchcp 65001 >nul\r\ncd /d "%~dp0"\r\n"%~dp0BifrostProbe.exe" --diagnose\r\necho.\r\npause\r\n')
        (directory / '原生路线速度验证.cmd').write_bytes(
            b'@echo off\r\nchcp 65001 >nul\r\ncd /d "%~dp0"\r\n"%~dp0BifrostProbe.exe" --backend coredevice\r\necho.\r\npause\r\n')
    metadata = {'probe_version': version, 'commit': args.commit, 'target': f'{target_os}/{target_arch}',
                'go': go('version'), 'backend': 'go-ios v1.3.2', 'device_validation': 'not_performed_by_build',
                'executable_sha256': hashlib.sha256(executable.read_bytes()).hexdigest(), 'modules': manifest}
    (directory / 'build-manifest.json').write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    archive = output / (name + '.zip')
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as z:
        for path in sorted(directory.rglob('*')):
            if path.is_file():
                z.write(path, path.relative_to(output))
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    archive.with_suffix('.zip.sha256').write_text(digest + '  ' + archive.name + '\n', encoding='ascii')
    print(json.dumps({'archive': str(archive), 'sha256': digest}, ensure_ascii=False))


if __name__ == '__main__':
    main()

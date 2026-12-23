import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile


class PackagingTests(unittest.TestCase):
    def package(self, current=True):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        repo = Path(temp.name)
        app = repo / 'windows-app'
        scripts = app / 'scripts'
        scripts.mkdir(parents=True)
        shutil.copyfile(Path(__file__).resolve().parents[1] / 'scripts/package_windows.py', scripts / 'package_windows.py')
        (app / 'package.json').write_text(json.dumps({'version': '0.1.1'}))
        (app / 'README.md').write_text('Test instructions')
        (repo / 'LICENSE').write_text('Test license')
        (app / 'licenses').mkdir()
        (repo / 'Resources/Fonts').mkdir(parents=True)
        installers = app / 'src-tauri/target/release/bundle/nsis'
        installers.mkdir(parents=True)
        (installers / 'Bifrost_0.1.0_x64-setup.exe').write_bytes(b'MZ-stale-cache')
        if current:
            (installers / 'Bifrost_0.1.1_x64-setup.exe').write_bytes(b'MZ-current-build')
        result = subprocess.run([sys.executable, str(scripts / 'package_windows.py'), '--commit', '12345678test'], capture_output=True, text=True)
        return repo, result

    def test_archive_uses_current_installer_when_old_cache_exists(self):
        repo, result = self.package()
        self.assertEqual(result.returncode, 0, result.stderr)
        archive = repo / 'dist/windows-app/Bifrost-Windows-0.1.1-12345678.zip'
        with zipfile.ZipFile(archive) as bundle:
            prefix = 'Bifrost-Windows-0.1.1-12345678/'
            manifest = json.loads(bundle.read(prefix + 'build-manifest.json'))
            self.assertEqual(manifest['installer'], 'Bifrost_0.1.1_x64-setup.exe')
            payload = bundle.read(prefix + manifest['installer'])
            self.assertEqual(payload, b'MZ-current-build')
            self.assertEqual(manifest['installer_sha256'], hashlib.sha256(payload).hexdigest())
            self.assertFalse(any('0.1.0' in name for name in bundle.namelist()))

    def test_missing_current_installer_never_falls_back_to_old_cache(self):
        repo, result = self.package(current=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Current-version installer missing', result.stderr)
        self.assertFalse((repo / 'dist').exists())


if __name__ == '__main__':
    unittest.main()

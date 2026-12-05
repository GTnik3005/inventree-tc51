#!/usr/bin/env python3
"""Apply narrowly scoped compatibility changes to upstream InvenTree 1.1.0."""
import argparse
import json
from pathlib import Path
import re


def replace_once(path, pattern, replacement):
    old = path.read_text(encoding='utf-8')
    new, count = re.subn(pattern, replacement, old, flags=re.MULTILINE)
    if count != 1:
        raise RuntimeError(f'{path}: expected one match for {pattern}, found {count}')
    path.write_text(new, encoding='utf-8')


def patch(root):
    pub = root / 'pubspec.yaml'
    if not re.search(r'^version:\s*1\.1\.0\+129\s*$', pub.read_text(), re.M):
        raise RuntimeError('Expected upstream InvenTree app 1.1.0+129; refusing to patch a different release')
    gradle = root / 'android/app/build.gradle'
    replace_once(gradle, r'^(\s*)minSdkVersion flutter\.minSdkVersion[^\n]*$', r'\g<1>minSdkVersion 23')
    # The upstream release signing key is not available. Use a runner-local test key.
    replace_once(gradle, r'^(\s*)signingConfig signingConfigs\.release\s*$', r'\g<1>signingConfig signingConfigs.debug')
    (root / '.fvmrc').write_text(json.dumps({'flutter': '3.32.8'}, indent=2)+'\n')
    # image_picker 1.2.2 requires Flutter 3.35; 1.2.1 is the preceding compatible API.
    # Keep the upstream scanner, secure storage and file picker APIs and prevent newer releases
    # from silently increasing the minimum Android version.
    for name, old, new in [
        ('image_picker', '^1.2.2', '1.2.1'),
        ('mobile_scanner', '^7.2.0', '7.2.0'),
        ('flutter_secure_storage', '^10.3.1', '10.3.1'),
        ('file_picker', '^11.0.2', '11.0.2'),
    ]:
        replace_once(pub, rf'^(  {name}:\s*){re.escape(old)}(?=\s|$)', rf'\g<1>{new}')
    # Let pub re-resolve incompatible transitive packages under Dart 3.8.
    # Do not bypass Android manifest minimum SDK checks or replace native APIs with stubs.
    print('Patched Android build settings and four dependency constraints. Original lib/ and assets/ untouched.')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    patch(parser.parse_args().source.resolve())

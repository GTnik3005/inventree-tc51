#!/usr/bin/env python3
"""Install the standalone module into the exact InvenTree 1.1.0 release."""
from pathlib import Path
import sys
import shutil

root = Path(sys.argv[1])
kit = Path(__file__).resolve().parents[1]

def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding='utf-8')
    if s.count(old) != 1:
        raise RuntimeError(f'{path}: expected one occurrence of {old!r}, found {s.count(old)}')
    p.write_text(s.replace(old, new, 1), encoding='utf-8')

# Side-by-side trial: keep upstream Java namespace, only application id changes.
replace('android/app/build.gradle', 'applicationId "inventree.inventree_app"', 'applicationId "inventree.inventree_app.dualtest"')
replace('android/app/src/main/AndroidManifest.xml', 'android:label="InvenTree"', 'android:label="InvenTree Dual Test"')
replace('android/app/src/main/AndroidManifest.xml', 'android:name=".MainActivity"', 'android:name="inventree.inventree_app.MainActivity"')
# Avoid altering the user's original DataWedge profile during the trial.
replace('android/app/src/main/java/inventree/inventree_app/MainActivity.java', 'WedgeConfigurator.configure(this);', '// Dual-mode trial: configure a separate DataWedge profile manually.')
# Original receiver action and event channel are unchanged.
folder = root / 'lib/standalone'
folder.mkdir(exist_ok=False)
for file in (kit/'offline').glob('*.dart'):
    shutil.copyfile(file,folder/file.name)
(root/'test').mkdir(exist_ok=True)
shutil.copyfile(kit/'test/shop_store_test.dart', root/'test/shop_store_test.dart')
for file in ['lib/widget/home.dart','lib/widget/drawer.dart','lib/barcode/barcode.dart']:
    p = root/file
    p.write_text('import "package:inventree/standalone/shop_page.dart";\n'+p.read_text(encoding='utf-8'),encoding='utf-8')
replace('lib/widget/drawer.dart','    if (InvenTreePart().canView) {','''    tiles.add(ListTile(
      leading: const Icon(Icons.storage),
      title: Text(tr(context, 'Standalone inventory', 'Τοπική αποθήκη')),
      subtitle: Text(tr(context, 'No server required', 'Χωρίς διακομιστή')),
      onTap: () { _closeDrawer(); openStandaloneShop(widget.parentContext); },
    ));
    if (InvenTreePart().canView) {''')
replace('lib/widget/home.dart','      return _connectionStatusWidget(context);','''      return Column(children: [
        Expanded(child: _connectionStatusWidget(context)),
        ListTile(
          leading: const Icon(Icons.storage),
          title: Text(tr(context, 'Standalone inventory', 'Τοπική αποθήκη')),
          subtitle: Text(tr(context, 'No server required', 'Χωρίς διακομιστή')),
          onTap: () => openStandaloneShop(context),
        ),
      ]);''')
replace('lib/barcode/barcode.dart','if (intentScannerActive) return;', 'if (intentScannerActive || standaloneShopActive) return;')
replace('lib/barcode/barcode.dart','if (controllerType != BARCODE_CONTROLLER_INTENT) return;', 'if (controllerType != BARCODE_CONTROLLER_INTENT || standaloneShopActive) return;')
print('Installed standalone pages, server scan guard, and side-by-side test identity.')

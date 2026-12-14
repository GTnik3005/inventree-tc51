import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:inventree/standalone/shop_store.dart';

void main(){
  test('stock movements are atomic, barcode is unique, backup restores',() async{
    final db=await databaseFactoryMemory.openDatabase('shop-test');
    addTearDown(db.close);
    final shop=ShopStore(db);
    final id=await shop.save({'name':'Milk','barcode':'012345','minimum':2});
    await expectLater(shop.save({'name':'Duplicate','barcode':'012345'}),throwsStateError);
    await shop.move(id,'receive','Shop',10);
    await shop.move(id,'transfer','Shop',4,destination:'Shelf');
    await shop.move(id,'remove','Shelf',1);
    await expectLater(shop.move(id,'remove','Shelf',10),throwsStateError);
    await shop.move(id,'count','Shop',5);
    final p=(await shop.products()).single;
    expect(ShopStore.stock(p),{'Shop':5,'Shelf':3});
    expect(ShopStore.total(p),8);
    expect((await shop.history()).length,4);
    final backup=await shop.backup();
    await expectLater(shop.restore('{"bad":true}'),throwsFormatException);
    expect(ShopStore.total((await shop.products()).single),8);
    await shop.move(id,'receive','Shop',1);
    await shop.restore(backup);
    expect(ShopStore.total((await shop.products()).single),8);
    expect((await shop.history()).length,4);
    expect(await shop.csv(),contains('012345'));
    final second=await shop.save({'name':'Bread'});expect(second,isNot(id));
  });
  test('bad quantity and bad expiry are rejected',() async{
    final db=await databaseFactoryMemory.openDatabase('validate-test');addTearDown(db.close);
    final s=ShopStore(db);
    await expectLater(s.save({'name':'Milk','expiry':'2026-02-31'}),throwsStateError);
    final id=await s.save({'name':'Milk'});
    await expectLater(s.move(id,'receive','Shop',-1),throwsStateError);
    expect((await s.history()).isEmpty,true);
  });
}

import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast.dart';
import 'package:sembast/sembast_io.dart';

// A separate database: never reads or writes an InvenTree server profile.
class ShopStore {
  ShopStore(this.db);
  final Database db;
  static final _store = intMapStoreFactory.store('products');
  static final _history = intMapStoreFactory.store('movements');
  static Future<ShopStore>? _instance;
  static Future<ShopStore> open() => _instance ??= _open();
  static Future<ShopStore> _open() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return ShopStore(await databaseFactoryIo.openDatabase(p.join(dir.path, 'standalone-shop-v1.db')));
    } catch (_) { _instance = null; rethrow; }
  }
  static Map<String,dynamic> row(RecordSnapshot<int,Map<String,dynamic>> r) => {'id':r.key,...r.value};
  Future<List<Map<String,dynamic>>> products() async => (await _store.find(db)).map(row).toList();
  Future<List<Map<String,dynamic>>> history() async => (await _history.find(db, finder: Finder(sortOrders:[SortOrder('time', false)]))).map(row).toList();
  static Map<String,int> stock(Map<String,dynamic> product) => Map<String,int>.from(product['stock'] as Map);
  static int total(Map<String,dynamic> product) => stock(product).values.fold(0,(a,b)=>a+b);
  static String clean(String s) => s.trim();
  static void checkQty(int n) { if(n<0 || n>1000000000) throw StateError('Quantity must be 0–1,000,000,000'); }
  static Map<String,dynamic> validateProduct(Map<String,dynamic> v) {
    final result = <String,dynamic>{};
    for(final key in ['name','barcode','category','supplier','notes','expiry','image']) {
      final value = v[key] ?? '';
      if(value is! String) throw FormatException('Invalid $key');
      if(value.length > (key=='image'? 4000000: 2000)) throw FormatException('$key is too long');
      result[key] = value.trim();
    }
    if((result['name'] as String).isEmpty) throw StateError('Product name is required');
    if((result['image'] as String).isNotEmpty) base64Decode(result['image'] as String);
    final expiry = result['expiry'] as String;
    if(expiry.isNotEmpty && (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(expiry) || DateTime.tryParse(expiry)?.toIso8601String().substring(0,10)!=expiry)) throw StateError('Expiry must be YYYY-MM-DD');
    final min = v['minimum'] ?? 0;
    if(min is! int) throw FormatException('Invalid minimum');
    checkQty(min); result['minimum']=min;
    final balances = v['stock'] ?? <String,int>{};
    if(balances is! Map) throw FormatException('Invalid stock');
    final checked=<String,int>{};
    for(final e in balances.entries) {
      if(e.key is! String || (e.key as String).trim().isEmpty || (e.key as String).length>100 || e.value is! int) throw FormatException('Invalid stock location');
      checkQty(e.value as int); checked[e.key as String]=e.value as int;
    }
    checkQty(checked.values.fold(0,(a,b)=>a+b)); result['stock']=checked;
    return result;
  }
  Future<int> save(Map<String,dynamic> values,{int? id}) => db.transaction((txn) async {
    final old=id==null?null:await _store.record(id).get(txn);
    if(id!=null && old==null) throw StateError('Product no longer exists');
    final v=validateProduct({...?old,...values,'stock':old?['stock']??<String,int>{}});
    if((v['barcode'] as String).isNotEmpty) {
      final matches=await _store.find(txn,finder:Finder(filter:Filter.equals('barcode',v['barcode'])));
      if(matches.any((r)=>r.key!=id)) throw StateError('Barcode already assigned to another product');
    }
    if(id==null) return _store.add(txn,v);
    await _store.record(id).put(txn,v); return id;
  });
  Future<void> move(int id,String action,String location,int quantity,{String destination='',String notes=''}) => db.transaction((txn) async {
    final item=await _store.record(id).get(txn);
    if(item==null) throw StateError('Product no longer exists');
    location=location.trim(); destination=destination.trim();
    if(location.isEmpty || location.length>100) throw StateError('A valid location is required');
    checkQty(quantity);
    if(action!='count' && quantity==0) throw StateError('Quantity must be greater than zero');
    final s=stock(item); final before=s[location]??0;
    switch(action) {
      case 'receive': s[location]=before+quantity; break;
      case 'remove': s[location]=before-quantity; break;
      case 'count': s[location]=quantity; break;
      case 'transfer':
        if(destination.isEmpty || destination==location || destination.length>100) throw StateError('Choose a different destination');
        s[location]=before-quantity; s[destination]=(s[destination]??0)+quantity; break;
      default: throw StateError('Unknown stock action');
    }
    if(s.values.any((n)=>n<0)) throw StateError('Not enough stock at this location');
    final updated=validateProduct({...item,'stock':s});
    await _store.record(id).put(txn,updated);
    await _history.add(txn,{'time':DateTime.now().toUtc().toIso8601String(),'product':id,'name':item['name'],'action':action,'location':location,'destination':destination,'quantity':quantity,'before':before,'after':s[location],'notes':notes.trim()});
  });
  Future<String> backup() => db.transaction((txn) async => jsonEncode({'format':'inventree-tc51-standalone','version':1,'products':(await _store.find(txn)).map(row).toList(),'movements':(await _history.find(txn)).map(row).toList()}));
  Future<void> restore(String source) async {
    final data=jsonDecode(source);
    if(data is! Map || data['format']!='inventree-tc51-standalone' || data['version']!=1 || data['products'] is! List || data['movements'] is! List) throw FormatException('Not a supported standalone backup');
    final products=<int,Map<String,dynamic>>{}, movements=<int,Map<String,dynamic>>{}; final barcodes=<String>{};
    for(final raw in data['products'] as List) {
      final v=Map<String,dynamic>.from(raw as Map); final id=v.remove('id');
      if(id is! int || id<1 || products.containsKey(id)) throw FormatException('Invalid product ID');
      final product=validateProduct(v); final b=product['barcode'] as String;
      if(b.isNotEmpty && !barcodes.add(b)) throw FormatException('Duplicate barcode');
      products[id]=product;
    }
    for(final raw in data['movements'] as List) {
      final v=Map<String,dynamic>.from(raw as Map); final id=v.remove('id');
      if(id is! int || id<1 || movements.containsKey(id) || !products.containsKey(v['product'])) throw FormatException('Invalid movement ID');
      for(final k in ['time','name','action','location','destination','notes']) { if(v[k] is! String) throw FormatException('Invalid movement $k'); }
      if(DateTime.tryParse(v['time'] as String)==null || !['receive','remove','count','transfer'].contains(v['action'])) throw FormatException('Invalid movement');
      for(final k in ['quantity','before','after']) { if(v[k] is! int) throw FormatException('Invalid movement $k'); checkQty(v[k] as int); }
      movements[id]=v;
    }
    await db.transaction((txn) async {
      await _store.delete(txn); await _history.delete(txn);
      for(final e in products.entries) { await _store.record(e.key).put(txn,e.value); }
      for(final e in movements.entries) { await _history.record(e.key).put(txn,e.value); }
    });
  }
  Future<String> csv() async {
    String cell(Object? v) { var s=(v??'').toString(); if(RegExp(r'^\s*[=+\-@]').hasMatch(s)) s="'$s"; return '"${s.replaceAll('"','""')}"'; }
    final lines=['name,barcode,category,supplier,expiry,location,quantity,minimum'];
    for(final v in await products()) {
      final balances=stock(v); if(balances.isEmpty) balances['']=0;
      for(final e in balances.entries) { lines.add([v['name'],v['barcode'],v['category'],v['supplier'],v['expiry'],e.key,e.value,v['minimum']].map(cell).join(',')); }
    }
    return '${lines.join('\r\n')}\r\n';
  }
}

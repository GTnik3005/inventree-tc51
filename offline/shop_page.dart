import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:inventree/barcode/barcode.dart';
import 'package:inventree/barcode/handler.dart';
import 'package:inventree/barcode/intent_controller.dart';
import 'shop_store.dart';

// The original server scan listener must not consume scans in local mode.
bool standaloneShopActive = false;
Future<void> openStandaloneShop(BuildContext context) async {
  if(standaloneShopActive) return;
  standaloneShopActive=true;
  try { await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShopPage())); }
  finally { standaloneShopActive=false; }
}
String tr(BuildContext c,String en,String el) => Localizations.localeOf(c).languageCode=='el'?el:en;
class _Capture extends BarcodeHandler {
  _Capture(this.receive);
  final void Function(String) receive;
  @override String getOverlayText(BuildContext context)=>tr(context,'Scan a product barcode','Σαρώστε το barcode προϊόντος');
  @override Future<void> processBarcode(String barcode,{String url='barcode/',Map<String,dynamic> extra_data=const {}}) async { if(barcode.trim().isNotEmpty) receive(barcode.trim()); }
}
Future<String?> capture(BuildContext context) async {
  String? result;
  final handler=_Capture((code){if(result!=null)return; result=code; Navigator.of(context).pop();});
  await scanBarcode(context,handler:handler);
  return result;
}
class ShopPage extends StatefulWidget {
  const ShopPage({super.key});
  @override State<ShopPage> createState()=>_ShopPageState();
}
class _ShopPageState extends State<ShopPage> {
  ShopStore? store;
  List<Map<String,dynamic>> items=[];
  bool busy=false;
  String query='';
  String? error;
  StreamSubscription<dynamic>? subscription;
  @override void initState(){super.initState(); load(); subscription=datawedgeStream.listen((e){
    if(!mounted || busy || store==null || intentScannerActive || ModalRoute.of(context)?.isCurrent!=true) return;
    final code=(e is Map ? e['data']??'' : e is String?e:'').toString().trim();
    if(code.isNotEmpty) lookup(code);
  },onError:(Object _){});}
  @override void dispose(){subscription?.cancel();super.dispose();}
  Future<void> load() async {
    try { final s=await ShopStore.open(); final rows=await s.products(); if(mounted)setState((){store=s;items=rows;error=null;}); }
    catch(e){if(mounted)setState(()=>error=e.toString());}
  }
  void notice(String s){if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> run(Future<void> Function() task) async {
    if(busy||store==null)return;setState(()=>busy=true);
    try{await task();await load();}catch(e){notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> lookup(String code)=>run(() async {
    final rows=await store!.products(); if(!mounted)return;
    final matches=rows.where((r)=>r['barcode']==code).toList();
    if(matches.isEmpty) {
      final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(tr(c,'Unknown barcode','Άγνωστο barcode')),content:Text(code),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr(c,'Cancel','Ακύρωση'))),TextButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr(c,'Create product','Νέο προϊόν')))]));
      if(yes==true&&mounted)await edit(barcode:code);
    }else{await detail(matches.first);}
  });
  Future<void> edit({Map<String,dynamic>? product,String barcode=''}) async { await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>_ProductEditor(store!,product:product,barcode:barcode))); }
  Future<void> detail(Map<String,dynamic> p) async {await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>_Detail(store!,p['id'] as int)));}
  Future<void> history() async {final rows=await store!.history(); if(!mounted)return;await Navigator.of(context).push(MaterialPageRoute<void>(builder:(c)=>Scaffold(appBar:AppBar(title:Text(tr(c,'Stock history','Ιστορικό αποθέματος'))),body:ListView.builder(itemCount:rows.length,itemBuilder:(c,i){final r=rows[i];return ListTile(title:Text('${r['name']} • ${r['action']} ${r['quantity']}'),subtitle:Text('${r['location']} ${r['destination']}\n${r['before']} → ${r['after']} • ${DateTime.parse(r['time'] as String).toLocal()}\n${r['notes']}'));}))));}
  Future<void> export(bool csv) async {
    final text=csv?await store!.csv():await store!.backup();
    final name='shop-${DateTime.now().toIso8601String().replaceAll(':','-')}.${csv?'csv':'json'}';
    final result=await FilePicker.saveFile(fileName:name,bytes:Uint8List.fromList(utf8.encode(text)));
    if(result!=null)notice('Export saved. Copy it off the Zebra.');
  }
  Future<void> restore() async {
    final result=await FilePicker.pickFiles(type:FileType.any,allowMultiple:false,withData:false);
    if(result==null)return;
    final path=result.files.single.path;if(path==null)throw StateError('File is not accessible');
    final file=File(path);if(await file.length()>32*1024*1024)throw StateError('Backup exceeds 32 MB test-build limit');
    final text=await file.readAsString();if(!mounted)return;
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(tr(c,'Replace all local inventory?','Αντικατάσταση τοπικού αποθέματος;')),content:Text(tr(c,'Export the current database first. This replaces products and history, not server data.','Εξαγάγετε πρώτα αντίγραφο ασφαλείας. Αντικαθιστά μόνο τοπικά δεδομένα.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Replace'))]));
    if(yes==true){await store!.restore(text);notice('Backup restored');}
  }
  @override Widget build(BuildContext context){
    final filtered=items.where((r)=>['name','barcode','category','supplier'].any((k)=>r[k].toString().toLowerCase().contains(query.toLowerCase()))).toList()..sort((a,b)=>a['name'].toString().toLowerCase().compareTo(b['name'].toString().toLowerCase()));
    return Scaffold(appBar:AppBar(title:Text(tr(context,'Standalone inventory','Τοπική αποθήκη')),actions:[PopupMenuButton<String>(enabled:!busy&&store!=null,onSelected:(v)=>run(()async{switch(v){case 'history':await history();break;case 'backup':await export(false);break;case 'csv':await export(true);break;case 'restore':await restore();break;}}),itemBuilder:(c)=>[PopupMenuItem(value:'history',child:Text(tr(c,'Stock history','Ιστορικό'))),PopupMenuItem(value:'backup',child:Text(tr(c,'Export backup','Αντίγραφο ασφαλείας'))),PopupMenuItem(value:'csv',child:Text(tr(c,'Export CSV','Εξαγωγή CSV'))),PopupMenuItem(value:'restore',child:Text(tr(c,'Restore backup','Επαναφορά')))])]),
    body:error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!),TextButton(onPressed:load,child:const Text('Retry'))])):store==null?const Center(child:CircularProgressIndicator()):Column(children:[
      ListTile(leading:const Icon(Icons.storage),title:Text(tr(context,'Local mode • no server required','Τοπική λειτουργία • χωρίς διακομιστή')),subtitle:Text(tr(context,'Back returns to server mode. Data is separate.','Επιστροφή στη λειτουργία διακομιστή. Ξεχωριστά δεδομένα.'))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(onChanged:(s)=>setState(()=>query=s),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(context,'Search products','Αναζήτηση προϊόντων')))),
      Padding(padding:const EdgeInsets.all(8),child:Wrap(spacing:8,children:[OutlinedButton.icon(onPressed:busy?null:()=>run(()async{final code=await capture(context);if(code!=null&&mounted){final rows=await store!.products();if(!mounted)return;final matches=rows.where((r)=>r['barcode']==code).toList();if(matches.isEmpty){await edit(barcode:code);}else{await detail(matches.first);}}}),icon:const Icon(Icons.qr_code_scanner),label:Text(tr(context,'Scan','Σάρωση'))),FilledButton.icon(onPressed:busy?null:()=>run(()=>edit()),icon:const Icon(Icons.add),label:Text(tr(context,'New product','Νέο προϊόν')))])),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:filtered.isEmpty?Center(child:Text(tr(context,'No products. Scan or create one.','Δεν υπάρχουν προϊόντα.'))):ListView.builder(itemCount:filtered.length,itemBuilder:(c,i){final p=filtered[i];final qty=ShopStore.total(p);return ListTile(leading:_photo(p['image'] as String),title:Text(p['name'] as String),subtitle:Text('${p['barcode']}  ${p['category']}'),trailing:Text('$qty',style:TextStyle(color:qty<=(p['minimum'] as int)?Theme.of(c).colorScheme.error:null,fontWeight:FontWeight.bold)),onTap:busy?null:()=>run(()=>detail(p)));}))]),
    );
  }
}
Widget _photo(String value,{double size=44})=>value.isEmpty?SizedBox(width:size,height:size,child:const Icon(Icons.inventory_2)):Image.memory(base64Decode(value),width:size,height:size,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image));
class _ProductEditor extends StatefulWidget {
  const _ProductEditor(this.store,{this.product,this.barcode=''});final ShopStore store;final Map<String,dynamic>? product;final String barcode;
  @override State<_ProductEditor> createState()=>_ProductEditorState();
}
class _ProductEditorState extends State<_ProductEditor>{
  late final Map<String,TextEditingController> fields;String image='';bool busy=false;String? error;
  @override void initState(){super.initState();fields={for(final k in ['name','barcode','category','supplier','expiry','minimum','notes'])k:TextEditingController(text:(widget.product?[k]??(k=='barcode'?widget.barcode:k=='minimum'?'0':'')).toString())};image=(widget.product?['image']??'') as String;}
  @override void dispose(){for(final f in fields.values)f.dispose();super.dispose();}
  Future<void> run(Future<void> Function() f)async{if(busy)return;setState((){busy=true;error=null;});try{await f();}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
  Future<void> pick(ImageSource source)=>run(()async{final photo=await ImagePicker().pickImage(source:source,maxWidth:640,maxHeight:640,imageQuality:75);if(photo!=null){final bytes=await photo.readAsBytes();if(bytes.length>250000)throw StateError('Photo exceeds 250 KB; choose a smaller image');if(mounted)setState(()=>image=base64Encode(bytes));}});
  @override Widget build(BuildContext c){final labels={'name':tr(c,'Product name','Όνομα'),'barcode':'Barcode','category':tr(c,'Category','Κατηγορία'),'supplier':tr(c,'Supplier','Προμηθευτής'),'expiry':tr(c,'Expiry (YYYY-MM-DD)','Λήξη (YYYY-MM-DD)'),'minimum':tr(c,'Low stock threshold','Ελάχιστο απόθεμα'),'notes':tr(c,'Notes','Σημειώσεις')};return Scaffold(appBar:AppBar(title:Text(tr(c,'Product','Προϊόν'))),body:ListView(padding:const EdgeInsets.all(12),children:[Center(child:_photo(image,size:100)),Wrap(alignment:WrapAlignment.center,children:[TextButton(onPressed:busy?null:()=>pick(ImageSource.camera),child:Text(tr(c,'Camera','Κάμερα'))),TextButton(onPressed:busy?null:()=>pick(ImageSource.gallery),child:Text(tr(c,'Gallery','Συλλογή'))),TextButton(onPressed:busy?null:()=>setState(()=>image=''),child:const Text('Clear'))]),for(final e in fields.entries) Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:e.value,enabled:!busy,keyboardType:e.key=='minimum'?TextInputType.number:TextInputType.text,decoration:InputDecoration(labelText:labels[e.key],suffixIcon:e.key=='barcode'?IconButton(onPressed:busy?null:()=>run(()async{final code=await capture(c);if(code!=null&&mounted)e.value.text=code;}),icon:const Icon(Icons.qr_code_scanner)):null))),if(error!=null)Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error)),FilledButton(onPressed:busy?null:()=>run(()async{final v=<String,dynamic>{for(final e in fields.entries)e.key:e.value.text};v['minimum']=int.tryParse(fields['minimum']!.text.trim())??-1;v['image']=image;await widget.store.save(v,id:widget.product?['id'] as int?);if(mounted)Navigator.pop(c);}),child:Text(tr(c,'Save','Αποθήκευση')))]));}
}
class _Detail extends StatefulWidget{const _Detail(this.store,this.id);final ShopStore store;final int id;@override State<_Detail> createState()=>_DetailState();}
class _DetailState extends State<_Detail>{
  Map<String,dynamic>? product;String? error;bool busy=false;
  @override void initState(){super.initState();load();}
  Future<void> load()async{try{final list=await widget.store.products();final p=list.firstWhere((r)=>r['id']==widget.id);if(mounted)setState(()=>product=p);}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> action(String kind)async{if(busy)return;setState(()=>busy=true);try{await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>_Movement(widget.store,product!,kind)));await load();}finally{if(mounted)setState(()=>busy=false);}}
  @override Widget build(BuildContext c){final p=product;return Scaffold(appBar:AppBar(title:Text(p?['name']?.toString()??'Product'),actions:[IconButton(onPressed:p==null||busy?null:()async{setState(()=>busy=true);try{await Navigator.push(c,MaterialPageRoute<void>(builder:(_)=>_ProductEditor(widget.store,product:p)));await load();}finally{if(mounted)setState(()=>busy=false);}},icon:const Icon(Icons.edit))]),body:error!=null?Center(child:Text(error!)):p==null?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(12),children:[Center(child:_photo(p['image'] as String,size:112)),ListTile(title:Text('${ShopStore.total(p)}'),subtitle:Text(tr(c,'Total stock','Συνολικό απόθεμα'))),Text('${p['barcode']}\n${p['category']}\n${p['supplier']}\n${p['expiry']}\n${p['notes']}'),const Divider(),for(final e in ShopStore.stock(p).entries)ListTile(leading:const Icon(Icons.place),title:Text(e.key),trailing:Text('${e.value}')),const Divider(),for(final e in {'receive':tr(c,'Receive stock','Παραλαβή'),'remove':tr(c,'Remove stock','Αφαίρεση'),'count':tr(c,'Count stock','Καταμέτρηση'),'transfer':tr(c,'Transfer stock','Μεταφορά')}.entries)Padding(padding:const EdgeInsets.only(bottom:8),child:OutlinedButton(onPressed:busy?null:()=>action(e.key),child:Text(e.value)))]));}
}
class _Movement extends StatefulWidget{const _Movement(this.store,this.product,this.kind);final ShopStore store;final Map<String,dynamic> product;final String kind;@override State<_Movement> createState()=>_MovementState();}
class _MovementState extends State<_Movement>{
  late final TextEditingController location;final destination=TextEditingController(),qty=TextEditingController(),notes=TextEditingController();bool busy=false;String? error;
  @override void initState(){super.initState();final locations=ShopStore.stock(widget.product).keys;location=TextEditingController(text:locations.isEmpty?'Shop':locations.first);}
  @override void dispose(){location.dispose();destination.dispose();qty.dispose();notes.dispose();super.dispose();}
  @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text('${widget.kind} • ${widget.product['name']}')),body:ListView(padding:const EdgeInsets.all(12),children:[TextField(controller:location,enabled:!busy,decoration:InputDecoration(labelText:tr(c,'Location','Τοποθεσία'))),if(widget.kind=='transfer')TextField(controller:destination,enabled:!busy,decoration:InputDecoration(labelText:tr(c,'Destination','Προορισμός'))),TextField(controller:qty,enabled:!busy,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:widget.kind=='count'?tr(c,'Actual counted quantity','Πραγματική ποσότητα'):tr(c,'Quantity','Ποσότητα'))),TextField(controller:notes,enabled:!busy,decoration:InputDecoration(labelText:tr(c,'Notes','Σημειώσεις'))),if(error!=null)Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error)),const SizedBox(height:12),FilledButton(onPressed:busy?null:()async{setState((){busy=true;error=null;});try{final n=int.tryParse(qty.text.trim());if(n==null)throw StateError('Enter a whole quantity');await widget.store.move(widget.product['id'] as int,widget.kind,location.text,n,destination:destination.text,notes:notes.text);if(mounted)Navigator.pop(c);}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}},child:Text(tr(c,'Confirm','Επιβεβαίωση')))]));
}

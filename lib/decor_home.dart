import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'decor_catalog.dart';
import 'decor_store.dart';

const _cream=Color(0xFFFFFAEF), _green=Color(0xFFA8BA7B), _ink=Color(0xFF6B553F);

class DecorHome extends StatefulWidget {
  const DecorHome({super.key,required this.owner,required this.onGroup});
  final String owner;
  final VoidCallback onGroup;
  @override State<DecorHome> createState()=>_DecorHomeState();
}
class _DecorHomeState extends State<DecorHome> {
  late final DecorStore store;
  bool editing=false;
  String? selected;
  ItemPosition? preview;
  @override void initState(){super.initState();store=DecorStore(widget.owner)..addListener(refresh);store.load();}
  void refresh(){if(mounted)setState((){});}
  @override void dispose(){store.removeListener(refresh);store.dispose();super.dispose();}
  void notice(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}

  Future<void> finishMove(String id) async {
    final p=preview;
    if(p==null)return;
    try {await store.move(id,p);}
    catch(e){notice(e.toString());}
    finally{if(mounted)setState(()=>preview=null);}
  }
  Future<void> returnItem() async {
    final id=selected;
    if(id==null)return;
    try {await store.putAway(id);if(mounted)setState(()=>selected=null);}
    catch(e){notice(e.toString());}
  }

  Future<void> openCollection({required bool shop}) async {
    String category='전체';
    String? feedback;
    await showModalBottomSheet<void>(
      context:context,isScrollControlled:true,showDragHandle:true,
      backgroundColor:_cream,
      builder:(sheetContext)=>StatefulBuilder(builder:(context,setSheet)=>AnimatedBuilder(
        animation:store,
        builder:(context,_) {
          final items=decorCatalog.where((i)=>(category=='전체'||i.category==category)
            &&(shop||store.data.owned.contains(i.id))).toList();
          return SafeArea(child:SizedBox(height:MediaQuery.sizeOf(context).height*.78,
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Padding(padding:const EdgeInsets.fromLTRB(20,0,20,10),child:Row(children:[
                Expanded(child:Text(shop?'방 꾸미기 · 상점':'내 아이템',style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold))),
                const SizedBox(width:8),const Icon(Icons.spa_outlined,color:_green),const SizedBox(width:6),Text('${store.data.sprouts}'),
              ])),
              Padding(padding:const EdgeInsets.symmetric(horizontal:20),child:Text(
                shop?'새싹으로 구매하면 아이템에 보관돼요.':'배치할 물건을 고른 뒤 방에서 드래그해 주세요.',
                style:const TextStyle(fontSize:12))),
              SizedBox(height:58,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:[
                for(final c in ['전체','가구','소품','의류 & 액세서리','기타 아이템']) Padding(
                  padding:const EdgeInsets.only(right:8),child:ChoiceChip(label:Text(c),selected:category==c,
                    onSelected:(_)=>setSheet(()=>category=c))),
              ])),
              if(feedback!=null) Padding(padding:const EdgeInsets.fromLTRB(20,0,20,8),child:Text(feedback!,style:const TextStyle(color:_ink))),
              Expanded(child:items.isEmpty?const Center(child:Text('아직 보관된 아이템이 없어요.\n방 꾸미기에서 첫 가구를 골라보세요.',textAlign:TextAlign.center)):
                LayoutBuilder(builder:(context,box){
                  final columns=box.maxWidth>=640?3:2;
                  return GridView.builder(padding:const EdgeInsets.fromLTRB(16,0,16,20),itemCount:items.length,
                    gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,
                      mainAxisExtent:250+(MediaQuery.textScalerOf(context).scale(14)-14)*4,
                      crossAxisSpacing:12,mainAxisSpacing:12),
                    itemBuilder:(context,index){
                      final item=items[index];
                      final owned=store.data.owned.contains(item.id), placed=store.data.placed.containsKey(item.id);
                      return Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(
                        color:Colors.white,borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xFFE7DCC6))),
                        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                          Expanded(child:ItemArt(item:item)),const SizedBox(height:6),
                          Text(item.name,textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.bold)),
                          const SizedBox(height:4),Text(shop?'새싹 ${item.price}개':placed?'방에 배치됨':'보관 중',textAlign:TextAlign.center,style:const TextStyle(fontSize:12)),
                          const SizedBox(height:8),
                          FilledButton(
                            onPressed:store.busy||(shop&&owned)?null:() async {
                              try {
                                if(shop) {
                                  await store.buy(item.id);
                                  if(sheetContext.mounted)setSheet(()=>feedback='${item.name}을 아이템에 보관했어요!');
                                } else {
                                  if(!placed)await store.place(item.id);
                                  if(!mounted)return;
                                  setState((){editing=true;selected=item.id;});
                                  if(sheetContext.mounted)Navigator.pop(sheetContext);
                                }
                              } catch(e){if(sheetContext.mounted)setSheet(()=>feedback=e.toString());}
                            },
                            child:Text(shop?(owned?'보유 중':'구매'):(placed?'위치 바꾸기':'방에 배치')),
                          ),
                        ]));
                    });
                })),
            ])));
        },
      )),
    );
  }

  Widget menu(IconData icon,String text,VoidCallback onTap)=>Expanded(child:Padding(
    padding:const EdgeInsets.symmetric(horizontal:4),child:Material(color:_cream,borderRadius:BorderRadius.circular(22),
      child:InkWell(onTap:store.busy?null:onTap,borderRadius:BorderRadius.circular(22),child:Padding(
        padding:const EdgeInsets.symmetric(vertical:18,horizontal:4),child:Column(children:[
          Icon(icon,size:34,color:_ink),const SizedBox(height:10),Text(text,textAlign:TextAlign.center),
        ]))))));

  Widget roomItems() => LayoutBuilder(builder:(context,box){
    final width=box.maxWidth, height=box.maxHeight;
    return ClipRect(child:Stack(children:[
      for(final entry in store.data.placed.entries) Builder(builder:(context){
        final item=decorById[entry.key]!;
        final iw=(width*item.width).clamp(32.0,width*.65).toDouble();
        final ih=(iw*item.source.height/item.source.width).clamp(24.0,height*.65).toDouble();
        final availableX=(width-iw).clamp(1.0,double.infinity).toDouble();
        final availableY=(height-ih).clamp(1.0,double.infinity).toDouble();
        final p=selected==item.id&&preview!=null?preview!:entry.value;
        return Positioned(left:p.x*availableX,top:p.y*availableY,width:iw,height:ih,
          child:Semantics(label:'${item.name}${editing?' · 드래그해서 이동':''}',
            child:GestureDetector(
              onTap:editing?()=>setState(()=>selected=item.id):null,
              onPanStart:!editing||store.busy?null:(_)=>setState((){selected=item.id;preview=entry.value;}),
              onPanUpdate:!editing||store.busy?null:(details){
                final current=preview??entry.value;
                setState(()=>preview=ItemPosition(
                  (current.x+details.delta.dx/availableX).clamp(0.0,1.0).toDouble(),
                  (current.y+details.delta.dy/availableY).clamp(0.0,1.0).toDouble()));
              },
              onPanEnd:!editing||store.busy?null:(_)=>finishMove(item.id),
              onPanCancel:()=>setState(()=>preview=null),
              child:DecoratedBox(decoration:BoxDecoration(
                border:editing&&selected==item.id?Border.all(color:const Color(0xFF78914E),width:2):null,
                borderRadius:BorderRadius.circular(10)),child:Padding(padding:const EdgeInsets.all(2),child:ItemArt(item:item))),
            )));
      }),
      // The egg is a character, not a purchased piece of furniture.
      Align( alignment: const Alignment(.25, .2),child:IgnorePointer(child:SizedBox(
        width:(width*.21).clamp(55.0,100.0).toDouble(),height:(width*.27).clamp(72.0,130.0).toDouble(),
        child:const CustomPaint(painter:EggPainter())))),
    ]));
  });

  @override Widget build(BuildContext context) {
    if(!store.ready){
      return Center(child:store.loadError==null?const CircularProgressIndicator():Padding(
        padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
          Text(store.loadError!,textAlign:TextAlign.center),TextButton(onPressed:store.busy?null:store.load,child:const Text('다시 불러오기')),
        ])));
    }
    final safeTop=MediaQuery.paddingOf(context).top;
    return Stack(fit:StackFit.expand,children:[
      const CustomPaint(painter:EmptyRoomPainter()),
      Positioned(top:safeTop+112,left:12,right:12,bottom:68,child:roomItems()),
      Positioned(top:0,left:0,right:0,child:SafeArea(bottom:false,child:Padding(
        padding:const EdgeInsets.fromLTRB(12,8,12,0),child:Column(mainAxisSize:MainAxisSize.min,children:[
          Row(children:[
            const Chip(avatar:Icon(Icons.egg_outlined),label:Text('작은 알 · Lv. 1'),backgroundColor:_cream),
            const Spacer(),Chip(avatar:const Icon(Icons.spa_outlined,color:_green),label:Text('${store.data.sprouts}'),backgroundColor:_cream),
          ]),
          Row(children:[
            if(editing) Expanded(child:Text(selected==null?'물건을 선택해 옮겨주세요.':decorById[selected]?.name??'',style:const TextStyle(fontSize:12))),
            if(editing&&selected!=null) TextButton(onPressed:store.busy||preview!=null?null:returnItem,child:const Text('보관하기')),
            if(!editing) const Spacer(),
            TextButton.icon(onPressed:store.busy||preview!=null?null:()=>setState((){editing=!editing;selected=null;}),
              icon:Icon(editing?Icons.check:Icons.open_with,size:18),label:Text(editing?'배치 완료':'배치 편집')),
          ]),
        ])))),
      DraggableScrollableSheet(key:ValueKey(editing),initialChildSize:editing ? .09 : .27,
        minChildSize:.09,maxChildSize:.46,snap:true,snapSizes:const[.27],shouldCloseOnMinExtent:false,
        builder:(context,controller)=>Container(
          decoration:const BoxDecoration(color:Color(0xFFF8ECD5),borderRadius:BorderRadius.vertical(top:Radius.circular(30)),
            boxShadow:[BoxShadow(color:Color(0x22000000),blurRadius:14,offset:Offset(0,-3))]),
          clipBehavior:Clip.antiAlias,
          child:ListView(controller:controller,physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.fromLTRB(12,0,12,20),children:[
            SizedBox(height:44,child:Center(child:Container(width:44,height:5,decoration:BoxDecoration(color:const Color(0xFFC7B89C),borderRadius:BorderRadius.circular(5))))),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              menu(Icons.backpack_outlined,'아이템',()=>openCollection(shop:false)),
              menu(Icons.cottage_outlined,'방 꾸미기',()=>openCollection(shop:true)),
              menu(Icons.groups_outlined,'독서모임',widget.onGroup),
            ]),
          ]))),
      if(store.busy) const Positioned(bottom:0,left:0,right:0,child:LinearProgressIndicator(minHeight:2)),
    ]);
  }
}

// Display regions of the original image at runtime, without rewriting image files.
class ItemArt extends StatelessWidget {
  const ItemArt({super.key,required this.item});
  final DecorItem item;
  static Future<ui.Image>? _image;
  static Future<ui.Image> loadImage() async {
    final bytes=await rootBundle.load('assets/images/decor_catalog.png');
    final codec=await ui.instantiateImageCodec(bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes));
    try{return (await codec.getNextFrame()).image;}finally{codec.dispose();}
  }
  @override Widget build(BuildContext context)=>FutureBuilder<ui.Image>(
    future:_image??=loadImage(),builder:(context,snapshot){
      if(snapshot.hasError)return Center(child:Text(item.name,textAlign:TextAlign.center));
      if(!snapshot.hasData)return const Center(child:SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:1)));
      return CustomPaint(painter:ItemPainter(snapshot.data!,item.source),child:const SizedBox.expand());
    });
}
class ItemPainter extends CustomPainter {
  ItemPainter(this.image,this.source);
  final ui.Image image;
  final Rect source;
  @override void paint(Canvas canvas,Size size){
    final fitted=applyBoxFit(BoxFit.contain,source.size,size);
    final dst=Alignment.center.inscribe(fitted.destination,Offset.zero&size);
    canvas.drawImageRect(image,source,dst,Paint()..filterQuality=FilterQuality.medium);
  }
  @override bool shouldRepaint(covariant ItemPainter old)=>old.image!=image||old.source!=source;
}
class EmptyRoomPainter extends CustomPainter {
  const EmptyRoomPainter();
  @override void paint(Canvas canvas,Size size){
    final paint=Paint()..color=const Color(0xFFF2E3C8);
    canvas.drawRect(Offset.zero&size,paint);
    final horizon=size.height*.51;
    canvas.drawRect(Rect.fromLTWH(0,horizon,size.width,size.height-horizon),paint..color=const Color(0xFFE5C39E));
    paint..color=const Color(0xFFCDA97E)..strokeWidth=1;
    canvas.drawLine(Offset(0,horizon),Offset(size.width,horizon),paint);
    for(double y=horizon+32;y<size.height;y+=38){canvas.drawLine(Offset(0,y),Offset(size.width,y),paint);}
    for(double x=-size.width;x<size.width*2;x+=size.width/4){
      canvas.drawLine(Offset(size.width/2+(x-size.width/2)*.3,horizon),Offset(x,size.height),paint);
    }
  }
  @override bool shouldRepaint(covariant EmptyRoomPainter old)=>false;
}
class EggPainter extends CustomPainter {
  const EggPainter();
  @override void paint(Canvas canvas,Size size){
    canvas.save();canvas.scale(size.width/100,size.height/130);
    final path=Path()..moveTo(50,4)..cubicTo(26,4,3,63,6,91)..cubicTo(10,132,91,132,95,91)
      ..cubicTo(98,63,73,4,50,4)..close();
    final p=Paint()..color=_cream;
    canvas.drawPath(path,p);canvas.drawPath(path,p..color=_ink..style=PaintingStyle.stroke..strokeWidth=2);
    p.style=PaintingStyle.fill;
    canvas.drawOval(const Rect.fromLTWH(25,35,12,19),p..color=const Color(0xFFD4DFB3));
    canvas.drawOval(const Rect.fromLTWH(70,95,12,15),p);
    canvas.drawOval(const Rect.fromLTWH(30,78,6,9),p..color=_ink);
    canvas.drawOval(const Rect.fromLTWH(65,78,6,9),p);
    canvas.drawOval(const Rect.fromLTWH(16,91,15,9),p..color=const Color(0xFFF0C3B3));
    canvas.drawOval(const Rect.fromLTWH(71,91,15,9),p);
    canvas.restore();
  }
  @override bool shouldRepaint(covariant EggPainter old)=>false;
}

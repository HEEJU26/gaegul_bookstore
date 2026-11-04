import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'decor_catalog.dart';

// First-time welcome gift. No furniture is initially owned or placed.
const initialSprouts = 300;
class DecorException implements Exception {
  DecorException(this.message);
  final String message;
  @override String toString() => message;
}
class ItemPosition {
  const ItemPosition(this.x, this.y);
  final double x, y;
  Map<String, double> toJson() => {'x':x, 'y':y};
}
class RoomData {
  RoomData({required this.sprouts, Set<String>? owned, Map<String,ItemPosition>? placed})
    : owned=Set.unmodifiable(owned ?? {}), placed=Map.unmodifiable(placed ?? {});
  final int sprouts;
  final Set<String> owned;
  final Map<String,ItemPosition> placed;
  String encode() => jsonEncode({'version':1,'sprouts':sprouts,'owned':owned.toList(),
    'placed':placed.map((id,p)=>MapEntry(id,p.toJson()))});
  factory RoomData.decode(String raw) {
    final m=jsonDecode(raw) as Map<String,dynamic>;
    if(m['version']!=1 || m['sprouts'] is! int || (m['sprouts'] as int)<0) {
      throw const FormatException('Invalid saved room');
    }
    final owned=(m['owned'] as List).cast<String>().toSet();
    if(owned.any((id)=>!decorById.containsKey(id))) throw const FormatException('Unknown item');
    final placed=<String,ItemPosition>{};
    for(final e in (m['placed'] as Map<String,dynamic>).entries) {
      final p=e.value as Map<String,dynamic>;
      final x=(p['x'] as num).toDouble(), y=(p['y'] as num).toDouble();
      if(!owned.contains(e.key)||!x.isFinite||!y.isFinite||x<0||x>1||y<0||y>1) {
        throw const FormatException('Invalid position');
      }
      placed[e.key]=ItemPosition(x,y);
    }
    return RoomData(sprouts:m['sprouts'] as int,owned:owned,placed:placed);
  }
}

typedef ReadRoom = Future<String?> Function(String key);
typedef WriteRoom = Future<void> Function(String key, String value);

class DecorStore extends ChangeNotifier {
  DecorStore(String owner, {ReadRoom? read, WriteRoom? write})
    : key='gaegul.decor.v1.$owner',
      _read=read ?? SharedPreferencesAsync().getString,
      _write=write ?? SharedPreferencesAsync().setString;
  final String key;
  final ReadRoom _read;
  final WriteRoom _write;
  RoomData data=RoomData(sprouts:initialSprouts);
  bool ready=false, busy=false, _closed=false;
  String? loadError;
  void _notify(){if(!_closed)notifyListeners();}
  @override void dispose(){_closed=true;super.dispose();}

  Future<void> load() async {
    if(busy) return;
    busy=true;_notify();
    try {
      final raw=await _read(key);
      data=raw==null ? RoomData(sprouts:initialSprouts) : RoomData.decode(raw);
      ready=true;loadError=null;
    } catch (_) {
      ready=false;
      loadError='방을 불러오지 못했어요. 기존 기록은 유지돼요. 다시 시도해 주세요.';
    } finally {busy=false;_notify();}
  }
  Future<void> _change(RoomData Function(RoomData) change) async {
    if(!ready||busy) throw DecorException('저장 중이에요. 잠시 기다려 주세요.');
    busy=true;_notify();
    try {
      final next=change(data);
      // Balance, inventory and room positions are written as one JSON snapshot.
      await _write(key,next.encode());
      data=next;
    } on DecorException {rethrow;}
    catch (_) {throw DecorException('저장하지 못했어요. 변경 전 상태를 유지했어요.');}
    finally {busy=false;_notify();}
  }
  Future<void> buy(String id) => _change((d) {
    final item=decorById[id];
    if(item==null) throw DecorException('찾을 수 없는 아이템이에요.');
    if(d.owned.contains(id)) throw DecorException('이미 보유한 아이템이에요.');
    if(d.sprouts<item.price) throw DecorException('새싹이 ${item.price-d.sprouts}개 부족해요.');
    return RoomData(sprouts:d.sprouts-item.price,owned:{...d.owned,id},placed:d.placed);
  });
  Future<void> place(String id) => _change((d) {
    if(!d.owned.contains(id)) throw DecorException('구매한 아이템만 배치할 수 있어요.');
    if(d.placed.containsKey(id)) return d;
    final positions=Map<String,ItemPosition>.of(d.placed);
    // Rugs start behind existing objects.
    final p=ItemPosition(.45,id=='window'||id=='wall'||id=='frame' ? .18 : .66);
    return RoomData(sprouts:d.sprouts,owned:d.owned,
      placed:id=='rug'||id=='mat'?{id:p,...positions}:{...positions,id:p});
  });
  Future<void> move(String id, ItemPosition p) => _change((d) {
    if(!d.placed.containsKey(id)) throw DecorException('방에 없는 아이템이에요.');
    if(!p.x.isFinite||!p.y.isFinite) throw DecorException('배치 위치를 확인해 주세요.');
    return RoomData(sprouts:d.sprouts,owned:d.owned,placed:{...d.placed,
      id:ItemPosition(p.x.clamp(0.0,1.0).toDouble(),p.y.clamp(0.0,1.0).toDouble())});
  });
  Future<void> putAway(String id) => _change((d) {
    final positions=Map<String,ItemPosition>.of(d.placed)..remove(id);
    return RoomData(sprouts:d.sprouts,owned:d.owned,placed:positions);
  });
}

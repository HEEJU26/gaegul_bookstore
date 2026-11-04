import 'dart:ui';

class DecorItem {
  const DecorItem(this.id, this.name, this.category, this.price, this.source, this.width);
  final String id, name, category;
  final int price;
  final Rect source;
  final double width;
}

// Coordinates refer to the unmodified 1254 x 1254 reference sheet.
// width is a fraction of the room width; object aspect ratios are preserved.
const decorCatalog = <DecorItem>[
  DecorItem('shelf','책꽂이','가구',180,Rect.fromLTWH(35,202,160,165),.30),
  DecorItem('sofa','소파','가구',220,Rect.fromLTWH(232,207,220,151),.39),
  DecorItem('table','테이블','가구',120,Rect.fromLTWH(483,233,155,118),.30),
  DecorItem('bed','침대','가구',250,Rect.fromLTWH(661,193,208,174),.39),
  DecorItem('rug','러그','가구',80,Rect.fromLTWH(886,250,184,104),.46),
  DecorItem('lamp','스탠드 조명','가구',100,Rect.fromLTWH(1095,204,113,154),.19),
  DecorItem('window','창문','가구',150,Rect.fromLTWH(34,433,166,145),.33),
  DecorItem('desk','책상 & 의자','가구',200,Rect.fromLTWH(249,425,191,164),.35),
  DecorItem('drawers','서랍장','가구',130,Rect.fromLTWH(483,428,139,160),.25),
  DecorItem('wardrobe','옷장','가구',180,Rect.fromLTWH(653,424,152,173),.29),
  DecorItem('house','개굴 하우스','가구',220,Rect.fromLTWH(828,443,180,157),.34),
  DecorItem('pond','연못','가구',200,Rect.fromLTWH(1030,465,192,131),.39),
  DecorItem('books','책 더미','소품',40,Rect.fromLTWH(47,704,135,103),.18),
  DecorItem('mug','머그컵','소품',30,Rect.fromLTWH(242,713,108,96),.12),
  DecorItem('plant','화분','소품',50,Rect.fromLTWH(385,678,112,129),.17),
  DecorItem('pencils','연필꽂이','소품',35,Rect.fromLTWH(544,687,72,121),.12),
  DecorItem('clock','알람시계','소품',60,Rect.fromLTWH(681,699,94,114),.15),
  DecorItem('frame','액자','소품',45,Rect.fromLTWH(836,714,97,101),.17),
  DecorItem('flower','꽃 장식','소품',30,Rect.fromLTWH(991,727,73,72),.13),
  DecorItem('wall','벽 장식','소품',55,Rect.fromLTWH(1109,676,106,132),.18),
  DecorItem('hoodie','후드티','의류 & 액세서리',100,Rect.fromLTWH(46,909,127,103),.18),
  DecorItem('raincoat','비옷','의류 & 액세서리',100,Rect.fromLTWH(209,908,110,105),.18),
  DecorItem('hat','모자','의류 & 액세서리',65,Rect.fromLTWH(357,922,124,89),.17),
  DecorItem('scarf','목도리','의류 & 액세서리',55,Rect.fromLTWH(528,920,99,91),.16),
  DecorItem('glasses','안경','의류 & 액세서리',50,Rect.fromLTWH(670,946,109,64),.14),
  DecorItem('bag','가방','의류 & 액세서리',80,Rect.fromLTWH(817,904,121,107),.18),
  DecorItem('ribbon','리본','의류 & 액세서리',35,Rect.fromLTWH(979,937,84,70),.13),
  DecorItem('pouch','파우치','의류 & 액세서리',45,Rect.fromLTWH(1104,926,95,82),.15),
  DecorItem('bookmark','책갈피','기타 아이템',40,Rect.fromLTWH(39,1104,121,97),.16),
  DecorItem('tablet','태블릿','기타 아이템',160,Rect.fromLTWH(187,1106,96,96),.17),
  DecorItem('laptop','노트북','기타 아이템',200,Rect.fromLTWH(304,1107,117,94),.20),
  DecorItem('drink','음료','기타 아이템',30,Rect.fromLTWH(472,1086,71,115),.12),
  DecorItem('snack','간식','기타 아이템',35,Rect.fromLTWH(598,1102,108,100),.16),
  DecorItem('cushion','쿠션','기타 아이템',60,Rect.fromLTWH(735,1112,111,88),.20),
  DecorItem('globe','스노우볼','기타 아이템',100,Rect.fromLTWH(885,1096,110,106),.18),
  DecorItem('mat','발매트','기타 아이템',55,Rect.fromLTWH(1039,1104,131,92),.24),
];

final decorById = {for (final item in decorCatalog) item.id: item};

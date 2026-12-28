// Run from the repository root with flutter test tool/render_launcher.dart.
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/ui/design/brand.dart';

Future<void> render(String name, int size, {bool foreground=false,bool round=false}) async {
  final recorder=PictureRecorder();
  final canvas=Canvas(recorder)..scale(size/512);
  if(!foreground){
    final base=Paint()..color=ZBrand.tile;
    if(round){canvas.drawCircle(ZBrand.center,256,base);}else{canvas.drawRRect(ZBrand.plate,base);}
  }else{
    // Android crops the 108dp adaptive layer to a 72dp viewport.
    canvas.translate(256/3,256/3);
    canvas.scale(2/3);
  }
  ZBrand.drawArcs(canvas);
  canvas.drawCircle(ZBrand.center,15,Paint()..color=ZBrand.focus);
  final picture=recorder.endRecording();
  final image=await picture.toImage(size,size);
  final bytes=await image.toByteData(format:ImageByteFormat.png);
  await File(name).writeAsBytes(bytes!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
}

void main(){
  test('Render all Android densities from the brand master',()async{
    await render('assets/icons/zync_logo.png',512);
    for(final entry in {'mdpi':1.0,'hdpi':1.5,'xhdpi':2.0,'xxhdpi':3.0,'xxxhdpi':4.0}.entries){
      final path='android/app/src/main/res/mipmap-${entry.key}/ic_launcher';
      final size=(48*entry.value).round();
      await render('$path.png',size);
      await render('${path}_round.png',size,round:true);
      await render('${path}_foreground.png',(108*entry.value).round(),foreground:true);
    }
  });
}

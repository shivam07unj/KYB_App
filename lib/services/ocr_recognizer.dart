import 'dart:typed_data';
import 'ocr_recognizer_stub.dart'
    if (dart.library.html) 'ocr_recognizer_web.dart' as platform;

Future<String> recognizeLabel(Uint8List bytes) =>
    platform.recognizeLabel(bytes);

Future<Uint8List> captureLabelPhoto() => platform.captureLabelPhoto();

Future<String> scanWebBarcode() => platform.scanWebBarcode();

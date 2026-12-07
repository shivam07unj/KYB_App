import 'dart:typed_data';

Future<String> recognizeLabel(Uint8List bytes) =>
    Future.error(UnsupportedError('Browser OCR is only available on web.'));

Future<Uint8List> captureLabelPhoto() =>
    Future.error(UnsupportedError('Browser camera is only available on web.'));

Future<String> scanWebBarcode() => Future.error(
    UnsupportedError('Browser barcode scanning is only available on web.'));

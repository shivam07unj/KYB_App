import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'dart:typed_data';

Future<String> recognizeLabel(Uint8List bytes) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes]));
  try {
    final promise =
        js_util.callMethod<Object>(html.window, 'kybRecognizeImage', [url]);
    return await js_util.promiseToFuture<String>(promise);
  } finally {
    html.Url.revokeObjectUrl(url);
  }
}

Future<Uint8List> captureLabelPhoto() async {
  final promise =
      js_util.callMethod<Object>(html.window, 'kybCaptureLabelPhoto', const []);
  final dataUrl = await js_util.promiseToFuture<String>(promise);
  final encoded = dataUrl.split(',').last;
  return Uint8List.fromList(html.window.atob(encoded).codeUnits);
}

Future<String> scanWebBarcode() async {
  final promise =
      js_util.callMethod<Object>(html.window, 'kybScanBarcode', const []);
  return js_util.promiseToFuture<String>(promise);
}

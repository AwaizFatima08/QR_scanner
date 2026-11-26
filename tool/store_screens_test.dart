// ignore_for_file: invalid_use_of_visible_for_testing_member
// Renders the real app UI in its key states for the Play screenshots.
//
//   flutter test tool/store_screens_test.dart && flutter test tool/make_graphics_test.dart
//
// Writes store-assets/raw/*.png (1080 px wide); make_graphics_test.dart then
// frames and captions them into store-assets/screenshots/. The camera view is
// replaced by a drawn scene holding a real QR code (store-assets/src/).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scanlink/ads/ads.dart';
import 'package:scanlink/app.dart';
import 'package:scanlink/services/history.dart';
import 'package:scanlink/services/settings.dart';
import 'package:scanlink/views/scanner_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const logical = Size(411, 890);
ui.Image? qrImage;
ui.Image? tableImage;

/// homidev photo of a cafe table (assets/ASSET-REGISTER.md); its blank card sits ~56% down the picture.
const tablePath = 'assets/images/20261126-1444-qr-code-scanner-image-04_raw.png';
const ratio = 1080 / 411;
final boundary = GlobalKey();

Future<void> loadFonts() async {
  const dir = '/mnt/storage/projects/flutter/bin/cache/artifacts/material_fonts';
  ByteData read(String f) => ByteData.sublistView(File('$dir/$f').readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Black', 'Light']) {
    roboto.addFont(Future.value(read('Roboto-$w.ttf')));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(Future.value(read('MaterialIcons-Regular.otf')))).load();
}

/// Stand-in for the camera: ScanLink's real QR code on the card of a homidev cafe-table photo.
class FakeCameraScene extends StatelessWidget {
  const FakeCameraScene({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Scale the square photo so its card lands under the scan frame (45% down the screen).
        final side = box.maxHeight * 1.3;
        final top = box.maxHeight * 0.45 - side * 0.56;
        return ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: (box.maxWidth - side) / 2,
                top: top,
                width: side,
                height: side,
                child: RawImage(image: tableImage, fit: BoxFit.cover, filterQuality: FilterQuality.high),
              ),
              Align(
                alignment: const Alignment(0, -0.1),
                child: Transform.rotate(
                  angle: -0.03,
                  child: Container(
                    width: 214,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F8F6),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black26, offset: Offset(0, 4))],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RawImage(image: qrImage, width: 190, height: 190, filterQuality: FilterQuality.none),
                        const SizedBox(height: 6),
                        const Text(
                          'Scan for our menu',
                          style: TextStyle(color: Color(0xFF3A3530), fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<(AppServices, ScannerPageState)> pump(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
  tester.view.physicalSize = logical * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'vibrate': false, ...prefs});
  final sp = await SharedPreferences.getInstance();
  final settings = Settings(sp);
  tableImage ??= await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(File(tablePath).readAsBytesSync());
    return (await codec.getNextFrame()).image;
  });
  qrImage ??= await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(File('store-assets/src/qr-homilabs.png').readAsBytesSync());
    return (await codec.getNextFrame()).image;
  });
  final services = AppServices(
    settings: settings,
    history: History(sp),
    ads: Ads(network: NoAdNetwork(), settings: settings),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ScanLinkApp(services: services, scanner: const FakeCameraScene()),
    ),
  );
  await tester.pumpAndSettle();
  return (services, tester.state<ScannerPageState>(find.byType(ScannerPage)));
}

Future<void> shoot(WidgetTester tester, String name) async {
  final ro = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await ro.toImage(pixelRatio: ratio);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('store-assets/raw/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> scan(WidgetTester tester, ScannerPageState page, String raw, String format) async {
  page.handleCamera((raw: raw, format: format));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('scan', (tester) async {
    await pump(tester);
    await shoot(tester, '01-scan');
  });

  testWidgets('link', (tester) async {
    final (_, page) = await pump(tester);
    await scan(tester, page, 'https://tools.homilabs.org/', 'qrCode');
    await shoot(tester, '02-link');
  });

  testWidgets('wifi', (tester) async {
    final (_, page) = await pump(tester);
    await scan(tester, page, 'WIFI:T:WPA;S:Cafe Guest;P:latte2026;;', 'qrCode');
    await shoot(tester, '03-wifi');
  });

  testWidgets('contact from picture', (tester) async {
    final (s, _) = await pump(tester);
    await s.history.add(
      HistoryEntry(
        raw:
            'BEGIN:VCARD\nVERSION:3.0\nN:Khan;Ayesha;;;\nFN:Ayesha Khan\nORG:Bright Bakery\n'
            'TEL:+92 300 1234567\nEMAIL:ayesha@example.com\nEND:VCARD',
        format: 'qrCode',
        time: DateTime(2026, 10, 22, 18, 5),
        fromImage: true,
      ),
    );
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayesha Khan'));
    await tester.pumpAndSettle();
    await shoot(tester, '04-contact');
  });

  testWidgets('history', (tester) async {
    final (s, _) = await pump(tester);
    final entries = [
      ('https://www.example.com/menu', 'qrCode', false),
      ('5012345678900', 'ean13', false),
      ('WIFI:T:WPA;S:Cafe Guest;P:latte2026;;', 'qrCode', false),
      ('geo:24.8607,67.0011', 'qrCode', true),
      ('tel:+923001234567', 'qrCode', false),
      ('mailto:hello@example.com?subject=Hi', 'qrCode', true),
      ('https://tools.homilabs.org/', 'qrCode', false),
    ];
    var minute = 0;
    for (final (raw, format, img) in entries.reversed) {
      await s.history.add(
        HistoryEntry(raw: raw, format: format, time: DateTime(2026, 10, 22, 9, minute += 37), fromImage: img),
      );
    }
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await shoot(tester, '05-history');
  });

  testWidgets('settings', (tester) async {
    await pump(tester, prefs: {'vibrate': true});
    await tester.tap(find.byTooltip('Settings and about'));
    await tester.pumpAndSettle();
    await shoot(tester, '06-settings');
  });
}

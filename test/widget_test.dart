import 'package:flutter_test/flutter_test.dart';
import 'package:zero_anomalie/main.dart';

void main() {
  testWidgets('L’application affiche la page de connexion', (tester) async {
    await tester.pumpWidget(const ZeroAnomalieApp());
    expect(find.text('ZÉRO ANOMALIE'), findsOneWidget);
  });
}
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart'; // Vérifiez que 'frontend' correspond au 'name:' dans votre pubspec.yaml

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Remplacez MyApp() par BoutiqueProApp()
    await tester.pumpWidget(const BoutiqueProApp());
  });
}

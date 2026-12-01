import 'package:material_ui/material_ui.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const BoutiqueProApp());
}

class BoutiqueProApp extends StatelessWidget {
  const BoutiqueProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Boutique Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E3A8A),
          primary: const Color(0xFF1E3A8A),
        ),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}

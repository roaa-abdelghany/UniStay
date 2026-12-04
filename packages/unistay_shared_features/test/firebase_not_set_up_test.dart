import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

void main() {
  testWidgets('the not-set-up screen names the app folder and the flutterfire command', (tester) async {
    await tester.pumpWidget(const FirebaseNotSetUpApp(appFolder: 'apps/student_mobile'));
    await tester.pumpAndSettle();

    expect(find.text('Firebase is not set up for this platform'), findsOneWidget);
    expect(
      find.text('Run `flutterfire configure` in the apps/student_mobile folder, then start the app again.'),
      findsOneWidget,
    );
  });
}

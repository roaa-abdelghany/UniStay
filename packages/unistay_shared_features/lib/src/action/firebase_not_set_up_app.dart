import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// Shown instead of the app when `firebase_options.dart` has no configuration for this platform. Makes no Firebase
/// calls. [appFolder] is the app's folder, for the `flutterfire configure` hint.
class FirebaseNotSetUpApp extends StatelessWidget {
  const FirebaseNotSetUpApp({super.key, required String this.appFolder});

  /// For an emulator build whose native configuration names a real project (see `startFirebase`; not
  /// the combined app's Android debug build, which ignores that file): it must not run.
  const FirebaseNotSetUpApp.emulator({super.key}) : appFolder = null;

  final String? appFolder;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) {
            final l = context.l10n;
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          appFolder == null ? l.firebaseEmulatorTitle : l.firebaseSetupTitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          switch (appFolder) {
                            final folder? => l.firebaseSetupBody(folder),
                            null => l.firebaseEmulatorBody(emulatorProjectId),
                          },
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

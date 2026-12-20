import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Web options for the UniStay Firebase project. The admin dashboard runs in the browser only.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError('The UniStay admin dashboard runs in the browser only.');
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAEqnUu95HrfYRDelfMJC98v51LajrMz1M',
    appId: '1:638495022398:web:9a6ef3638415bebe82206f',
    messagingSenderId: '638495022398',
    projectId: 'unistay-3a88c',
    authDomain: 'unistay-3a88c.firebaseapp.com',
    storageBucket: 'unistay-3a88c.firebasestorage.app',
    measurementId: 'G-8XW9XNM1ZE',
  );
}

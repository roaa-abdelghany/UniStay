import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Web options for the UniStay Firebase project. The admin dashboard runs in the browser only.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError('The UniStay admin dashboard runs in the browser only.');
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCfLVkHqvB9G1TCiXTWjypWgO68ROZxU8Y',
    appId: '1:361501606842:web:4a171d8ffe192636e25383',
    messagingSenderId: '361501606842',
    projectId: 'unistay-live',
    authDomain: 'unistay-live.firebaseapp.com',
    storageBucket: 'unistay-live.firebasestorage.app',
    measurementId: 'G-5L4VQBPQDT',
  );
}

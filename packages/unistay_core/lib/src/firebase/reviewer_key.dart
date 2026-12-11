import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Id of `properties/{pid}/reviewers/{key}`, which allows one review per email address: the
/// SHA-256 of the address in lower case. firestore.rules checks the same value.
String reviewerKey(String email) => sha256.convert(utf8.encode(email.toLowerCase())).toString();

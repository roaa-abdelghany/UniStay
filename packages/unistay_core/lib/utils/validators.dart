abstract final class Validators {
  static bool isValidEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);

  static bool isNotEmpty(String value) => value.trim().isNotEmpty;
}

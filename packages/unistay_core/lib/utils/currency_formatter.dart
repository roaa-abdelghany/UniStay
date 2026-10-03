import 'package:intl/intl.dart';

abstract final class CurrencyFormatter {
  static String format(num amount,
          {String locale = 'en_US', String name = 'USD'}) =>
      NumberFormat.currency(locale: locale, name: name).format(amount);
}

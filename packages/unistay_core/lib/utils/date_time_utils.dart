import 'package:intl/intl.dart';

abstract final class DateTimeUtils {
  static String formatDate(DateTime value, {String pattern = 'MMM d, y'}) =>
      DateFormat(pattern).format(value);
}

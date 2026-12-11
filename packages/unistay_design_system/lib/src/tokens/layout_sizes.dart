/// The widths the apps lay out for.
abstract final class AppLayout {
  /// From this window width the tabs move from a bottom bar to a rail at the side, and the content
  /// may be wider than a phone's.
  static const double wideBreakpoint = 720;

  /// The width of the content on a narrower window, as on a phone.
  static const double phoneWidth = 430;

  /// The widest the content, rail included, grows in the student and landlord apps.
  static const double maxContentWidth = 840;

  /// The smallest side of anything that can be touched.
  static const double minTouchTarget = 48;
}

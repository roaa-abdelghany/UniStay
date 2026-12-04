/// The most documents the security rules let one query of an account that is no administrator ask
/// for (`firestore.rules`, `atMost`: change both). Every query of the apps names a limit within these.
abstract final class QueryCaps {
  static const properties = 500;
  static const bookings = 2000;
  static const messages = 2000;
  static const conversations = 2000;
  static const reviews = 2000;
  static const notifications = 1000;
  static const dailyStats = 400;
}

/// How many records the live lists read at a time. Others add to these lists, so none is read
/// whole; the screens load further pages on request.
abstract final class PageSizes {
  /// Conversations in the Messages list.
  static const conversations = 50;

  /// Messages of one open conversation.
  static const thread = 50;

  /// Unread messages counted for the badge.
  static const unread = 100;

  /// A landlord's, or a student's, booking and visit requests.
  static const bookings = 50;

  /// Reviews of one listing.
  static const reviews = 30;

  /// The inbox.
  static const notifications = 30;

  /// Open reports of one kind.
  static const reports = 50;

  /// Verification records of one status.
  static const verifications = 50;

  /// Resolved reports of one kind. Only this many of the newest are shown; there is no further page.
  static const resolvedReports = 100;
}

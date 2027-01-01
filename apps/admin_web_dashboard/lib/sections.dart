import 'package:flutter/material.dart';

/// The pages of the dashboard, in sidebar order.
enum AdminSection {
  overview(Icons.dashboard_outlined),
  verifications(Icons.verified_user_outlined),
  users(Icons.people_outline),
  listings(Icons.apartment_outlined),
  bookings(Icons.event_note_outlined),
  reviews(Icons.rate_review_outlined),
  reports(Icons.flag_outlined),
  support(Icons.support_agent_outlined),
  billing(Icons.payments_outlined),
  activity(Icons.history);

  const AdminSection(this.icon);
  final IconData icon;

  /// Sections currently backed entirely by the own API.
  static const available = [
    overview,
    verifications,
    users,
    listings,
    reports,
    support,
    billing
  ];
}

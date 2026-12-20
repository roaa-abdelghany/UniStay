import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// The landlord's own listings, live.
class LandlordPropertiesCubit extends UserListCubit<Property> {
  LandlordPropertiesCubit({required super.session, required PropertyRepository properties})
      : super(source: (me) => properties.watchByLandlord(me.id));

  Property? byId(String id) {
    for (final p in state.items) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Booking and visit requests for the landlord's listings, newest first, a page at a time.
class LandlordBookingsCubit extends UserListCubit<Booking> {
  LandlordBookingsCubit({required super.session, required BookingRepository bookings})
      : super.paged(
          source: (me, limit) => bookings.watchForLandlord(me.id, limit: limit),
          pageSize: PageSizes.bookings,
        );
}

/// The accepted visits and move-ins from today on, soonest first: the dashboard's agenda. Read on
/// their own, so that what is coming up is there however long ago it was asked for.
class LandlordAgendaCubit extends UserListCubit<Booking> {
  LandlordAgendaCubit({required super.session, required BookingRepository bookings})
      : super(
          source: (me) => bookings.watchAcceptedAheadForLandlord(me.id, fromDay: isoDate(DateTime.now()), limit: 50),
        );
}

/// The requests still waiting for an answer, read on their own so that newer answered requests
/// never push them off the page.
class LandlordPendingCubit extends UserListCubit<Booking> {
  LandlordPendingCubit({required super.session, required BookingRepository bookings})
      : super.paged(
          source: (me, limit) => bookings.watchPendingForLandlord(me.id, limit: limit),
          pageSize: PageSizes.bookings,
        );
}

/// Handed to the requests page to show the card of one kind. Every instance is a new request, so
/// the same card can be asked for again after the landlord has moved to the other one.
class RequestsTarget {
  RequestsTarget(this.kind, {this.focus});

  final BookingKind kind;

  /// The request to show first, in the view it belongs to, whether or not the loaded pages have it.
  final Booking? focus;
}

abstract final class LandlordRoutes {
  static const dashboard = '/dashboard';
  static const properties = '/properties';
  static const requests = '/requests';
  static const newProperty = '/properties/new';
  static String editProperty(String id) => '/properties/$id/edit';

  /// One listing at a glance: its photos, figures and requests.
  static String overview(String id) => '/properties/$id';
  static String student(String id) => '/students/$id';

  /// The figures of every listing together.
  static const analytics = '/analytics';

  /// Plans, boosts and orders.
  static const grow = '/grow';
  static String analyticsOf(String propertyId) => '/analytics/$propertyId';
}

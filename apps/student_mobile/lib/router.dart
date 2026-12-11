import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'screens/alarm_screens.dart';
import 'screens/assistant_screen.dart';
import 'screens/booking_screens.dart';
import 'screens/filters_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/property_details_screen.dart';
import 'screens/reviews_screen.dart';
import 'screens/roommate_home_screen.dart';
import 'screens/saved_screens.dart';
import 'screens/search_screen.dart';
import 'state/roommate_cubit.dart';
import 'state/student_state.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Paths this router serves for a student, for returning to a link after sign-in. Chat needs its arguments, so it is
/// not one of them.
final _studentReturnPaths = [
  RegExp(
    r'^/(home|search|search/map|saved|saved-list|filters|compare|recently-viewed|my-bookings|assistant|messages|profile|edit-profile'
    r'|notifications|blocked-people|verification|help|legal|open)$',
  ),
  RegExp(r'^/property/[^/]+(/reviews|/book)?$'),
];

/// [combined]: part of the combined UniStay app, where the auth screens offer
/// both roles.
GoRouter buildStudentRouter(SessionCubit session, {bool combined = false}) => GoRouter(
      navigatorKey: _rootKey,
      initialLocation: StudentRoutes.home,
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) =>
          SharedRoutes.redirect(
            session.state,
            state,
            StudentRoutes.home,
            role: UserRole.student,
            returnPaths: _studentReturnPaths,
          ),
      routes: [
        GoRoute(path: SharedRoutes.loading, builder: (_, __) => const LoadingScreen()),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: PushTarget.path,
          pageBuilder: (_, s) => openPushPage(
            s,
            OpenPushScreen(
              target: PushTarget.fromData(s.uri.queryParameters),
              home: StudentRoutes.home,
              room: StudentRoutes.saved,
              openBooking: (router, booking) => goThenPush(
                router,
                StudentRoutes.home,
                booking == null
                    ? StudentRoutes.myBookings
                    : StudentRoutes.myBookingsOf(booking.kind, focus: booking.id),
              ),
            ),
          ),
        ),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(
          path: SharedRoutes.login,
          builder: (_, __) => AuthScreen(mode: AuthMode.login, role: combined ? null : UserRole.student),
        ),
        GoRoute(
          path: SharedRoutes.signup,
          builder: (_, __) => AuthScreen(mode: AuthMode.signup, role: combined ? null : UserRole.student),
        ),

        // ---- Tabs with the bottom navigation bar ----
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AlarmGate(
              child: NavShell(
            navigationShell: shell,
            items: [
              NavItem(icon: Icons.home_outlined, label: (l) => l.navHome),
              NavItem(icon: Icons.search_rounded, label: (l) => l.navSearch),
              NavItem(
                icon: Icons.favorite_border_rounded,
                label: (l) => l.navSaved,
                // Someone who has moved in has their roommate home here; Saved stays in Profile.
                change: (context) => context.watch<RoommateCubit?>()?.state.home == null
                    ? null
                    : (icon: Icons.cottage_outlined, label: context.l10n.navRoom),
              ),
              NavItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: (l) => l.navMessages,
                badge: unreadBadge,
              ),
              NavItem(icon: Icons.person_outline_rounded, label: (l) => l.navProfile),
            ],
          )),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(path: StudentRoutes.home, builder: (_, __) => const HomeScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: StudentRoutes.search,
                builder: (_, __) => const SearchScreen(),
                routes: [
                  GoRoute(
                    path: 'map',
                    builder: (_, state) => MapScreen(
                      focusId: state.uri.queryParameters['focus'],
                      focusRequest: state.uri.queryParameters['at'],
                    ),
                  ),
                ],
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(path: StudentRoutes.saved, builder: (_, __) => const SavedOrRoomTab()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(path: SharedRoutes.messages, builder: (_, __) => const MessagesScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: SharedRoutes.profile,
                builder: (_, __) => ProfileScreen(
                  roleEntries: (context, me) => [
                    ProfileMenuEntry(
                      icon: Icons.calendar_today_outlined,
                      label: context.l10n.profileMyBookings,
                      onTap: () => context.push(StudentRoutes.myBookings),
                    ),
                    ProfileMenuEntry(
                      icon: Icons.favorite_border_rounded,
                      label: context.l10n.savedTitle,
                      badge: '${me.favorites.length}',
                      onTap: () => context.read<RoommateCubit?>()?.state.home == null
                          ? context.go(StudentRoutes.saved)
                          : context.push(StudentRoutes.savedList),
                    ),
                    ProfileMenuEntry(
                      icon: Icons.visibility_outlined,
                      label: context.l10n.profileRecentlyViewed,
                      badge: '${me.recentlyViewed.length}',
                      onTap: () => context.push(StudentRoutes.recentlyViewed),
                    ),
                  ],
                ),
              ),
            ]),
          ],
        ),

        // ---- Full-screen pages (no bottom bar) ----
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: StudentRoutes.filters,
          builder: (_, __) => const FiltersScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/property/:id',
          builder: (_, s) {
            final id = s.pathParameters['id']!;
            // Absent for a link, and on the web after going back or forward in the browser.
            final extra = s.extra;
            return PropertyDetailsScreen(
              propertyId: id,
              opening: extra is ListingOpening && extra.preview.id == id ? extra : null,
            );
          },
          routes: [
            GoRoute(
              parentNavigatorKey: _rootKey,
              path: 'reviews',
              builder: (_, s) => ReviewsScreen(propertyId: s.pathParameters['id']!),
            ),
            GoRoute(
              parentNavigatorKey: _rootKey,
              path: 'book',
              builder: (_, s) => BookingScreen(propertyId: s.pathParameters['id']!),
            ),
          ],
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: StudentRoutes.savedList,
          builder: (_, __) => const SavedScreen(pushed: true),
        ),
        GoRoute(parentNavigatorKey: _rootKey, path: StudentRoutes.compare, builder: (_, __) => const CompareScreen()),
        GoRoute(parentNavigatorKey: _rootKey, path: StudentRoutes.assistant, builder: (_, __) => const AssistantScreen()),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: StudentRoutes.recentlyViewed,
          builder: (_, __) => const RecentlyViewedScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: StudentRoutes.myBookings,
          builder: (_, s) => MyBookingsScreen(
            kind: s.uri.queryParameters['kind'] == BookingKind.visit.value ? BookingKind.visit : BookingKind.booking,
            focusId: s.uri.queryParameters['focus'],
          ),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.chat,
          redirect: (_, s) => s.extra is ChatArgs ? null : SharedRoutes.messages,
          builder: (_, s) => ChatScreen(
            args: s.extra! as ChatArgs,
            onViewProperty: (context, propertyId) => openProperty(context, propertyId),
          ),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.editProfile,
          builder: (_, __) => const EditProfileScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.notifications,
          builder: (context, __) {
            // Asked for now, so that the requests are being read before one of them is tapped.
            context.read<StudentBookingsCubit>();
            return NotificationsScreen(
              onOpenRoom: (context) => context.go(StudentRoutes.saved),
              onOpenBookings: (context, notification) => context.push(StudentRoutes.myBookingsOf(
                  notification.bookingKind(context.read<StudentBookingsCubit>().state.items))),
            );
          },
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.blockedPeople,
          builder: (_, __) => const BlockedPeopleScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.verification,
          builder: (_, __) => const VerificationScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.verifyEmail,
          pageBuilder: (_, s) => emailCodePage(s),
        ),
        GoRoute(parentNavigatorKey: _rootKey, path: SharedRoutes.help, builder: (_, __) => const HelpCenterScreen()),
        GoRoute(parentNavigatorKey: _rootKey, path: SharedRoutes.legal, builder: (_, __) => const LegalScreen()),
      ],
    );

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'screens/analytics_screens.dart';
import 'screens/grow_screen.dart';
import 'screens/dashboard_screens.dart';
import 'screens/property_form_screen.dart';
import 'screens/property_overview_screen.dart';
import 'state/landlord_state.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Paths this router serves for a landlord, for returning to a link after sign-in. Chat needs its arguments, so it is
/// not one of them.
final _landlordReturnPaths = [
  RegExp(
    r'^/(dashboard|properties|properties/new|requests|messages|profile|edit-profile|notifications|blocked-people'
    r'|verification|help|legal|analytics|grow|open)$',
  ),
  RegExp(r'^/properties/(?!new$)[^/]+$'),
  RegExp(r'^/analytics/[^/]+$'),
  RegExp(r'^/properties/[^/]+/edit$'),
  RegExp(r'^/students/[^/]+$'),
];

/// [combined]: part of the combined UniStay app, where the auth screens offer
/// both roles.
GoRouter buildLandlordRouter(SessionCubit session, {bool combined = false}) => GoRouter(
      navigatorKey: _rootKey,
      initialLocation: LandlordRoutes.dashboard,
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) =>
          SharedRoutes.redirect(
            session.state,
            state,
            LandlordRoutes.dashboard,
            role: UserRole.landlord,
            returnPaths: _landlordReturnPaths,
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
              home: LandlordRoutes.dashboard,
              listings: LandlordRoutes.properties,
              // Requests is a tab, so it is switched to.
              openBooking: (router, booking) => router.go(
                LandlordRoutes.requests,
                extra: booking == null ? null : RequestsTarget(booking.kind, focus: booking),
              ),
            ),
          ),
        ),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(
          path: SharedRoutes.login,
          builder: (_, __) => AuthScreen(mode: AuthMode.login, role: combined ? null : UserRole.landlord),
        ),
        GoRoute(
          path: SharedRoutes.signup,
          builder: (_, __) => AuthScreen(mode: AuthMode.signup, role: combined ? null : UserRole.landlord),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => NavShell(
            navigationShell: shell,
            items: [
              NavItem(icon: Icons.dashboard_outlined, label: (l) => l.navDashboard),
              NavItem(icon: Icons.apartment_rounded, label: (l) => l.navMyProperties),
              NavItem(icon: Icons.assignment_outlined, label: (l) => l.navRequests),
              NavItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: (l) => l.navMessages,
                badge: unreadBadge,
              ),
              NavItem(icon: Icons.person_outline_rounded, label: (l) => l.navProfile),
            ],
          ),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(path: LandlordRoutes.dashboard, builder: (_, __) => const DashboardScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(path: LandlordRoutes.properties, builder: (_, __) => const MyPropertiesScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: LandlordRoutes.requests,
                builder: (_, s) {
                  final extra = s.extra;
                  return BookingRequestsScreen(target: extra is RequestsTarget ? extra : null);
                },
              ),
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
                      icon: Icons.dashboard_outlined,
                      label: context.l10n.landlordDashboardTitle,
                      onTap: () => context.go(LandlordRoutes.dashboard),
                    ),
                    ProfileMenuEntry(
                      icon: Icons.apartment_rounded,
                      label: context.l10n.landlordMyProperties,
                      onTap: () => context.go(LandlordRoutes.properties),
                    ),
                    ProfileMenuEntry(
                      icon: Icons.assignment_outlined,
                      label: context.l10n.landlordBookingRequests,
                      onTap: () => context.go(LandlordRoutes.requests),
                    ),
                    if (context.services.billing != null)
                      ProfileMenuEntry(
                        icon: Icons.rocket_launch_outlined,
                        label: context.l10n.localeName.startsWith('ar') ? 'نمّي إعلاناتك' : 'Grow your listings',
                        onTap: () => context.push(LandlordRoutes.grow),
                      ),
                  ],
                ),
              ),
            ]),
          ],
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: LandlordRoutes.newProperty,
          builder: (_, __) => const PropertyFormRoute(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/properties/:id',
          builder: (_, s) => PropertyOverviewScreen(propertyId: s.pathParameters['id']!),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/properties/:id/edit',
          builder: (_, s) => PropertyFormRoute(propertyId: s.pathParameters['id']),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: LandlordRoutes.grow,
          builder: (_, __) => const GrowScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: LandlordRoutes.analytics,
          builder: (_, __) => const AnalyticsScreen(),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/analytics/:id',
          builder: (_, s) => AnalyticsScreen(propertyId: s.pathParameters['id']),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: SharedRoutes.chat,
          redirect: (_, s) => s.extra is ChatArgs ? null : SharedRoutes.messages,
          builder: (_, s) => ChatScreen(
            args: s.extra! as ChatArgs,
            // The people a landlord writes with are students.
            onViewStudent: (context, studentId) => context.push(LandlordRoutes.student(studentId)),
          ),
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/students/:id',
          builder: (_, s) => StudentProfileScreen(studentId: s.pathParameters['id']!),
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
            context.read<LandlordBookingsCubit>();
            context.read<LandlordPendingCubit>();
            return NotificationsScreen(
              // Requests is a tab, so it is switched to rather than opened on top.
              onOpenBookings: (context, notification) => context.go(
                LandlordRoutes.requests,
                extra: RequestsTarget(notification.bookingKind([
                  ...context.read<LandlordBookingsCubit>().state.items,
                  ...context.read<LandlordPendingCubit>().state.items,
                ])),
              ),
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

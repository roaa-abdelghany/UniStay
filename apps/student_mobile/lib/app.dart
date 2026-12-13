import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'router.dart';
import 'state/learning_cubit.dart';
import 'state/roommate_cubit.dart';
import 'state/student_state.dart';

/// The combined UniStay app: sign up as a Student or a Landlord, and after
/// signing in each account gets its own role's screens.
class StudentApp extends StatefulWidget {
  const StudentApp({super.key});

  @override
  State<StudentApp> createState() => _StudentAppState();
}

class _StudentAppState extends State<StudentApp> {
  final _services = UniStayServices.firebase();

  @override
  Widget build(BuildContext context) => UniStayAppRoot.multiRole(
        services: _services,
        title: 'UniStay',
        splash: SplashBrand.student,
        // The first entry also serves signed-out users (welcome, sign in, sign up).
        roleRouters: {
          UserRole.student: (session) => buildStudentRouter(session, combined: true),
          UserRole.landlord: (session) => buildLandlordRouter(session, combined: true),
        },
        // Providers are lazy, so each role's cubits start only when its screens use them.
        extraProviders: (session, s) => [
          // Above the home feed, which follows the university chosen in it.
          BlocProvider<SearchCubit>(create: (_) => SearchCubit(session: session, local: s.local)),
          BlocProvider<HomeFeedCubit>(
            create: (ctx) => HomeFeedCubit(
              session: session,
              properties: s.properties,
              search: ctx.read<SearchCubit>(),
              local: s.local,
              leftOut: (p) => ctx.read<BlockedCubit>().ids.contains(p.landlordId),
            ),
          ),
          BlocProvider<StudentBookingsCubit>(
            create: (_) => StudentBookingsCubit(session: session, bookings: s.bookings),
          ),
          BlocProvider<SearchResultsCubit>(
            create: (ctx) => SearchResultsCubit(search: ctx.read<SearchCubit>(), properties: s.properties),
          ),
          BlocProvider<RoommateCubit>(
            create: (ctx) => RoommateCubit(
              session: session,
              repository: s.home,
              notices: ctx.read<NotificationsCubit>().stream.map((list) => list.items),
            ),
          ),
          BlocProvider<CompareCubit>(create: (_) => CompareCubit(session: session, local: s.local)),
          BlocProvider<NotInterestedCubit>(
            create: (_) => NotInterestedCubit(session: session, local: s.local),
          ),
          BlocProvider<LearningCubit>(
            create: (ctx) => LearningCubit(
              session: session,
              local: s.local,
              properties: s.properties,
              feed: ctx.read<HomeFeedCubit>(),
            ),
          ),
          BlocProvider<LandlordPropertiesCubit>(
            create: (_) => LandlordPropertiesCubit(session: session, properties: s.properties),
          ),
          BlocProvider<LandlordBookingsCubit>(
            create: (_) => LandlordBookingsCubit(session: session, bookings: s.bookings),
          ),
          BlocProvider<LandlordPendingCubit>(
            create: (_) => LandlordPendingCubit(session: session, bookings: s.bookings),
          ),
          BlocProvider<LandlordAgendaCubit>(
            create: (_) => LandlordAgendaCubit(session: session, bookings: s.bookings),
          ),
        ],
      );
}

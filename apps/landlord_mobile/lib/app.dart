import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'router.dart';
import 'state/landlord_state.dart';

class LandlordApp extends StatefulWidget {
  const LandlordApp({super.key});

  @override
  State<LandlordApp> createState() => _LandlordAppState();
}

class _LandlordAppState extends State<LandlordApp> {
  final _services = UniStayServices.firebase();

  @override
  Widget build(BuildContext context) => UniStayAppRoot(
        services: _services,
        role: UserRole.landlord,
        title: 'UniStay Landlord',
        splash: SplashBrand.landlord,
        routerBuilder: buildLandlordRouter,
        extraProviders: (session, s) => [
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

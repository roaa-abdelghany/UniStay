import 'package:flutter_bloc/flutter_bloc.dart';

abstract class LandlordAuthEvent {
  const LandlordAuthEvent();
}

final class LandlordAuthInitialEvent extends LandlordAuthEvent {
  const LandlordAuthInitialEvent();
}

abstract class LandlordAuthState {
  const LandlordAuthState();
}

final class LandlordAuthInitialState extends LandlordAuthState {
  const LandlordAuthInitialState();
}

class LandlordAuthBloc extends Bloc<LandlordAuthEvent, LandlordAuthState> {
  LandlordAuthBloc() : super(const LandlordAuthInitialState()) {
    on<LandlordAuthEvent>((event, emit) {});
  }
}

import 'package:flutter_bloc/flutter_bloc.dart';

abstract class StudentAuthEvent {
  const StudentAuthEvent();
}

final class StudentAuthInitialEvent extends StudentAuthEvent {
  const StudentAuthInitialEvent();
}

abstract class StudentAuthState {
  const StudentAuthState();
}

final class StudentAuthInitialState extends StudentAuthState {
  const StudentAuthInitialState();
}

class StudentAuthBloc extends Bloc<StudentAuthEvent, StudentAuthState> {
  StudentAuthBloc() : super(const StudentAuthInitialState()) {
    on<StudentAuthEvent>((event, emit) {});
  }
}

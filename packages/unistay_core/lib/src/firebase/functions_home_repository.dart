import 'package:cloud_functions/cloud_functions.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks the `myHome`, `setHomeStatus`, `updateFridge`, `fridgeAlarm` and `choreBoard` Cloud Functions.
class FunctionsHomeRepository implements HomeRepository {
  FunctionsHomeRepository([FirebaseFunctions? functions]) : _injected = functions;
  final FirebaseFunctions? _injected;

  Future<Map> _call(String name, [Map<String, Object?>? data]) async {
    final functions = _injected ?? FirebaseFunctions.instance;
    final result = await functions
        .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 15)))
        .call<Object?>(data);
    return result.data! as Map;
  }

  @override
  Future<RoommateHome?> myHome() async {
    final home = (await _call('myHome'))['home'];
    return home is Map ? RoommateHome.fromMap(Map<String, dynamic>.from(home)) : null;
  }

  @override
  Future<void> setStatus(String status) async {
    await _call('setHomeStatus', {'status': status});
  }

  Future<List<FridgeItem>> _fridge(Map<String, Object?> change) async =>
      FridgeItem.listFrom((await _call('updateFridge', change))['fridge']);

  @override
  Future<List<FridgeItem>> addFridgeItem(String name, {required bool shared}) =>
      _fridge({'action': 'add', 'name': name, 'shared': shared});

  @override
  Future<List<FridgeItem>> shareFridgeItem(String id, {required bool shared}) =>
      _fridge({'action': 'share', 'id': id, 'shared': shared});

  @override
  Future<List<FridgeItem>> removeFridgeItem(String id) => _fridge({'action': 'remove', 'id': id});

  Future<FridgeAlarm?> _alarm(Map<String, Object?> step) async {
    try {
      return FridgeAlarm.fromAnswer((await _call('fridgeAlarm', step))['alarm']);
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'resource-exhausted') rethrow;
      throw const AppFailure('You raised an alarm a short while ago.', code: FailureCodes.rateLimited);
    }
  }

  @override
  Future<FridgeAlarm?> raiseAlarm(String item) => _alarm({'action': 'raise', 'item': item});

  @override
  Future<FridgeAlarm?> voteOnAlarm(String caseId, String suspectId) =>
      _alarm({'action': 'vote', 'caseId': caseId, 'suspectId': suspectId});

  @override
  Future<FridgeAlarm?> confessToAlarm(String caseId) => _alarm({'action': 'confess', 'caseId': caseId});

  @override
  Future<FridgeAlarm?> callOffAlarm(String caseId) => _alarm({'action': 'cancel', 'caseId': caseId});

  Future<ChoreBoard> _chores(Map<String, Object?> change) async =>
      ChoreBoard.fromAnswer((await _call('choreBoard', change))['chores']);

  @override
  Future<ChoreBoard> addChore(String name, {required int effort}) =>
      _chores({'action': 'add', 'name': name, 'effort': effort});

  @override
  Future<ChoreBoard> stepChore(String id, ChoreStep step) => _chores({'action': step.name, 'id': id});

  @override
  Future<ChoreBoard> voteOnChore(String id, {required bool ok}) => _chores({'action': 'vote', 'id': id, 'ok': ok});
}

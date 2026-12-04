/// Someone living at the same listing, as their roommates see them.
class Roommate {
  const Roommate({required this.id, required this.name, required this.status, this.me = false});

  final String id;

  /// The first name only.
  final String name;

  /// What they say they are doing: `home`, `studying`, `sleeping`, `cooking`, `cleaning` or `away`
  /// (functions/lib/household.js).
  final String status;
  final bool me;

  Roommate withStatus(String status) => Roommate(id: id, name: name, status: status, me: me);
}

/// Something a roommate says they put in the shared fridge.
class FridgeItem {
  const FridgeItem({
    required this.id,
    required this.name,
    required this.ownerId,
    this.shared = false,
    this.mine = false,
  });

  factory FridgeItem.fromMap(Map<String, dynamic> map) => FridgeItem(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        ownerId: map['ownerId'] as String? ?? '',
        shared: map['shared'] == true,
        mine: map['mine'] == true,
      );

  /// The items in the server's answer, the newest first.
  static List<FridgeItem> listFrom(Object? value) => [
        for (final item in (value is List ? value : const []).whereType<Map>())
          FridgeItem.fromMap(Map<String, dynamic>.from(item)),
      ];

  /// The most items one person keeps (functions/lib/household.js).
  static const mostOwn = 20;

  /// The longest name the app lets someone write.
  static const longestName = 40;

  final String id;
  final String name;
  final String ownerId;

  /// For everyone: any roommate may mark it used up. Otherwise it is its owner's alone.
  final bool shared;
  final bool mine;

  FridgeItem withShared(bool shared) =>
      FridgeItem(id: id, name: name, ownerId: ownerId, shared: shared, mine: mine);
}

/// How a closed fridge alarm ended; [open] while it has not.
enum AlarmOutcome { open, confessed, suspect, unsolved }

/// "Someone took my food": the alarm a roommate raised, and the game that follows
/// (functions/lib/alarm-case.js).
class FridgeAlarm {
  const FridgeAlarm({
    required this.id,
    required this.item,
    required this.reporterId,
    required this.players,
    this.mine = false,
    this.outcome = AlarmOutcome.open,
    this.culpritId = '',
    this.count = 0,
    this.voted = 0,
    this.answered = const [],
    this.iAnswered = false,
  });

  /// The case in the server's answer, or null when there is none.
  static FridgeAlarm? fromAnswer(Object? value) {
    if (value is! Map) return null;
    List<String> ids(Object? list) => [for (final id in (list is List ? list : const [])) if (id is String) id];
    return FridgeAlarm(
      id: value['id'] as String? ?? '',
      item: value['item'] as String? ?? '',
      reporterId: value['reporterId'] as String? ?? '',
      players: ids(value['players']),
      mine: value['mine'] == true,
      // A closed case whose end this version does not know is shown as unsolved.
      outcome: value['open'] == true
          ? AlarmOutcome.open
          : AlarmOutcome.values.asNameMap()[value['outcome']] ?? AlarmOutcome.unsolved,
      culpritId: value['culpritId'] as String? ?? '',
      count: (value['count'] as num?)?.toInt() ?? 0,
      voted: (value['voted'] as num?)?.toInt() ?? 0,
      answered: ids(value['answered']),
      iAnswered: value['iAnswered'] == true,
    );
  }

  final String id;
  final String item;
  final String reporterId;

  /// Who is part of the game, the reporter included.
  final List<String> players;

  /// Whether I raised it.
  final bool mine;
  final AlarmOutcome outcome;

  /// Who confessed or is suspected; empty for nobody.
  final String culpritId;

  /// How many named the suspect, out of [voted].
  final int count;
  final int voted;

  /// Who has answered so far, never what.
  final List<String> answered;
  final bool iAnswered;

  bool get open => outcome == AlarmOutcome.open;
}

/// Where a task of the board stands: waiting for someone, taken, or done and being checked.
enum ChoreStatus { open, taken, checking }

/// A task pinned on the home's board (functions/lib/chore-board.js).
class Chore {
  const Chore({
    required this.id,
    required this.name,
    this.effort = 1,
    this.points = 5,
    this.status = ChoreStatus.open,
    this.whoId = '',
    this.byMe = false,
    this.mine = false,
    this.myVote,
    this.yes = 0,
    this.no = 0,
    this.need = 1,
    this.refused = false,
  });

  factory Chore.fromMap(Map<String, dynamic> map) {
    int number(String key, int otherwise) => (map[key] as num?)?.toInt() ?? otherwise;
    return Chore(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      effort: number('effort', 1),
      points: number('points', 0),
      status: ChoreStatus.values.asNameMap()[map['status']] ?? ChoreStatus.open,
      whoId: map['whoId'] as String? ?? '',
      byMe: map['byMe'] == true,
      mine: map['mine'] == true,
      myVote: map['myVote'] is bool ? map['myVote'] as bool : null,
      yes: number('yes', 0),
      no: number('no', 0),
      need: number('need', 1),
      refused: map['refused'] == true,
    );
  }

  /// The points of each effort, 1 to 3 (the server decides; these are for choosing one).
  static const pointsOf = {1: 5, 2: 10, 3: 15};
  static const longestName = 40;

  final String id;
  final String name;
  final int effort;
  final int points;
  final ChoreStatus status;

  /// Who has taken it; empty while it is open.
  final String whoId;

  /// Whether I pinned it.
  final bool byMe;

  /// Whether I have taken it.
  final bool mine;

  /// What I said when checking it; null while I have not.
  final bool? myVote;

  /// The votes so far, and the yes votes that confirm it.
  final int yes;
  final int no;
  final int need;

  /// The others did not accept it the last time.
  final bool refused;

  /// Whether the board waits for my vote.
  bool get waitsForMe => status == ChoreStatus.checking && !mine && myVote == null;
}

/// The home's task board: its tasks, each roommate's points and what was lately finished.
class ChoreBoard {
  const ChoreBoard({this.tasks = const [], this.scores = const [], this.done = const []});

  factory ChoreBoard.fromAnswer(Object? value) {
    if (value is! Map) return const ChoreBoard();
    Iterable<Map<String, dynamic>> maps(Object? list) =>
        (list is List ? list : const []).whereType<Map>().map(Map<String, dynamic>.from);
    return ChoreBoard(
      tasks: [for (final t in maps(value['tasks'])) Chore.fromMap(t)],
      scores: [
        for (final s in maps(value['scores']))
          (id: s['id'] as String? ?? '', points: (s['points'] as num?)?.toInt() ?? 0),
      ],
      done: [
        for (final d in maps(value['done']))
          (name: d['name'] as String? ?? '', whoId: d['whoId'] as String? ?? '', points: (d['points'] as num?)?.toInt() ?? 0),
      ],
    );
  }

  /// The newest first.
  final List<Chore> tasks;

  /// The most points first.
  final List<({String id, int points})> scores;
  final List<({String name, String whoId, int points})> done;
}

/// A step on a task: [take] it, [drop] it, say it is [done] or [remove] it from the board.
enum ChoreStep { take, drop, done, remove }

/// The roommate home of the listing the student lives at.
class RoommateHome {
  const RoommateHome({
    required this.propertyId,
    required this.title,
    required this.members,
    this.fridge = const [],
    this.alarm,
    this.chores = const ChoreBoard(),
  });

  factory RoommateHome.fromMap(Map<String, dynamic> map) => RoommateHome(
        propertyId: map['propertyId'] as String? ?? '',
        title: map['title'] as String? ?? '',
        members: [
          for (final m in (map['members'] as List? ?? const []).whereType<Map>())
            Roommate(
              id: m['id'] as String? ?? '',
              name: m['name'] as String? ?? '',
              status: m['status'] as String? ?? 'home',
              me: m['me'] == true,
            ),
        ],
        fridge: FridgeItem.listFrom(map['fridge']),
        alarm: FridgeAlarm.fromAnswer(map['alarm']),
        chores: ChoreBoard.fromAnswer(map['chores']),
      );

  final String propertyId;
  final String title;
  final List<Roommate> members;

  /// The shared fridge, the newest first.
  final List<FridgeItem> fridge;

  /// The fridge alarm that is on, or whose result is still shown.
  final FridgeAlarm? alarm;

  /// The task board.
  final ChoreBoard chores;

  /// This home with my status changed.
  RoommateHome withMyStatus(String status) => RoommateHome(
        propertyId: propertyId,
        title: title,
        members: [for (final m in members) m.me ? m.withStatus(status) : m],
        fridge: fridge,
        alarm: alarm,
        chores: chores,
      );

  RoommateHome withFridge(List<FridgeItem> fridge) => RoommateHome(
      propertyId: propertyId, title: title, members: members, fridge: fridge, alarm: alarm, chores: chores);

  RoommateHome withAlarm(FridgeAlarm? alarm) => RoommateHome(
      propertyId: propertyId, title: title, members: members, fridge: fridge, alarm: alarm, chores: chores);

  RoommateHome withChores(ChoreBoard chores) => RoommateHome(
      propertyId: propertyId, title: title, members: members, fridge: fridge, alarm: alarm, chores: chores);
}

/// What a student asks of the server about the home they live in.
abstract class HomeRepository {
  /// The home of the signed-in student, or null while they have moved in nowhere.
  Future<RoommateHome?> myHome();

  Future<void> setStatus(String status);

  /// Each change to the fridge answers with the fridge as it is after it.
  Future<List<FridgeItem>> addFridgeItem(String name, {required bool shared});

  Future<List<FridgeItem>> shareFridgeItem(String id, {required bool shared});

  Future<List<FridgeItem>> removeFridgeItem(String id);

  /// Each step of the alarm answers with the case as it is after it. Raising throws an `AppFailure`
  /// coded `rateLimited` soon after one's last alarm.
  Future<FridgeAlarm?> raiseAlarm(String item);

  /// An empty [suspectId] says "I do not know".
  Future<FridgeAlarm?> voteOnAlarm(String caseId, String suspectId);

  Future<FridgeAlarm?> confessToAlarm(String caseId);

  Future<FridgeAlarm?> callOffAlarm(String caseId);

  /// Each change to the task board answers with the board as it is after it.
  Future<ChoreBoard> addChore(String name, {required int effort});

  Future<ChoreBoard> stepChore(String id, ChoreStep step);

  Future<ChoreBoard> voteOnChore(String id, {required bool ok});
}

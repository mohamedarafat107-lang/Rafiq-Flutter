/// نماذج ومنطق السبحة — بلا Flutter، حتى تُختبر وحدها
/// (انظر test/phase5_logic_test.dart).
///
/// المفاهيم:
/// - جلسة (session): ذكر واحد بعدّاد وهدف مستقلين محفوظين.
/// - سجل يومي: مجموع كل الضغطات في كل يوم بالتاريخ (yyyy-MM-dd)،
///   ومنه يُحسب مجموع اليوم والأسبوع (آخر 7 أيام شاملاً اليوم).

/// ذكر جاهز في السبحة.
class TasbeehDhikr {
  const TasbeehDhikr(this.id, this.text);

  final String id;
  final String text;
}

const List<TasbeehDhikr> presetDhikrs = [
  TasbeehDhikr('subhanallah', 'سبحان الله'),
  TasbeehDhikr('alhamdulillah', 'الحمد لله'),
  TasbeehDhikr('allahuakbar', 'الله أكبر'),
  TasbeehDhikr('la_ilaha_illallah', 'لا إله إلا الله'),
  TasbeehDhikr('astaghfirullah', 'أستغفر الله'),
  TasbeehDhikr('salawat', 'اللهم صلِّ وسلِّم على نبينا محمد ﷺ'),
];

/// الأهداف الجاهزة؛ الهدف المخصص أي عدد موجب يختاره المستخدم.
const List<int> presetGoals = [33, 100, 1000];

/// جلسة تسبيح واحدة: ذكر + عدّاد حالي + هدف + إجمالي عبر الزمن.
class TasbeehSession {
  const TasbeehSession({
    required this.id,
    required this.dhikrText,
    this.count = 0,
    this.goal = 33,
    this.totalCount = 0,
    this.completedRounds = 0,
  });

  final String id;
  final String dhikrText;

  /// العدّاد الحالي داخل الجولة (يُصفَّر يدوياً أو بعد إكمال الهدف
  /// إن اختار المستخدم البدء من جديد).
  final int count;

  /// الهدف الحالي (33/100/1000/مخصص).
  final int goal;

  /// إجمالي ما سُبّح بهذا الذكر عبر كل الجولات.
  final int totalCount;

  /// كم مرة أُكمل الهدف في هذه الجلسة.
  final int completedRounds;

  bool get goalReached => goal > 0 && count >= goal;

  double get progress =>
      goal <= 0 ? 0 : (count / goal).clamp(0.0, 1.0).toDouble();

  int get remaining => goal > count ? goal - count : 0;

  TasbeehSession copyWith({
    String? dhikrText,
    int? count,
    int? goal,
    int? totalCount,
    int? completedRounds,
  }) {
    return TasbeehSession(
      id: id,
      dhikrText: dhikrText ?? this.dhikrText,
      count: count ?? this.count,
      goal: goal ?? this.goal,
      totalCount: totalCount ?? this.totalCount,
      completedRounds: completedRounds ?? this.completedRounds,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dhikr': dhikrText,
        'count': count,
        'goal': goal,
        'total': totalCount,
        'rounds': completedRounds,
      };

  factory TasbeehSession.fromJson(Map<String, dynamic> json) {
    return TasbeehSession(
      id: json['id'] as String? ?? 'session',
      dhikrText: json['dhikr'] as String? ?? 'سبحان الله',
      count: (json['count'] as num?)?.toInt() ?? 0,
      goal: (json['goal'] as num?)?.toInt() ?? 33,
      totalCount: (json['total'] as num?)?.toInt() ?? 0,
      completedRounds: (json['rounds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// نتيجة ضغطة عدّ واحدة.
class IncrementResult {
  const IncrementResult(this.session, {required this.justReachedGoal});

  final TasbeehSession session;

  /// true فقط في الضغطة التي أكملت الهدف (للهتزاز/الصوت المميز).
  final bool justReachedGoal;
}

/// ضغطة واحدة: تزيد العدّاد والإجمالي، وتسجّل إكمال جولة عند بلوغ
/// الهدف بالضبط (لا تتكرر عند تجاوز الهدف).
IncrementResult incrementSession(TasbeehSession session) {
  final newCount = session.count + 1;
  final reached = session.goal > 0 && newCount == session.goal;
  return IncrementResult(
    session.copyWith(
      count: newCount,
      totalCount: session.totalCount + 1,
      completedRounds:
          reached ? session.completedRounds + 1 : session.completedRounds,
    ),
    justReachedGoal: reached,
  );
}

/// مفتاح تاريخ يومي ثابت yyyy-MM-dd (بالتوقيت المحلي للهاتف).
String dayKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// سجل يومي: خريطة تاريخ -> مجموع ضغطات اليوم.
typedef DailyLog = Map<String, int>;

DailyLog addToDailyLog(DailyLog log, DateTime when, {int by = 1}) {
  final key = dayKey(when);
  return {...log, key: (log[key] ?? 0) + by};
}

int todayTotal(DailyLog log, DateTime now) => log[dayKey(now)] ?? 0;

/// مجموع آخر 7 أيام شاملاً اليوم.
int last7DaysTotal(DailyLog log, DateTime now) {
  var sum = 0;
  for (var i = 0; i < 7; i++) {
    sum += log[dayKey(now.subtract(Duration(days: i)))] ?? 0;
  }
  return sum;
}

/// قائمة آخر 7 أيام (الأحدث أولاً) للعرض: (التاريخ، المجموع).
List<({DateTime date, int total})> last7Days(DailyLog log, DateTime now) {
  return [
    for (var i = 0; i < 7; i++)
      (
        date: DateTime(now.year, now.month, now.day - i),
        total: log[dayKey(now.subtract(Duration(days: i)))] ?? 0,
      ),
  ];
}

/// تقليم السجل حتى لا يكبر بلا حد: يحتفظ بآخر [keepDays] يوماً.
DailyLog pruneDailyLog(DailyLog log, DateTime now, {int keepDays = 90}) {
  final cutoff = dayKey(now.subtract(Duration(days: keepDays - 1)));
  return {
    for (final entry in log.entries)
      if (entry.key.compareTo(cutoff) >= 0) entry.key: entry.value,
  };
}

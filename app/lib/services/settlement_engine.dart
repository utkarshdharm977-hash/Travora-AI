import 'package:tripcraft_ai/models/trip_models.dart';

/// Computes the minimum number of UPI transfers needed to settle all group
/// expenses using a Greedy Minimum-Cashflow Graph algorithm.
class SettlementEngine {
  static Map<String, double> computeNetBalances({
    required List<String> members,
    required List<TripExpense> expenses,
  }) {
    final balances = <String, double>{for (final m in members) m: 0.0};

    for (final exp in expenses) {
      if (exp.splitAmong.isEmpty || exp.amount <= 0) continue;
      final share = exp.amount / exp.splitAmong.length;
      balances[exp.paidBy] = (balances[exp.paidBy] ?? 0.0) + exp.amount;
      for (final participant in exp.splitAmong) {
        balances[participant] = (balances[participant] ?? 0.0) - share;
      }
    }
    return balances;
  }

  static List<SettlementTransfer> calculateMinTransfers({
    required List<String> members,
    required List<TripExpense> expenses,
  }) {
    final balances = computeNetBalances(members: members, expenses: expenses);
    final creditors = <MapEntry<String, double>>[];
    final debtors = <MapEntry<String, double>>[];

    balances.forEach((person, net) {
      if (net > 0.5) {
        creditors.add(MapEntry(person, net));
      } else if (net < -0.5) {
        debtors.add(MapEntry(person, -net));
      }
    });

    creditors.sort((a, b) => b.value.compareTo(a.value));
    debtors.sort((a, b) => b.value.compareTo(a.value));

    final transfers = <SettlementTransfer>[];
    var i = 0;
    var j = 0;

    while (i < debtors.length && j < creditors.length) {
      final debtor = debtors[i];
      final creditor = creditors[j];
      final settled = debtor.value < creditor.value ? debtor.value : creditor.value;

      if (settled >= 1.0) {
        transfers.add(
          SettlementTransfer(
            from: debtor.key,
            to: creditor.key,
            amount: double.parse(settled.toStringAsFixed(0)),
          ),
        );
      }

      final remDebtor = debtor.value - settled;
      final remCreditor = creditor.value - settled;

      if (remDebtor < 0.5) {
        i++;
      } else {
        debtors[i] = MapEntry(debtor.key, remDebtor);
      }

      if (remCreditor < 0.5) {
        j++;
      } else {
        creditors[j] = MapEntry(creditor.key, remCreditor);
      }
    }

    return transfers;
  }

  /// Parses quick natural-language expense strings such as:
  /// "Dinner 1800 paid by Rohan except Aman" or "Petrol 1200 Aman"
  static TripExpense parseNaturalExpense({
    required String input,
    required List<String> members,
  }) {
    final trimmed = input.trim();
    final lower = trimmed.toLowerCase();
    final amountMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(trimmed);
    final amount = amountMatch != null ? double.tryParse(amountMatch.group(1)!) ?? 500.0 : 500.0;

    // Detect excluded members ("except Aman", "excluding Priya")
    final splitList = List<String>.from(members);
    final exceptMatch = RegExp(r'(?:except|excluding|without)\s+([a-zA-Z\s,]+)$', caseSensitive: false)
        .firstMatch(trimmed);
    if (exceptMatch != null) {
      final excludedSegment = exceptMatch.group(1)!.toLowerCase();
      splitList.removeWhere((m) => excludedSegment.contains(m.toLowerCase()));
      if (splitList.isEmpty) {
        splitList.addAll(members);
      }
    }

    // Detect payer ("paid by Rohan" or first mentioned member before "except")
    String payer = members.isNotEmpty ? members.first : 'Utkarsh';
    final paidByMatch = RegExp(r'paid\s+by\s+(\w+)', caseSensitive: false).firstMatch(trimmed);
    if (paidByMatch != null) {
      final candidate = paidByMatch.group(1)!.toLowerCase();
      for (final m in members) {
        if (m.toLowerCase() == candidate) {
          payer = m;
          break;
        }
      }
    } else {
      final headPart = exceptMatch != null
          ? lower.substring(0, exceptMatch.start)
          : lower;
      for (final m in members) {
        if (headPart.contains(m.toLowerCase())) {
          payer = m;
          break;
        }
      }
    }

    String category = 'General';
    if (lower.contains('dinner') || lower.contains('lunch') || lower.contains('food') || lower.contains('cafe')) {
      category = 'Food';
    } else if (lower.contains('petrol') || lower.contains('cab') || lower.contains('taxi') || lower.contains('scooter')) {
      category = 'Transport';
    } else if (lower.contains('hotel') || lower.contains('stay') || lower.contains('room')) {
      category = 'Stay';
    } else if (lower.contains('ticket') || lower.contains('sport') || lower.contains('entry')) {
      category = 'Activity';
    }

    final cleanTitle = trimmed
        .replaceAll(RegExp(r'(?:except|excluding|without)\s+[a-zA-Z\s,]+$', caseSensitive: false), '')
        .replaceAll(RegExp(r'paid\s+by\s+\w+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\d+(?:\.\d+)?'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return TripExpense(
      id: 'EXP-${DateTime.now().millisecondsSinceEpoch}',
      title: cleanTitle.isEmpty ? '$category Expense' : cleanTitle,
      paidBy: payer,
      amount: amount,
      splitAmong: splitList,
      category: category,
      timestampLabel: 'Just now',
    );
  }
}

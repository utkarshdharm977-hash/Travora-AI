import 'package:tripcraft_ai/models/trip_models.dart';

class MemberSpendStat {
  const MemberSpendStat({
    required this.name,
    required this.paidTotal,
    required this.shareTotal,
    required this.netBalance,
    required this.expenseCount,
    this.poolDeposited = 0.0,
    this.directPaid = 0.0,
  });

  final String name;
  final double paidTotal;
  final double shareTotal;
  final double netBalance;
  final int expenseCount;
  final double poolDeposited;
  final double directPaid;
}

class PoolSummary {
  const PoolSummary({
    required this.treasurer,
    required this.totalCollected,
    required this.totalSpentFromPool,
    required this.cashRemaining,
    required this.depositsByMember,
  });

  final String treasurer;
  final double totalCollected;
  final double totalSpentFromPool;
  final double cashRemaining;
  final Map<String, double> depositsByMember;
}

class PlaceSpendStat {
  const PlaceSpendStat({
    required this.place,
    required this.totalAmount,
    required this.expenseCount,
    required this.topCategory,
  });

  final String place;
  final double totalAmount;
  final int expenseCount;
  final String topCategory;
}

/// Computes the minimum number of UPI transfers needed to settle all group
/// expenses using a Greedy Minimum-Cashflow Graph algorithm.
class SettlementEngine {
  static String resolvePoolTreasurer(List<String> members) {
    return members.isNotEmpty ? members.first : 'Utkarsh';
  }

  static Map<String, double> computeNetBalances({
    required List<String> members,
    required List<TripExpense> expenses,
    String? poolTreasurer,
  }) {
    final balances = <String, double>{for (final m in members) m: 0.0};
    final treasurer = poolTreasurer ?? resolvePoolTreasurer(members);

    for (final exp in expenses) {
      if (exp.amount <= 0) continue;

      if (exp.isPoolDeposit) {
        // Contributor gets credit; treasurer holds the pooled cash on group's behalf.
        balances[exp.paidBy] = (balances[exp.paidBy] ?? 0.0) + exp.amount;
        balances[treasurer] = (balances[treasurer] ?? 0.0) - exp.amount;
        continue;
      }

      final fundingAccount = exp.paidFromPool ? treasurer : exp.paidBy;

      if (exp.customShares != null && exp.customShares!.isNotEmpty) {
        balances[fundingAccount] = (balances[fundingAccount] ?? 0.0) + exp.amount;
        exp.customShares!.forEach((participant, shareAmt) {
          balances[participant] = (balances[participant] ?? 0.0) - shareAmt;
        });
        continue;
      }
      if (exp.splitAmong.isEmpty) continue;
      final share = exp.amount / exp.splitAmong.length;
      balances[fundingAccount] = (balances[fundingAccount] ?? 0.0) + exp.amount;
      for (final participant in exp.splitAmong) {
        balances[participant] = (balances[participant] ?? 0.0) - share;
      }
    }
    return balances;
  }

  static PoolSummary computePoolSummary({
    required List<String> members,
    required List<TripExpense> expenses,
    String? poolTreasurer,
  }) {
    final treasurer = poolTreasurer ?? resolvePoolTreasurer(members);
    final deposits = <String, double>{for (final m in members) m: 0.0};
    double totalCollected = 0.0;
    double totalSpent = 0.0;

    for (final exp in expenses) {
      if (exp.amount <= 0) continue;
      if (exp.isPoolDeposit) {
        deposits[exp.paidBy] = (deposits[exp.paidBy] ?? 0.0) + exp.amount;
        totalCollected += exp.amount;
      } else if (exp.paidFromPool && !exp.isSettlement) {
        totalSpent += exp.amount;
      }
    }

    return PoolSummary(
      treasurer: treasurer,
      totalCollected: totalCollected,
      totalSpentFromPool: totalSpent,
      cashRemaining: totalCollected - totalSpent,
      depositsByMember: deposits,
    );
  }

  static List<MemberSpendStat> computeMemberStats({
    required List<String> members,
    required List<TripExpense> expenses,
    String? poolTreasurer,
  }) {
    final directPaid = <String, double>{for (final m in members) m: 0.0};
    final poolDeposits = <String, double>{for (final m in members) m: 0.0};
    final share = <String, double>{for (final m in members) m: 0.0};
    final counts = <String, int>{for (final m in members) m: 0};

    for (final exp in expenses) {
      if (exp.amount <= 0) continue;
      if (exp.isPoolDeposit) {
        poolDeposits[exp.paidBy] = (poolDeposits[exp.paidBy] ?? 0.0) + exp.amount;
        continue;
      }
      if (!exp.isSettlement) {
        if (!exp.paidFromPool) {
          directPaid[exp.paidBy] = (directPaid[exp.paidBy] ?? 0.0) + exp.amount;
          counts[exp.paidBy] = (counts[exp.paidBy] ?? 0) + 1;
        }
        if (exp.customShares != null && exp.customShares!.isNotEmpty) {
          exp.customShares!.forEach((p, s) {
            share[p] = (share[p] ?? 0.0) + s;
          });
        } else if (exp.splitAmong.isNotEmpty) {
          final each = exp.amount / exp.splitAmong.length;
          for (final p in exp.splitAmong) {
            share[p] = (share[p] ?? 0.0) + each;
          }
        }
      }
    }

    final net = computeNetBalances(
      members: members,
      expenses: expenses,
      poolTreasurer: poolTreasurer,
    );
    final allNames = <String>{...members, ...net.keys};
    return allNames
        .map(
          (m) {
            final dep = poolDeposits[m] ?? 0.0;
            final dir = directPaid[m] ?? 0.0;
            return MemberSpendStat(
              name: m,
              paidTotal: dep + dir,
              poolDeposited: dep,
              directPaid: dir,
              shareTotal: share[m] ?? 0.0,
              netBalance: net[m] ?? 0.0,
              expenseCount: counts[m] ?? 0,
            );
          },
        )
        .toList();
  }

  static Map<String, double> computeCategoryTotals(List<TripExpense> expenses) {
    final totals = <String, double>{};
    for (final exp in expenses) {
      if (exp.isSettlement || exp.isPoolDeposit || exp.amount <= 0) continue;
      totals[exp.category] = (totals[exp.category] ?? 0.0) + exp.amount;
    }
    return totals;
  }

  static List<PlaceSpendStat> computePlaceStats(List<TripExpense> expenses) {
    final totals = <String, double>{};
    final counts = <String, int>{};
    final catTotals = <String, Map<String, double>>{};

    for (final exp in expenses) {
      if (exp.isSettlement || exp.isPoolDeposit || exp.amount <= 0) continue;
      final placeName = exp.place.trim().isNotEmpty
          ? exp.place.trim()
          : '${exp.category} · ${exp.title}';
      totals[placeName] = (totals[placeName] ?? 0.0) + exp.amount;
      counts[placeName] = (counts[placeName] ?? 0) + 1;
      final perCat = catTotals.putIfAbsent(placeName, () => <String, double>{});
      perCat[exp.category] = (perCat[exp.category] ?? 0.0) + exp.amount;
    }

    final result = totals.entries.map((entry) {
      final cats = catTotals[entry.key] ?? const {};
      String topCat = 'General';
      double best = -1;
      cats.forEach((c, amt) {
        if (amt > best) {
          best = amt;
          topCat = c;
        }
      });
      return PlaceSpendStat(
        place: entry.key,
        totalAmount: entry.value,
        expenseCount: counts[entry.key] ?? 1,
        topCategory: topCat,
      );
    }).toList()
      ..sort((a, b) => b.totalAmount.compareTo(a.totalAmount));
    return result;
  }

  static int countNaivePairwiseEdges(List<TripExpense> expenses) {
    final edges = <String>{};
    for (final exp in expenses) {
      if (exp.isSettlement || exp.isPoolDeposit || exp.amount <= 0) continue;
      final participants = exp.customShares?.keys.toList() ?? exp.splitAmong;
      for (final p in participants) {
        if (p != exp.paidBy) {
          edges.add('$p->${exp.paidBy}');
        }
      }
    }
    return edges.length;
  }

  static List<SettlementTransfer> calculateMinTransfers({
    required List<String> members,
    required List<TripExpense> expenses,
    String? poolTreasurer,
  }) {
    final balances = computeNetBalances(
      members: members,
      expenses: expenses,
      poolTreasurer: poolTreasurer,
    );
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

  static TripExpense createPoolDepositExpense({
    required String member,
    required double amount,
    String note = '',
  }) {
    return TripExpense(
      id: 'POOL-${DateTime.now().millisecondsSinceEpoch}-${member.hashCode.abs() % 1000}',
      title: 'Trip Kitty Deposit: $member',
      paidBy: member,
      amount: amount,
      splitAmong: [member],
      category: 'Kitty',
      timestampLabel: 'Pool Deposit',
      isPoolDeposit: true,
      place: 'Group Kitty',
      receiptNote: note.isEmpty ? 'Deposited to shared trip pool' : note,
      verifiedBy: [member],
    );
  }

  static TripExpense createSettlementExpense(SettlementTransfer transfer) {
    return TripExpense(
      id: 'SETTLE-${DateTime.now().millisecondsSinceEpoch}',
      title: 'UPI Settled: ${transfer.from} → ${transfer.to}',
      paidBy: transfer.from,
      amount: transfer.amount,
      splitAmong: [transfer.to],
      category: 'Settlement',
      timestampLabel: 'Settled just now',
      isSettlement: true,
    );
  }

  static String buildWhatsAppSettlementMessage({
    required String destination,
    required List<TripExpense> expenses,
    required List<SettlementTransfer> transfers,
    List<String> members = const [],
  }) {
    final total = expenses
        .where((e) => !e.isSettlement && !e.isPoolDeposit)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final pool = members.isNotEmpty
        ? computePoolSummary(members: members, expenses: expenses)
        : null;
    final poolLine = (pool != null && pool.totalCollected > 0)
        ? '\nKitty Collected: ₹${pool.totalCollected.toStringAsFixed(0)} · Cash Left: ₹${pool.cashRemaining.toStringAsFixed(0)}'
        : '';
    final header = '💸 *Travora AI · Split Summary ($destination)*\nTotal Group Spend: ₹${total.toStringAsFixed(0)}$poolLine';
    if (transfers.isEmpty) {
      return '$header\n\n✅ All balances are settled up! Zero pending transfers.';
    }
    final lines = transfers
        .map((t) => '• *${t.from}* → *${t.to}*: ₹${t.amount.toStringAsFixed(0)} (${t.defaultVpa})')
        .join('\n');
    return '$header\n\n*Minimum-Cashflow Transfers (${transfers.length}):*\n$lines\n\nTap UPI Pay in Travora AI to settle instantly.';
  }

  /// Parses quick natural-language expense strings such as:
  /// "Dinner 1800 at Baga Shack paid by Rohan except Aman"
  /// "Petrol 1200 from kitty"
  /// "Aman deposited 3000"
  static TripExpense parseNaturalExpense({
    required String input,
    required List<String> members,
    bool forcePaidFromPool = false,
  }) {
    final trimmed = input.trim();
    final normalizedForAmount = trimmed.replaceAllMapped(
      RegExp(r'(\d),(\d{3})'),
      (m) => '${m.group(1)}${m.group(2)}',
    );
    final lower = normalizedForAmount.toLowerCase();
    final amountMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(normalizedForAmount);
    final amount = amountMatch != null
        ? (double.tryParse(amountMatch.group(1)!) ?? 500.0)
        : 500.0;

    final isDeposit = RegExp(r'\b(deposit|deposited|jama|pool deposit|kitty deposit)\b').hasMatch(lower);
    final isFromKitty = forcePaidFromPool ||
        (!isDeposit && RegExp(r'\b(from kitty|from pool|kitty se|pool se|common fund)\b').hasMatch(lower));

    // Extract optional "@ Place" or "at Place"
    String place = '';
    final placeMatch = RegExp(
      r'(?:@|at)\s+([a-zA-Z0-9\s]{2,28}?)(?=\s+(?:paid\s+by|from\s+kitty|from\s+pool|except|excluding|without|split|only|$))',
      caseSensitive: false,
    ).firstMatch(normalizedForAmount);
    if (placeMatch != null) {
      place = placeMatch.group(1)!.trim();
    }

    // 1. Detect excluded members ("except Aman", "excluding Priya")
    final splitList = List<String>.from(members);
    final exceptMatch = RegExp(
      r'(?:except|excluding|without)\s+([a-zA-Z\s,&]+)$',
      caseSensitive: false,
    ).firstMatch(normalizedForAmount);

    // 2. Detect explicit inclusion ("split between Aman and Priya", "only Rohan, Priya")
    final splitOnlyMatch = RegExp(
      r'(?:split\s+(?:between|among|with)|only)\s+([a-zA-Z\s,&]+)$',
      caseSensitive: false,
    ).firstMatch(normalizedForAmount);

    if (exceptMatch != null) {
      final excludedSegment = exceptMatch.group(1)!.toLowerCase();
      splitList.removeWhere((m) => excludedSegment.contains(m.toLowerCase()));
      if (splitList.isEmpty) splitList.addAll(members);
    } else if (splitOnlyMatch != null) {
      final includedSegment = splitOnlyMatch.group(1)!.toLowerCase();
      final matched = members
          .where((m) => includedSegment.contains(m.toLowerCase()))
          .toList();
      if (matched.isNotEmpty) {
        splitList
          ..clear()
          ..addAll(matched);
      }
    }

    // 3. Detect payer ("paid by Rohan", "Rohan paid 1200", or first mentioned member)
    String payer = members.isNotEmpty ? members.first : 'Utkarsh';
    final paidByMatch = RegExp(r'paid\s+by\s+(\w+)', caseSensitive: false)
        .firstMatch(normalizedForAmount);
    final leadingPaidMatch = RegExp(r'(\w+)\s+(?:paid|deposited|jama)\b', caseSensitive: false)
        .firstMatch(normalizedForAmount);

    if (paidByMatch != null) {
      final candidate = paidByMatch.group(1)!.toLowerCase();
      for (final m in members) {
        if (m.toLowerCase() == candidate) {
          payer = m;
          break;
        }
      }
    } else if (leadingPaidMatch != null) {
      final candidate = leadingPaidMatch.group(1)!.toLowerCase();
      for (final m in members) {
        if (m.toLowerCase() == candidate) {
          payer = m;
          break;
        }
      }
    } else {
      final cutoff = exceptMatch?.start ?? splitOnlyMatch?.start ?? lower.length;
      final headPart = lower.substring(0, cutoff);
      for (final m in members) {
        if (headPart.contains(m.toLowerCase())) {
          payer = m;
          break;
        }
      }
    }

    if (isDeposit) {
      return createPoolDepositExpense(member: payer, amount: amount);
    }

    if (splitList.isEmpty) splitList.addAll(members);

    String category = 'General';
    if (RegExp(r'\b(dinner|lunch|breakfast|food|cafe|coffee|chai|maggi|snacks|drinks|thali|pizza|meal)\b')
        .hasMatch(lower)) {
      category = 'Food';
    } else if (RegExp(r'\b(petrol|fuel|diesel|cab|taxi|uber|ola|auto|scooter|bike|bus|train|flight|toll|parking)\b')
        .hasMatch(lower)) {
      category = 'Transport';
    } else if (RegExp(r'\b(hotel|stay|room|villa|hostel|resort|airbnb|camp)\b')
        .hasMatch(lower)) {
      category = 'Stay';
    } else if (RegExp(r'\b(ticket|sport|entry|rafting|cruise|safari|pass|museum|temple|show|permit)\b')
        .hasMatch(lower)) {
      category = 'Activity';
    } else if (RegExp(r'\b(shop|souvenir|market|clothes|gear)\b')
        .hasMatch(lower)) {
      category = 'Shopping';
    }

    var cleanTitle = normalizedForAmount
        .replaceAll(RegExp(r'(?:except|excluding|without)\s+[a-zA-Z\s,&]+$', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:split\s+(?:between|among|with)|only)\s+[a-zA-Z\s,&]+$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(?:from kitty|from pool|kitty se|pool se|common fund)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'paid\s+by\s+\w+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b\w+\s+paid\s*(?:for)?\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:₹|rs\.?|inr)\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\d+(?:\.\d+)?'), '')
        .replaceAll(RegExp(r'^\s*(?:for|on|at)\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    for (final m in members) {
      if (cleanTitle.toLowerCase() == m.toLowerCase()) {
        cleanTitle = '';
      }
    }

    return TripExpense(
      id: 'EXP-${DateTime.now().millisecondsSinceEpoch}',
      title: cleanTitle.isEmpty ? '$category Expense' : cleanTitle,
      paidBy: payer,
      amount: amount,
      splitAmong: splitList,
      category: category,
      timestampLabel: isFromKitty ? 'Paid from Kitty' : 'Just now',
      place: place,
      paidFromPool: isFromKitty,
      verifiedBy: [payer],
    );
  }

  static String buildZeroDisputeAuditReport({
    required String destination,
    required List<String> members,
    required List<TripExpense> expenses,
    required List<SettlementTransfer> transfers,
    String? poolTreasurer,
  }) {
    final stats = computeMemberStats(
      members: members,
      expenses: expenses,
      poolTreasurer: poolTreasurer,
    );
    final pool = computePoolSummary(
      members: members,
      expenses: expenses,
      poolTreasurer: poolTreasurer,
    );
    final places = computePlaceStats(expenses);
    final totalSpend = expenses
        .where((e) => !e.isSettlement && !e.isPoolDeposit)
        .fold<double>(0, (sum, e) => sum + e.amount);

    final buf = StringBuffer();
    buf.writeln('🧾 *TRAVORA ZERO-DISPUTE TRIP HISAAB ($destination)*');
    buf.writeln('Total Trip Spend: ₹${totalSpend.toStringAsFixed(0)}');
    if (pool.totalCollected > 0) {
      buf.writeln(
        'Trip Kitty (Held by ${pool.treasurer}): Collected ₹${pool.totalCollected.toStringAsFixed(0)} · Spent ₹${pool.totalSpentFromPool.toStringAsFixed(0)} · Cash Left ₹${pool.cashRemaining.toStringAsFixed(0)}',
      );
    }

    buf.writeln('\n*1. Kisne Kitna Jama / Pay Kiya vs Share:*');
    for (final s in stats) {
      final netTag = s.netBalance >= 1
          ? 'Gets back +₹${s.netBalance.toStringAsFixed(0)}'
          : (s.netBalance <= -1
              ? 'Owes -₹${(-s.netBalance).toStringAsFixed(0)}'
              : 'Settled ✅');
      buf.writeln(
        '• ${s.name}: Kitty ₹${s.poolDeposited.toStringAsFixed(0)} + Direct ₹${s.directPaid.toStringAsFixed(0)} | Fair Share ₹${s.shareTotal.toStringAsFixed(0)} → *$netTag*',
      );
    }

    if (places.isNotEmpty) {
      buf.writeln('\n*2. Kahan Par Kitna Kharch Hua (Place-Wise):*');
      for (final p in places.take(10)) {
        buf.writeln(
          '• ${p.place} (${p.topCategory}, ${p.expenseCount} bill${p.expenseCount > 1 ? 's' : ''}): ₹${p.totalAmount.toStringAsFixed(0)}',
        );
      }
    }

    buf.writeln('\n*3. Final Minimum-Cashflow Settlement:*');
    if (transfers.isEmpty) {
      buf.writeln('✅ Zero pending transfers — sab hisaab barabar hai!');
    } else {
      for (final t in transfers) {
        buf.writeln('• *${t.from}* → *${t.to}*: ₹${t.amount.toStringAsFixed(0)} (${t.defaultVpa})');
      }
    }
    return buf.toString();
  }

  static String buildMemberPaymentReminder({
    required String destination,
    required SettlementTransfer transfer,
    String? customVpa,
  }) {
    final vpa = (customVpa != null && customVpa.contains('@'))
        ? customVpa.trim()
        : transfer.defaultVpa;
    final upiLink = transfer.upiDeepLinkWithVpa(vpa);
    return 'Hey ${transfer.from}! 👋 Quick reminder for our *$destination* trip split:\n'
        '• Amount due to *${transfer.to}*: *₹${transfer.amount.toStringAsFixed(0)}*\n'
        '• UPI ID: `$vpa`\n'
        '• Direct UPI link: $upiLink';
  }

  static String buildLedgerCsv({
    required String destination,
    required List<TripExpense> expenses,
    required List<SettlementTransfer> transfers,
  }) {
    final buf = StringBuffer();
    buf.writeln('Trip,Title,Place,Category,Funding,Paid By,Amount (INR),Split Among,Verified By,Proof Note,Timestamp');
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    for (final e in expenses) {
      final funding = e.isPoolDeposit
          ? 'Pool Deposit'
          : (e.paidFromPool ? 'Common Kitty' : (e.isSettlement ? 'UPI Settlement' : 'Direct Pay'));
      buf.writeln([
        esc(destination),
        esc(e.title),
        esc(e.place.isEmpty ? e.category : e.place),
        esc(e.category),
        esc(funding),
        esc(e.paidBy),
        e.amount.toStringAsFixed(0),
        esc(e.splitAmong.join(' | ')),
        esc(e.verifiedBy.join(' | ')),
        esc(e.receiptNote),
        esc(e.timestampLabel),
      ].join(','));
    }
    if (transfers.isNotEmpty) {
      buf.writeln();
      buf.writeln('Pending Settlement From,To,Amount (INR),UPI VPA');
      for (final t in transfers) {
        buf.writeln([
          esc(t.from),
          esc(t.to),
          t.amount.toStringAsFixed(0),
          esc(t.defaultVpa),
        ].join(','));
      }
    }
    return buf.toString();
  }
}

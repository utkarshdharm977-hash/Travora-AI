import type { SettlementSummary, SettlementTransfer, TripExpense } from '../types.ts';

export function buildUpiDeepLink(recipientName: string, amount: number): string {
  const slug = recipientName.trim().toLowerCase().replace(/[^a-z0-9]/g, '') || 'traveler';
  const encodedName = encodeURIComponent(recipientName.trim());
  const roundedAmount = Math.round(amount);
  return `upi://pay?pa=${slug}@okaxis&pn=${encodedName}&am=${roundedAmount}&cu=INR&tn=Travora%20Settlement`;
}

export function computeNetBalances(
  members: string[],
  expenses: Pick<TripExpense, 'paid_by' | 'amount' | 'split_among' | 'custom_shares'>[],
): Record<string, number> {
  const balances: Record<string, number> = {};
  for (const member of members) {
    balances[member] = 0;
  }

  for (const exp of expenses) {
    if (exp.amount <= 0) continue;
    if (exp.custom_shares && Object.keys(exp.custom_shares).length > 0) {
      balances[exp.paid_by] = (balances[exp.paid_by] ?? 0) + exp.amount;
      for (const [participant, shareAmt] of Object.entries(exp.custom_shares)) {
        balances[participant] = (balances[participant] ?? 0) - Number(shareAmt);
      }
      continue;
    }
    if (!exp.split_among.length) continue;
    const share = exp.amount / exp.split_among.length;
    balances[exp.paid_by] = (balances[exp.paid_by] ?? 0) + exp.amount;
    for (const participant of exp.split_among) {
      balances[participant] = (balances[participant] ?? 0) - share;
    }
  }

  for (const key of Object.keys(balances)) {
    balances[key] = Number(balances[key].toFixed(2));
  }
  return balances;
}

/**
 * Greedy Minimum-Cashflow Graph Algorithm:
 * Matches the largest net debtor with the largest net creditor at each step
 * to settle all group expenses in at most N-1 UPI transfers.
 */
export function calculateMinSettlement(
  tripId: string,
  members: string[],
  expenses: Pick<TripExpense, 'paid_by' | 'amount' | 'split_among' | 'custom_shares' | 'is_settlement'>[],
): SettlementSummary {
  const balances = computeNetBalances(members, expenses);
  const creditors: Array<{ person: string; amount: number }> = [];
  const debtors: Array<{ person: string; amount: number }> = [];

  for (const [person, net] of Object.entries(balances)) {
    if (net > 0.5) {
      creditors.push({ person, amount: net });
    } else if (net < -0.5) {
      debtors.push({ person, amount: -net });
    }
  }

  creditors.sort((a, b) => b.amount - a.amount);
  debtors.sort((a, b) => b.amount - a.amount);

  const transfers: SettlementTransfer[] = [];
  let i = 0;
  let j = 0;

  while (i < debtors.length && j < creditors.length) {
    const debtor = debtors[i];
    const creditor = creditors[j];
    const settled = Math.min(debtor.amount, creditor.amount);

    if (settled >= 1) {
      const rounded = Math.round(settled);
      transfers.push({
        from: debtor.person,
        to: creditor.person,
        amount: rounded,
        upi_deep_link: buildUpiDeepLink(creditor.person, rounded),
      });
    }

    debtor.amount -= settled;
    creditor.amount -= settled;

    if (debtor.amount < 0.5) i++;
    if (creditor.amount < 0.5) j++;
  }

  const total_spent = Number(
    expenses
      .reduce((sum, exp) => sum + (!exp.is_settlement && exp.amount > 0 ? exp.amount : 0), 0)
      .toFixed(2),
  );

  return {
    trip_id: tripId,
    total_spent,
    balances,
    transfers,
  };
}

export interface ParsedNaturalExpense {
  title: string;
  paid_by: string;
  amount: number;
  split_among: string[];
  category: string;
}

/**
 * Parses natural-language group expenses such as:
 * "Dinner 1800 paid by Rohan except Aman" or "Petrol 1200 Aman"
 */
export function parseNaturalExpense(input: string, members: string[]): ParsedNaturalExpense {
  const trimmed = input.trim();
  const lower = trimmed.toLowerCase();

  const amountMatch = trimmed.match(/(\d+(?:\.\d+)?)/);
  const amount = amountMatch ? Number.parseFloat(amountMatch[1]) : 500;

  const splitAmong = [...members];
  const exceptMatch = trimmed.match(/(?:except|excluding|without)\s+([a-zA-Z\s,]+)$/i);
  if (exceptMatch) {
    const excludedSegment = exceptMatch[1].toLowerCase();
    const filtered = splitAmong.filter((m) => !excludedSegment.includes(m.toLowerCase()));
    if (filtered.length > 0) {
      splitAmong.splice(0, splitAmong.length, ...filtered);
    }
  }

  let paidBy = members[0] ?? 'Utkarsh';
  const paidByMatch = trimmed.match(/paid\s+by\s+(\w+)/i);
  if (paidByMatch) {
    const candidate = paidByMatch[1].toLowerCase();
    const found = members.find((m) => m.toLowerCase() === candidate);
    if (found) paidBy = found;
  } else {
    const headPart = exceptMatch ? lower.slice(0, exceptMatch.index) : lower;
    const found = members.find((m) => headPart.includes(m.toLowerCase()));
    if (found) paidBy = found;
  }

  let title = trimmed
    .replace(/\d+(?:\.\d+)?/g, '')
    .replace(/paid\s+by\s+\w+/gi, '')
    .replace(/(?:except|excluding|without)\s+[a-zA-Z\s,]+$/gi, '')
    .replace(/\s+/g, ' ')
    .trim();

  if (title) {
    for (const member of members) {
      title = title.replace(new RegExp(`\\b${member}\\b`, 'gi'), '').trim();
    }
  }
  title = title.replace(/\s+/g, ' ').trim() || 'Group Expense';
  title = title.charAt(0).toUpperCase() + title.slice(1);

  let category = 'Misc';
  if (/dinner|lunch|breakfast|cafe|food|tea|snacks/i.test(lower)) category = 'Food';
  else if (/cab|taxi|petrol|fuel|scooter|auto|bus|train|flight/i.test(lower)) category = 'Transport';
  else if (/hotel|hostel|stay|room|villa/i.test(lower)) category = 'Stay';
  else if (/ticket|entry|boat|rafting|parasail/i.test(lower)) category = 'Activity';

  return {
    title,
    paid_by: paidBy,
    amount: Number.isFinite(amount) && amount > 0 ? amount : 500,
    split_among: splitAmong.length > 0 ? splitAmong : [paidBy],
    category,
  };
}

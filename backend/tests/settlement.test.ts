import assert from 'node:assert/strict';
import test from 'node:test';
import {
  buildUpiDeepLink,
  calculateMinSettlement,
  computeNetBalances,
  parseNaturalExpense,
} from '../src/services/settlementService.ts';

test('calculateMinSettlement minimizes transfers across a 4-person group', () => {
  const members = ['Utkarsh', 'Rohan', 'Aman', 'Priya'];
  const expenses = [
    { paid_by: 'Utkarsh', amount: 6400, split_among: members },
    { paid_by: 'Rohan', amount: 2400, split_among: members },
    { paid_by: 'Priya', amount: 1800, split_among: ['Utkarsh', 'Rohan', 'Priya'] },
  ];

  const summary = calculateMinSettlement('TRIP-GOA-2026', members, expenses);
  assert.equal(summary.total_spent, 10600);
  // Utkarsh paid 6400, owes 1600+600+600=2800 => +3600
  // Rohan paid 2400, owes 2800 => -400
  // Aman paid 0, owes 1600+600=2200 => -2200
  // Priya paid 1800, owes 2800 => -1000
  assert.equal(summary.balances.Utkarsh, 3600);
  assert.equal(summary.balances.Rohan, -400);
  assert.equal(summary.balances.Aman, -2200);
  assert.equal(summary.balances.Priya, -1000);

  assert.equal(summary.transfers.length, 3);
  const totalTransferred = summary.transfers.reduce((sum, t) => sum + t.amount, 0);
  assert.equal(totalTransferred, 3600);
  assert.ok(summary.transfers.every((t) => t.to === 'Utkarsh'));
  assert.ok(summary.transfers[0].upi_deep_link.startsWith('upi://pay?pa=utkarsh@okaxis'));
});

test('calculateMinSettlement returns empty transfers when expenses are balanced', () => {
  const members = ['Utkarsh', 'Rohan'];
  const expenses = [
    { paid_by: 'Utkarsh', amount: 1000, split_among: members },
    { paid_by: 'Rohan', amount: 1000, split_among: members },
  ];

  const balances = computeNetBalances(members, expenses);
  assert.deepEqual(balances, { Utkarsh: 0, Rohan: 0 });
  const summary = calculateMinSettlement('TRIP-BAL', members, expenses);
  assert.equal(summary.transfers.length, 0);
});

test('parseNaturalExpense handles "paid by" and "except" exclusions', () => {
  const members = ['Utkarsh', 'Rohan', 'Aman', 'Priya'];
  const parsed = parseNaturalExpense('Dinner 1800 paid by Rohan except Aman', members);

  assert.equal(parsed.amount, 1800);
  assert.equal(parsed.paid_by, 'Rohan');
  assert.equal(parsed.category, 'Food');
  assert.deepEqual(parsed.split_among, ['Utkarsh', 'Rohan', 'Priya']);
  assert.match(parsed.title, /Dinner/i);
});

test('buildUpiDeepLink formats handle and amount cleanly', () => {
  const link = buildUpiDeepLink('Priya Sharma', 1249.6);
  assert.equal(
    link,
    'upi://pay?pa=priyasharma@okaxis&pn=Priya%20Sharma&am=1250&cu=INR&tn=Travora%20Settlement',
  );
});

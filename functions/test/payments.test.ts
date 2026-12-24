import {
  paymentStatusOf, remainingDue, assertPayableAmount, changeDue, assertRefundable,
  closeSessionReport, normalizePhone, signPayload, verifySignature, PaymentError,
} from '../src/domain/payments';

describe('Scénario 12 — statut de paiement', () => {
  it('suit les montants, pas la préparation', () => {
    expect(paymentStatusOf(80000, 0, 0)).toBe('unpaid');
    expect(paymentStatusOf(80000, 30000, 0)).toBe('partially_paid');
    expect(paymentStatusOf(80000, 80000, 0)).toBe('paid');
  });
  it('distingue remboursement partiel et total', () => {
    expect(paymentStatusOf(80000, 80000, 10000)).toBe('partially_refunded');
    expect(paymentStatusOf(80000, 80000, 80000)).toBe('refunded');
  });
});

describe('Scénario 13 — paiement en plusieurs fois', () => {
  it('calcule le reste à payer', () => {
    expect(remainingDue(80000, 30000, 0)).toBe(50000);
    expect(remainingDue(80000, 80000, 0)).toBe(0);
  });
  it('accepte un paiement partiel puis le solde', () => {
    expect(() => assertPayableAmount(30000, 80000)).not.toThrow();
    expect(() => assertPayableAmount(50000, 50000)).not.toThrow();
  });
  it('refuse un trop-perçu, un montant nul ou une commande déjà payée', () => {
    expect(() => assertPayableAmount(60000, 50000)).toThrow(PaymentError);
    expect(() => assertPayableAmount(0, 50000)).toThrow(PaymentError);
    expect(() => assertPayableAmount(1000, 0)).toThrow(/déjà entièrement payée/);
  });
  it('calcule la monnaie à rendre', () => {
    expect(changeDue(45000, 50000)).toBe(5000);
    expect(changeDue(45000, undefined)).toBe(0);
    expect(() => changeDue(45000, 40000)).toThrow(PaymentError);
  });
});

describe('Scénario 20 — remboursement', () => {
  it('ne rembourse jamais plus que le paiement', () => {
    expect(() => assertRefundable(20000, 50000, 0)).not.toThrow();
    expect(() => assertRefundable(40000, 50000, 20000)).toThrow(/maximum : 30000/);
  });
});

describe('Scénario 21 — clôture de caisse', () => {
  const movements = [
    { method: 'cash' as const, kind: 'payment' as const, amount: 80000 },
    { method: 'cash' as const, kind: 'payment' as const, amount: 45000 },
    { method: 'orange_money' as const, kind: 'payment' as const, amount: 30000 },
    { method: 'cash' as const, kind: 'refund' as const, amount: 5000 },
  ];
  it('calcule les espèces attendues et l\'écart', () => {
    const r = closeSessionReport(100000, movements, 215000);
    expect(r.expectedCash).toBe(220000); // 100 000 + 125 000 − 5 000
    expect(r.difference).toBe(-5000);    // il manque 5 000
    expect(r.totalsByMethod).toEqual({ cash: 120000, orange_money: 30000, mtn_momo: 0 });
    expect(r.paymentsCount).toBe(3);
    expect(r.refundsCount).toBe(1);
  });
  it('refuse un montant compté invalide', () => {
    expect(() => closeSessionReport(0, [], -1)).toThrow(PaymentError);
  });
});

describe('mobile money', () => {
  it('normalise les numéros de Guinée et du Sénégal', () => {
    expect(normalizePhone('+224 620 00 00 00')).toBe('+224620000000');
    expect(normalizePhone('221771234567')).toBe('+221771234567');
    expect(() => normalizePhone('abc')).toThrow(PaymentError);
  });
  it('vérifie la signature des notifications du prestataire', () => {
    const body = JSON.stringify({ paymentId: 'p1', status: 'succeeded', amount: 30000 });
    const sig = signPayload('secret-de-test', body);
    expect(verifySignature('secret-de-test', body, sig)).toBe(true);
    expect(verifySignature('secret-de-test', body.replace('30000', '1'), sig)).toBe(false);
    expect(verifySignature('autre-secret', body, sig)).toBe(false);
    expect(verifySignature('secret-de-test', body, undefined)).toBe(false);
  });
});

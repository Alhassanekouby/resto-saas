import { planCompanyAction, deletionConfirmed, chunks } from '../src/domain/companyLifecycle';

describe('Super administrateur : cycle de vie du compte', () => {
  const active = { status: 'active', subscriptionStatus: 'trial' };

  it('suspend puis réactive en retrouvant l\'abonnement précédent', () => {
    const s = planCompanyAction(active, 'suspend');
    expect(s).toMatchObject({ allowed: true, access: 'block',
      next: { status: 'suspended', subscriptionStatus: 'suspended', previousSubscriptionStatus: 'trial' } });
    if (!s.allowed) throw new Error();
    const r = planCompanyAction(s.next, 'reactivate');
    expect(r).toMatchObject({ allowed: true, access: 'restore',
      next: { status: 'active', subscriptionStatus: 'trial', previousSubscriptionStatus: null } });
  });

  it('refuse de suspendre deux fois ou de réactiver un compte actif', () => {
    expect(planCompanyAction({ status: 'suspended', subscriptionStatus: 'suspended' }, 'suspend').allowed).toBe(false);
    expect(planCompanyAction(active, 'reactivate').allowed).toBe(false);
  });

  it('résilie : accès coupé, réactivation sur un abonnement actif', () => {
    const c = planCompanyAction({ status: 'active', subscriptionStatus: 'active' }, 'cancel');
    expect(c).toMatchObject({ allowed: true, access: 'block', next: { status: 'suspended', subscriptionStatus: 'cancelled' } });
    if (!c.allowed) throw new Error();
    expect(planCompanyAction(c.next, 'cancel').allowed).toBe(false);
    expect(planCompanyAction(c.next, 'reactivate')).toMatchObject({ next: { subscriptionStatus: 'active' } });
  });

  it('un compte supprimé ne peut plus rien faire', () => {
    const d = planCompanyAction(active, 'delete');
    expect(d).toMatchObject({ allowed: true, access: 'erase', next: { status: 'deleted' } });
    for (const a of ['suspend', 'reactivate', 'cancel', 'delete'] as const) {
      expect(planCompanyAction({ status: 'deleted', subscriptionStatus: 'cancelled' }, a).allowed).toBe(false);
    }
  });

  it('confirmation de suppression : nom commercial retapé', () => {
    expect(deletionConfirmed('Chez Mariam', '  chez   MARIAM ')).toBe(true);
    expect(deletionConfirmed('Chez Mariam', 'Chez Maria')).toBe(false);
    expect(deletionConfirmed('Chez Mariam', undefined)).toBe(false);
    expect(deletionConfirmed('', '')).toBe(false);
  });

  it('découpe en paquets', () => {
    expect(chunks([1, 2, 3, 4, 5], 2)).toEqual([[1, 2], [3, 4], [5]]);
  });
});

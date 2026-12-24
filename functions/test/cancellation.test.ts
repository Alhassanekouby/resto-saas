import { canCancelOrder, canRefund } from '../src/domain/cancellation';

describe('Scénario 19 — annulation', () => {
  it('le serveur annule une commande pas encore en cuisine', () => {
    expect(canCancelOrder('server', 'new', 0).allowed).toBe(true);
  });
  it('le serveur ne peut plus annuler une commande en préparation', () => {
    expect(canCancelOrder('server', 'preparing', 0)).toEqual({
      allowed: false, reason: 'Commande en préparation : un responsable doit l\'annuler.',
    });
  });
  it('le responsable annule une commande en préparation', () => {
    expect(canCancelOrder('manager', 'preparing', 0).allowed).toBe(true);
  });
  it('une commande encaissée doit d\'abord être remboursée', () => {
    expect(canCancelOrder('manager', 'new', 5000).allowed).toBe(false);
  });
  it('une commande servie ou annulée ne s\'annule plus', () => {
    expect(canCancelOrder('owner', 'served', 0).allowed).toBe(false);
    expect(canCancelOrder('owner', 'cancelled', 0).allowed).toBe(false);
  });
  it('le cuisinier n\'annule pas', () => {
    expect(canCancelOrder('cook', 'new', 0).allowed).toBe(false);
  });
});

describe('Scénario 23 — remboursement réservé aux responsables', () => {
  it('autorise le responsable, refuse le caissier', () => {
    expect(canRefund('manager').allowed).toBe(true);
    expect(canRefund('cashier').allowed).toBe(false);
    expect(canRefund('server').allowed).toBe(false);
  });
});

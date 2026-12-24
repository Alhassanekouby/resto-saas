import { boardStatusFor, canMarkServed } from '../src/domain/board';

describe('Scénario 11 — écran public', () => {
  it('affiche « en préparation » dès la commande, puis « prête »', () => {
    expect(boardStatusFor('new')).toBe('preparing');
    expect(boardStatusFor('preparing')).toBe('preparing');
    expect(boardStatusFor('ready')).toBe('ready');
  });
  it('retire la commande une fois servie, terminée ou annulée', () => {
    expect(boardStatusFor('served')).toBeNull();
    expect(boardStatusFor('completed')).toBeNull();
    expect(boardStatusFor('cancelled')).toBeNull();
  });
});

describe('remise au client', () => {
  it('seulement quand la commande est prête', () => {
    expect(canMarkServed('ready')).toBe(true);
    expect(canMarkServed('preparing')).toBe(false);
    expect(canMarkServed('served')).toBe(false);
  });
});

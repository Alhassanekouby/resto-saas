import { priceOrder, vatIncluded, businessDate, OrderError, ProductDoc } from '../src/domain/orders';

const vat = [{ code: 'normal', basisPoints: 1800 }, { code: 'exempt', basisPoints: 0 }];

const rizGras: ProductDoc = {
  id: 'riz', name: 'Riz gras', price: 45000, vatRateCode: 'normal', available: true, status: 'active',
  station: 'cuisine_chaude',
  optionGroups: [
    { name: 'Sauce', min: 1, max: 1, options: [{ name: 'Arachide', price: 0 }, { name: 'Feuille', price: 5000 }] },
    { name: 'Suppléments', min: 0, max: 2, options: [{ name: 'Œuf', price: 3000 }, { name: 'Alloco', price: 7000, available: false }, { name: 'Piment', price: 0 }] },
  ],
};
const jus: ProductDoc = { id: 'jus', name: 'Jus de bissap', price: 10000, promoPrice: 8000, vatRateCode: 'normal', available: true, status: 'active', maxQuantity: 10 };
const catalog = new Map([[rizGras.id, rizGras], [jus.id, jus]]);

describe('calcul de la commande', () => {
  it('additionne prix de base, options et quantités', () => {
    const order = priceOrder([
      { productId: 'riz', quantity: 2, selections: [{ group: 'Sauce', choices: ['Feuille'] }, { group: 'Suppléments', choices: ['Œuf'] }] },
      { productId: 'jus', quantity: 3, selections: [] },
    ], catalog, vat);
    // Riz : (45 000 + 5 000 + 3 000) × 2 = 106 000 ; jus en promo : 8 000 × 3 = 24 000
    expect(order.lines[0].unitPrice).toBe(53000);
    expect(order.lines[0].lineTotal).toBe(106000);
    expect(order.lines[1].unitPrice).toBe(8000);
    expect(order.total).toBe(130000);
    expect(order.itemCount).toBe(5);
  });

  it('extrait la TVA à 18 % du prix TTC, en entiers', () => {
    expect(vatIncluded(118000, 1800)).toBe(18000);
    expect(vatIncluded(45000, 1800)).toBe(6864); // 45 000 × 18 / 118 = 6 864,4
    expect(vatIncluded(45000, 0)).toBe(0);
  });

  it('ventile la TVA par taux et garde base + TVA = total', () => {
    const order = priceOrder([{ productId: 'jus', quantity: 1, selections: [] }], catalog, vat);
    const [b] = order.vatBreakdown;
    expect(b.base + b.vat).toBe(order.total);
    expect(order.vatTotal).toBe(b.vat);
  });

  it('enregistre le poste de préparation et la note du client', () => {
    const order = priceOrder([{ productId: 'riz', quantity: 1, selections: [{ group: 'Sauce', choices: ['Arachide'] }], note: ' sans oignons ' }], catalog, vat);
    expect(order.lines[0].station).toBe('cuisine_chaude');
    expect(order.lines[0].note).toBe('sans oignons');
  });
});

describe('contrôles de la commande', () => {
  const fails = (fn: () => unknown, message: RegExp) => {
    expect(fn).toThrow(OrderError);
    expect(fn).toThrow(message);
  };

  it('refuse une commande vide', () => {
    fails(() => priceOrder([], catalog, vat), /vide/);
  });
  it('refuse une option obligatoire manquante', () => {
    fails(() => priceOrder([{ productId: 'riz', quantity: 1, selections: [] }], catalog, vat), /Sauce/);
  });
  it('refuse trop de choix', () => {
    fails(() => priceOrder([{ productId: 'riz', quantity: 1, selections: [{ group: 'Sauce', choices: ['Arachide', 'Feuille'] }] }], catalog, vat), /Sauce/);
  });
  it('refuse un choix indisponible ou inventé', () => {
    fails(() => priceOrder([{ productId: 'riz', quantity: 1, selections: [{ group: 'Sauce', choices: ['Arachide'] }, { group: 'Suppléments', choices: ['Alloco'] }] }], catalog, vat), /Alloco/);
    fails(() => priceOrder([{ productId: 'riz', quantity: 1, selections: [{ group: 'Sauce', choices: ['Caviar'] }] }], catalog, vat), /Caviar/);
  });
  it('refuse un groupe d\'options inconnu', () => {
    fails(() => priceOrder([{ productId: 'jus', quantity: 1, selections: [{ group: 'Pirate', choices: ['x'] }] }], catalog, vat), /Pirate/);
  });
  it('refuse un plat suspendu ou inactif', () => {
    const suspended = new Map(catalog).set('riz', { ...rizGras, available: false });
    fails(() => priceOrder([{ productId: 'riz', quantity: 1, selections: [{ group: 'Sauce', choices: ['Arachide'] }] }], suspended, vat), /plus disponible/);
  });
  it('refuse un produit inexistant', () => {
    fails(() => priceOrder([{ productId: 'fantome', quantity: 1, selections: [] }], catalog, vat), /existe plus/);
  });
  it('respecte la quantité maximale', () => {
    fails(() => priceOrder([{ productId: 'jus', quantity: 11, selections: [] }], catalog, vat), /maximum 10/);
    fails(() => priceOrder([{ productId: 'jus', quantity: 0, selections: [] }], catalog, vat), /Quantité/);
  });
});

describe('date de service', () => {
  it('suit le fuseau de l\'établissement', () => {
    // 23 h 30 UTC le 31/12 : encore le 31 à Conakry (UTC+0), déjà le 1er janvier à Tokyo
    expect(businessDate(new Date('2026-12-31T23:30:00Z'), 'Africa/Conakry')).toBe('2026-12-31');
    expect(businessDate(new Date('2026-12-31T23:30:00Z'), 'Asia/Tokyo')).toBe('2027-01-01');
  });
});

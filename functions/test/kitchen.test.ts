import { planKitchenTasks, nextTaskStatus, orderStatusFromTasks, DEFAULT_STATION } from '../src/domain/kitchen';
import { priceOrder, ProductDoc } from '../src/domain/orders';

const vat = [{ code: 'normal', basisPoints: 1800 }];
const products = new Map<string, ProductDoc>([
  ['brochette', { id: 'brochette', name: 'Brochettes', price: 30000, vatRateCode: 'normal', available: true, status: 'active', station: 'grillades', allergens: ['moutarde'] }],
  ['jus', { id: 'jus', name: 'Jus de gingembre', price: 8000, vatRateCode: 'normal', available: true, status: 'active', station: 'boissons' }],
  ['pain', { id: 'pain', name: 'Pain', price: 2000, vatRateCode: 'normal', available: true, status: 'active' }],
]);

describe('Scénario 8 — répartition entre les postes', () => {
  const order = priceOrder([
    { productId: 'brochette', quantity: 2, selections: [], note: 'bien cuites' },
    { productId: 'jus', quantity: 1, selections: [] },
    { productId: 'pain', quantity: 1, selections: [] },
  ], products, vat);
  const plan = planKitchenTasks(order.lines);

  it('envoie chaque ligne à son poste, les autres au poste par défaut', () => {
    expect([...plan.keys()].sort()).toEqual(['boissons', DEFAULT_STATION, 'grillades'].sort());
    expect(plan.get('grillades')![0]).toMatchObject({ name: 'Brochettes', quantity: 2, note: 'bien cuites' });
    expect(plan.get(DEFAULT_STATION)![0].name).toBe('Pain');
  });
  it('transmet les allergènes en cuisine (scénario 9)', () => {
    expect(plan.get('grillades')![0].allergens).toEqual(['moutarde']);
    expect(plan.get('boissons')![0].allergens).toEqual([]);
  });
});

describe('Scénario 10 — statut de la commande', () => {
  it('reste « nouvelle » tant que personne n\'a commencé', () => {
    expect(orderStatusFromTasks(['pending', 'pending'])).toBe('new');
  });
  it('passe « en préparation » dès qu\'un poste commence ou termine', () => {
    expect(orderStatusFromTasks(['in_progress', 'pending'])).toBe('preparing');
    expect(orderStatusFromTasks(['done', 'pending'])).toBe('preparing');
  });
  it('n\'est « prête » que lorsque tous les postes ont terminé', () => {
    expect(orderStatusFromTasks(['done', 'in_progress'])).toBe('preparing');
    expect(orderStatusFromTasks(['done', 'done'])).toBe('ready');
  });
});

describe('transitions d\'un poste', () => {
  it('commencer puis terminer', () => {
    expect(nextTaskStatus('pending', 'start')).toBe('in_progress');
    expect(nextTaskStatus('in_progress', 'done')).toBe('done');
    expect(nextTaskStatus('pending', 'done')).toBe('done');
  });
  it('refuse de revenir en arrière', () => {
    expect(() => nextTaskStatus('done', 'start')).toThrow();
    expect(() => nextTaskStatus('done', 'done')).toThrow();
  });
});

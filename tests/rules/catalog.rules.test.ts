/**
 * Sprint 2 — Règles du catalogue (M1, M2) et scénario 4 du cahier des charges.
 *
 * Lancement : émulateur Firestore dans un onglet, puis
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm --prefix tests/rules test
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, deleteDoc, serverTimestamp, getDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';
const B = 'companyB';

const users = {
  adminA: { uid: 'adminA', claims: { role: 'company_admin', companyId: A, restaurantIds: [] } },
  managerA1: { uid: 'managerA1', claims: { role: 'manager', companyId: A, restaurantIds: ['rA1'] } },
  serverA1: { uid: 'serverA1', claims: { role: 'server', companyId: A, restaurantIds: ['rA1'] } },
  adminB: { uid: 'adminB', claims: { role: 'company_admin', companyId: B, restaurantIds: [] } },
};

function as(user: { uid: string; claims: Record<string, unknown> }) {
  return env.authenticatedContext(user.uid, user.claims).firestore();
}

/** Produit valide, tel que l'écrit l'application. */
function product(uid: string, restaurantId: string, overrides: Record<string, unknown> = {}) {
  return {
    name: 'Riz gras au poulet',
    description: 'Riz, poulet braisé, légumes',
    categoryId: 'plats',
    price: 45000,
    promoPrice: null,
    vatRateCode: 'normal',
    prepMinutes: 15,
    allergens: ['celeri'],
    available: true,
    status: 'active',
    station: 'cuisine_chaude',
    optionGroups: [
      { name: 'Sauce', required: true, min: 1, max: 1, options: [{ name: 'Arachide', price: 0 }, { name: 'Feuille', price: 5000 }] },
    ],
    companyId: A,
    restaurantId,
    createdAt: serverTimestamp(),
    createdBy: uid,
    updatedAt: serverTimestamp(),
    updatedBy: uid,
    ...overrides,
  };
}

function category(uid: string, restaurantId: string, overrides: Record<string, unknown> = {}) {
  return {
    name: 'Plats', position: 1, active: true, companyId: A, restaurantId,
    createdAt: serverTimestamp(), createdBy: uid, updatedAt: serverTimestamp(), updatedBy: uid,
    ...overrides,
  };
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-catalog-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'companies', A), { id: A, status: 'active' });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA1'), { id: 'rA1', companyId: A });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA2'), { id: 'rA2', companyId: A });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA1', 'products', 'existing'), {
      ...product('managerA1', 'rA1'), createdAt: new Date('2026-01-01'), updatedAt: new Date('2026-01-01'),
    });
  });
});

afterAll(async () => {
  await env.cleanup();
});

const productPath = (rid: string, pid: string) => ['companies', A, 'restaurants', rid, 'products', pid] as const;

describe('Scénario 4 — création d\'un produit et de ses options', () => {
  it('le gérant crée un produit avec options dans SON établissement', async () => {
    await assertSucceeds(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), product('managerA1', 'rA1')));
  });
  it('l\'administrateur crée un produit dans n\'importe quel établissement de l\'entreprise', async () => {
    await assertSucceeds(setDoc(doc(as(users.adminA), ...productPath('rA2', 'p1')), product('adminA', 'rA2')));
  });
  it('le gérant ne crée rien dans un autre établissement', async () => {
    await assertFails(setDoc(doc(as(users.managerA1), ...productPath('rA2', 'p1')), product('managerA1', 'rA2')));
  });
  it('un serveur ne modifie pas le catalogue', async () => {
    await assertFails(setDoc(doc(as(users.serverA1), ...productPath('rA1', 'p1')), product('serverA1', 'rA1')));
  });
  it('une autre entreprise ne peut rien écrire', async () => {
    await assertFails(setDoc(doc(as(users.adminB), ...productPath('rA1', 'p1')), product('adminB', 'rA1')));
  });
  it('le serveur peut lire le catalogue de son établissement', async () => {
    await assertSucceeds(getDoc(doc(as(users.serverA1), ...productPath('rA1', 'existing'))));
  });
});

describe('Validation des données produit', () => {
  const db = () => as(users.managerA1);
  const write = (overrides: Record<string, unknown>) =>
    setDoc(doc(db(), ...productPath('rA1', 'p1')), product('managerA1', 'rA1', overrides));

  it('refuse un prix négatif ou à virgule', async () => {
    await assertFails(write({ price: -100 }));
    await assertFails(write({ price: 45000.5 }));
  });
  it('refuse un prix promotionnel supérieur au prix normal', async () => {
    await assertFails(write({ promoPrice: 50000 }));
    await assertSucceeds(write({ promoPrice: 40000 }));
  });
  it('refuse un allergène inconnu', async () => {
    await assertFails(write({ allergens: ['inconnu'] }));
  });
  it('refuse un champ non prévu', async () => {
    await assertFails(write({ pirate: true }));
  });
  it('refuse un rattachement à une autre entreprise', async () => {
    await assertFails(write({ companyId: B }));
  });
  it('refuse une signature au nom d\'un autre utilisateur', async () => {
    await assertFails(write({ updatedBy: 'adminA' }));
  });
});

describe('M2 — disponibilité et suppression', () => {
  it('le gérant suspend un plat', async () => {
    await assertSucceeds(updateDoc(doc(as(users.managerA1), ...productPath('rA1', 'existing')), {
      available: false, updatedAt: serverTimestamp(), updatedBy: 'managerA1',
    }));
  });
  it('la date de création ne peut pas être réécrite', async () => {
    await assertFails(updateDoc(doc(as(users.managerA1), ...productPath('rA1', 'existing')), {
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(), updatedBy: 'managerA1',
    }));
  });
  it('un produit ne se supprime pas (on le désactive)', async () => {
    await assertFails(deleteDoc(doc(as(users.adminA), ...productPath('rA1', 'existing'))));
  });
});

describe('Catégories', () => {
  it('le gérant crée et supprime une catégorie de son établissement', async () => {
    const ref = doc(as(users.managerA1), 'companies', A, 'restaurants', 'rA1', 'categories', 'plats');
    await assertSucceeds(setDoc(ref, category('managerA1', 'rA1')));
    await assertSucceeds(deleteDoc(ref));
  });
  it('refuse un nom vide', async () => {
    const ref = doc(as(users.managerA1), 'companies', A, 'restaurants', 'rA1', 'categories', 'vide');
    await assertFails(setDoc(ref, category('managerA1', 'rA1', { name: '' })));
  });
});

describe('Menu multilingue', () => {
  it('le gérant enregistre un produit traduit en anglais, espagnol et portugais', async () => {
    await assertSucceeds(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), product('managerA1', 'rA1', {
      translations: { en: { name: 'Grilled chicken' }, es: { name: 'Pollo a la brasa' }, pt: { name: 'Frango grelhado' } },
    })));
  });
  it('refuse une langue non prise en charge', async () => {
    await assertFails(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), product('managerA1', 'rA1', {
      translations: { de: { name: 'Hähnchen' } },
    })));
  });
  it('accepte une catégorie traduite', async () => {
    await assertSucceeds(setDoc(doc(as(users.managerA1), 'companies', A, 'restaurants', 'rA1', 'categories', 'c9'), category('managerA1', 'rA1', {
      translations: { en: { name: 'Drinks' } },
    })));
  });
});

describe('Photos et offres promotionnelles', () => {
  const base = (extra: Record<string, unknown>) => product('managerA1', 'rA1', extra);
  it('accepte une photo du stockage de l\'établissement et une offre datée', async () => {
    await assertSucceeds(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), base({
      imageUrl: 'https://firebasestorage.googleapis.com/v0/b/x/o/photo.jpg?alt=media',
      imagePath: `companies/${A}/restaurants/rA1/products/p1/photo`,
      promoPrice: 5000, promoLabel: 'Offre de la semaine', promoFrom: '2026-12-20', promoUntil: '2026-12-31',
    })));
  });
  it('refuse une photo hébergée ailleurs (lien piégé)', async () => {
    await assertFails(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), base({
      imageUrl: 'https://site-pirate.example/photo.jpg',
    })));
  });
  it('refuse le chemin de photo d\'un autre établissement', async () => {
    await assertFails(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), base({
      imagePath: `companies/${A}/restaurants/rA2/products/p1/photo`,
    })));
  });
  it('refuse une date de promotion mal formée', async () => {
    await assertFails(setDoc(doc(as(users.managerA1), ...productPath('rA1', 'p1')), base({
      promoPrice: 5000, promoUntil: '31/12/2026',
    })));
  });
});

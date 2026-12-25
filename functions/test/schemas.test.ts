import { createCompanySchema, createRestaurantSchema, inviteEmployeeSchema, createOrderSchema } from '../src/domain/schemas';
import { getCountry } from '../src/domain/countries';

const guinea = {
  legalName: 'Jamla SARLU',
  commercialName: 'Jamla',
  country: 'GN',
  taxId: '123456789',
  rccm: 'GN.TCC.2025.B.01234',
  headOfficeAddress: 'Kaloum, Conakry',
  phone: '+224 620 00 00 00',
  email: 'Contact@Jamla.gn',
  legalRepresentative: 'Mariama Bah',
  admin: { email: 'mariama@jamla.gn', firstName: 'Mariama', lastName: 'Bah' },
};

describe('schéma entreprise', () => {
  it('accepte une entreprise guinéenne valide et normalise l\'e-mail', () => {
    const parsed = createCompanySchema.parse(guinea);
    expect(parsed.email).toBe('contact@jamla.gn');
  });
  it('accepte une entreprise sénégalaise avec son NINEA', () => {
    const r = createCompanySchema.safeParse({ ...guinea, country: 'SN', taxId: '0012345 2G3' });
    expect(r.success).toBe(true);
  });
  it('refuse un pays non pris en charge', () => {
    expect(createCompanySchema.safeParse({ ...guinea, country: 'FR' }).success).toBe(false);
  });
  it('refuse un identifiant fiscal vide ou fantaisiste, avec le bon libellé', () => {
    const r = createCompanySchema.safeParse({ ...guinea, taxId: '<script>' });
    expect(r.success).toBe(false);
    if (!r.success) expect(r.error.issues[0].message).toBe('NIF invalide');
    expect(createCompanySchema.safeParse({ ...guinea, taxId: '12' }).success).toBe(false);
  });
});

describe('paramètres pays', () => {
  it('Guinée : franc guinéen, fuseau Conakry, TVA 18 % sans taux réduit', () => {
    const gn = getCountry('GN');
    expect(gn.currency).toBe('GNF');
    expect(gn.defaultTimezone).toBe('Africa/Conakry');
    expect(gn.vatRates.map((r) => r.basisPoints)).toEqual([1800, 0]);
  });
});

describe('schéma établissement', () => {
  const base = { companyId: 'A', name: 'Jamla Kaloum', code: 'ckry-01', address: 'Kaloum, Conakry', phone: '+224 620 00 00 00' };
  it('met le code en majuscules et applique les valeurs par défaut', () => {
    const parsed = createRestaurantSchema.parse(base);
    expect(parsed.code).toBe('CKRY-01');
    expect(parsed.defaultVatRateCode).toBe('normal');
    expect(parsed.openingHours).toEqual([]);
  });
  it('refuse une heure mal formée', () => {
    const r = createRestaurantSchema.safeParse({ ...base, openingHours: [{ day: 1, opens: '25:00', closes: '23:00' }] });
    expect(r.success).toBe(false);
  });
});

describe('schéma invitation', () => {
  it('refuse le rôle super_admin', () => {
    const r = inviteEmployeeSchema.safeParse({ companyId: 'A', email: 'x@y.gn', firstName: 'X', lastName: 'Y', role: 'super_admin' });
    expect(r.success).toBe(false);
  });
});


describe('schéma commande', () => {
  const base = {
    companyId: 'A', restaurantId: 'r1', channel: 'qr', orderType: 'dine_in', tableLabel: '12',
    idempotencyKey: 'a1b2c3d4e5f6g7h8i9', items: [{ productId: 'riz', quantity: 1 }],
  };
  it('accepte une commande QR sur place avec table', () => {
    expect(createOrderSchema.safeParse(base).success).toBe(true);
  });
  it('exige une table pour une commande sur place', () => {
    const { tableLabel, ...noTable } = base;
    expect(tableLabel).toBe('12');
    expect(createOrderSchema.safeParse(noTable).success).toBe(false);
  });
  it('accepte une commande à emporter sans table', () => {
    const { tableLabel, ...noTable } = base;
    expect(tableLabel).toBeDefined();
    expect(createOrderSchema.safeParse({ ...noTable, orderType: 'takeaway' }).success).toBe(true);
  });
  it('refuse une clé de commande trop courte et une quantité nulle', () => {
    expect(createOrderSchema.safeParse({ ...base, idempotencyKey: 'abc' }).success).toBe(false);
    expect(createOrderSchema.safeParse({ ...base, items: [{ productId: 'riz', quantity: 0 }] }).success).toBe(false);
  });
});

describe('Afrique de l\'Ouest : 16 pays', () => {
  it('connaît les 16 pays avec devise, fuseau et langue officielle', () => {
    const { COUNTRIES } = require('../src/domain/countries');
    const codes = Object.keys(COUNTRIES).sort();
    expect(codes).toEqual(['BF', 'BJ', 'CI', 'CV', 'GH', 'GM', 'GN', 'GW', 'LR', 'ML', 'MR', 'NE', 'NG', 'SL', 'SN', 'TG']);
    for (const c of Object.values(COUNTRIES) as { officialLanguage: string; vatRates: unknown[] }[]) {
      expect(['fr', 'en', 'pt']).toContain(c.officialLanguage);
      expect(c.vatRates.length).toBeGreaterThan(0);
    }
    expect(COUNTRIES.GH.vatRates[0].basisPoints).toBe(2000);
    expect(COUNTRIES.NG.vatRates[0].basisPoints).toBe(750);
    expect(COUNTRIES.CV.officialLanguage).toBe('pt');
  });
});

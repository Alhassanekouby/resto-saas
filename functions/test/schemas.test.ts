import { createCompanySchema, createRestaurantSchema, inviteEmployeeSchema } from '../src/domain/schemas';

const validCompany = {
  legalName: 'Teranga Food SARL',
  commercialName: 'Teranga Food',
  country: 'SN',
  ninea: '0012345 2G3',
  rccm: 'SN-DKR-2024-B-12345',
  headOfficeAddress: 'Rue 10, Point E, Dakar',
  phone: '+221 77 000 00 00',
  email: 'Contact@Teranga.sn',
  legalRepresentative: 'Awa Ndiaye',
  admin: { email: 'awa@teranga.sn', firstName: 'Awa', lastName: 'Ndiaye' },
};

describe('schéma entreprise', () => {
  it('accepte une entreprise sénégalaise valide et normalise l\'e-mail', () => {
    const parsed = createCompanySchema.parse(validCompany);
    expect(parsed.email).toBe('contact@teranga.sn');
  });
  it('refuse un pays non pris en charge', () => {
    expect(createCompanySchema.safeParse({ ...validCompany, country: 'FR' }).success).toBe(false);
  });
  it('refuse un NINEA vide ou fantaisiste', () => {
    expect(createCompanySchema.safeParse({ ...validCompany, ninea: '12' }).success).toBe(false);
    expect(createCompanySchema.safeParse({ ...validCompany, ninea: '<script>' }).success).toBe(false);
  });
});

describe('schéma établissement', () => {
  const base = { companyId: 'A', name: 'Teranga Plateau', code: 'dkr-01', address: 'Avenue Pompidou, Dakar', phone: '+221 33 000 00 00' };
  it('met le code en majuscules et applique les valeurs par défaut', () => {
    const parsed = createRestaurantSchema.parse(base);
    expect(parsed.code).toBe('DKR-01');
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
    const r = inviteEmployeeSchema.safeParse({ companyId: 'A', email: 'x@y.sn', firstName: 'X', lastName: 'Y', role: 'super_admin' });
    expect(r.success).toBe(false);
  });
});

import { canCreateCompany, canCreateRestaurant, canInviteEmployee, claimsForEmployee } from '../src/domain/permissions';
import { UserClaims } from '../src/domain/roles';

const superAdmin: UserClaims = { role: 'super_admin' };
const adminA: UserClaims = { role: 'company_admin', companyId: 'A', restaurantIds: [] };
const ownerA: UserClaims = { role: 'owner', companyId: 'A', restaurantIds: [] };
const managerA1: UserClaims = { role: 'manager', companyId: 'A', restaurantIds: ['r1'] };
const serverA1: UserClaims = { role: 'server', companyId: 'A', restaurantIds: ['r1'] };

describe('création d\'entreprise', () => {
  it('est réservée au super administrateur', () => {
    expect(canCreateCompany(superAdmin).allowed).toBe(true);
    expect(canCreateCompany(adminA).allowed).toBe(false);
    expect(canCreateCompany(undefined).allowed).toBe(false);
  });
});

describe('création d\'établissement', () => {
  it('autorise l\'administrateur et le propriétaire de l\'entreprise', () => {
    expect(canCreateRestaurant(adminA, 'A').allowed).toBe(true);
    expect(canCreateRestaurant(ownerA, 'A').allowed).toBe(true);
  });
  it('refuse le gérant et toute autre entreprise', () => {
    expect(canCreateRestaurant(managerA1, 'A').allowed).toBe(false);
    expect(canCreateRestaurant(adminA, 'B').allowed).toBe(false);
    expect(canCreateRestaurant(superAdmin, 'A').allowed).toBe(false);
  });
});

describe('invitation d\'employé', () => {
  it('l\'administrateur peut inviter tous les rôles', () => {
    expect(canInviteEmployee(adminA, 'A', 'owner', []).allowed).toBe(true);
    expect(canInviteEmployee(adminA, 'A', 'cook', ['r1']).allowed).toBe(true);
  });
  it('le propriétaire ne peut pas créer d\'administrateur', () => {
    expect(canInviteEmployee(ownerA, 'A', 'company_admin', []).allowed).toBe(false);
  });
  it('le gérant invite seulement le personnel de ses établissements', () => {
    expect(canInviteEmployee(managerA1, 'A', 'server', ['r1']).allowed).toBe(true);
    expect(canInviteEmployee(managerA1, 'A', 'server', ['r2']).allowed).toBe(false);
    expect(canInviteEmployee(managerA1, 'A', 'manager', ['r1']).allowed).toBe(false);
  });
  it('un serveur ne peut inviter personne', () => {
    expect(canInviteEmployee(serverA1, 'A', 'server', ['r1']).allowed).toBe(false);
  });
  it('refuse une autre entreprise (isolation multi-tenant)', () => {
    expect(canInviteEmployee(adminA, 'B', 'server', ['x']).allowed).toBe(false);
  });
  it('exige un établissement pour le personnel de service', () => {
    expect(canInviteEmployee(adminA, 'A', 'cashier', []).allowed).toBe(false);
  });
});

describe('claims posés sur l\'employé', () => {
  it('vide la liste des établissements pour les rôles globaux', () => {
    expect(claimsForEmployee('A', 'owner', ['r1'])).toEqual({ role: 'owner', companyId: 'A', restaurantIds: [] });
  });
  it('dédoublonne les établissements', () => {
    expect(claimsForEmployee('A', 'cook', ['r1', 'r1', 'r2']).restaurantIds).toEqual(['r1', 'r2']);
  });
});

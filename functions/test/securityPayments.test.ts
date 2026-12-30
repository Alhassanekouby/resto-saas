import { encryptText, decryptText, isEncrypted, blindIndex, encryptJson, decryptJson } from '../src/lib/crypto';
import { protectContact, readContact, maskEmail, maskPhone } from '../src/lib/protect';
import {
  methodsForCountry, aggregatorsFor, chooseAggregator, providerSettingsFrom, COUNTRY_WALLETS,
} from '../src/domain/paymentCatalog';
import { chatOpen } from '../src/domain/chat';
import { closeSessionReport } from '../src/domain/payments';

describe('chiffrement AES-256-GCM', () => {
  test('chiffre et déchiffre, sans clair dans le stockage', () => {
    const enc = encryptText('Bonjour, ma commande ?', 'chat/a');
    expect(isEncrypted(enc)).toBe(true);
    expect(enc).not.toContain('Bonjour');
    expect(decryptText(enc, 'chat/a')).toBe('Bonjour, ma commande ?');
  });
  test('deux chiffrements du même texte diffèrent (IV aléatoire)', () => {
    expect(encryptText('x', 'c')).not.toBe(encryptText('x', 'c'));
  });
  test('un chiffré déplacé ou modifié est refusé', () => {
    const enc = encryptText('secret', 'doc/1');
    expect(() => decryptText(enc, 'doc/2')).toThrow();
    const tampered = enc.slice(0, -2) + (enc.endsWith('A') ? 'BB' : 'AA');
    expect(() => decryptText(tampered, 'doc/1')).toThrow();
  });
  test('JSON et empreinte stable', () => {
    expect(decryptJson(encryptJson({ a: 1 }, 'p'), 'p')).toEqual({ a: 1 });
    expect(blindIndex('A@B.com', 'email')).toBe(blindIndex('a@b.com ', 'email'));
  });
});

describe('coordonnées des clients', () => {
  test('stockées chiffrées et masquées', () => {
    const f = protectContact('awa@gmail.com', '+224621000123', 'customers/c/u');
    expect(f.email).toBeNull();
    expect(f.phone).toBeNull();
    expect(f.emailMasked).toBe('a•••@gmail.com');
    expect(f.phoneMasked).toBe('••••0123');
    expect(JSON.stringify(f)).not.toContain('awa@');
    expect(readContact(f, 'customers/c/u')).toEqual({ email: 'awa@gmail.com', phone: '+224621000123' });
  });
  test('anciens documents en clair toujours lisibles', () => {
    expect(readContact({ email: 'x@y.sn', phone: null }, 'c')).toEqual({ email: 'x@y.sn', phone: null });
    expect(maskEmail(null)).toBeNull();
    expect(maskPhone('+221 77 123 45 67')).toBe('••••4567');
  });
});

describe('catalogue des paiements par pays', () => {
  test('Guinée : Orange Money, MTN MoMo et carte', () => {
    expect(methodsForCountry('GN')).toEqual(['orange_money', 'mtn_momo', 'card']);
  });
  test('Sénégal : Wave et Free Money', () => {
    expect(methodsForCountry('SN')).toEqual(expect.arrayContaining(['wave', 'free_money', 'orange_money', 'card']));
    expect(methodsForCountry('SN')).not.toContain('mtn_momo');
  });
  test('tous les pays du catalogue sont connus', () => {
    expect(Object.keys(COUNTRY_WALLETS)).toHaveLength(16);
  });
  test('choix de l\'agrégateur : activé et raccordé uniquement', () => {
    const settings = providerSettingsFrom({ fedapay: { enabled: true }, cinetpay: { enabled: true } });
    expect(aggregatorsFor('GN', 'card').map((a) => a.id)).toEqual(['cinetpay', 'fedapay']);
    expect(chooseAggregator('GN', 'card', settings, () => false)).toBeNull();
    expect(chooseAggregator('GN', 'card', settings, (a) => a.id === 'fedapay')?.id).toBe('fedapay');
    const off = providerSettingsFrom({});
    expect(chooseAggregator('GN', 'card', off, () => true)).toBeNull();
  });
  test('rapport de caisse avec un nouveau moyen (Wave)', () => {
    const r = closeSessionReport(0, [{ method: 'wave', kind: 'payment', amount: 5000, fee: 500 }], 0);
    expect(r.totalsByMethod).toEqual({ cash: 0, wave: 5000 });
    expect(r.platformFeesTotal).toBe(500);
  });
});

describe('tchat', () => {
  const day = 86_400_000;
  test('ouvert 7 jours, 1 jour pour une commande annulée', () => {
    expect(chatOpen(0, 6 * day, 'completed')).toBe(true);
    expect(chatOpen(0, 8 * day, 'completed')).toBe(false);
    expect(chatOpen(0, 2 * day, 'cancelled')).toBe(false);
    expect(chatOpen(null, 99 * day, 'new')).toBe(true);
  });
});

import { buildBill } from '../src/domain/bill';

describe('addition avec frais de service plateforme', () => {
  test('le total et les pourboires incluent les frais', () => {
    const b = buildBill({
      order: { id: 'o', displayNumber: '003', currency: 'GNF', total: 78000, paidAmount: 0, platformFee: 2000, lines: [] },
      restaurant: { tipPercents: [10] }, company: {}, issuedAtIso: '2026-12-29T10:00:00Z', billNumber: 1,
    });
    expect(b.grandTotal).toBe(80000);
    expect(b.totalToPay).toBe(80000);
    expect(b.tipSuggestions[0]).toEqual({ percent: 10, tip: 7800, total: 87800 });
  });
});

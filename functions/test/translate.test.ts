import { translateMessage, languageOf } from '../src/i18n/translate';
import { MESSAGES } from '../src/i18n/messages';

describe('Messages du serveur dans la langue de l\'utilisateur', () => {
  it('lit la langue envoyée par l\'application, français par défaut', () => {
    expect(languageOf({ lang: 'pt' })).toBe('pt');
    expect(languageOf({ lang: 'de' })).toBe('fr');
    expect(languageOf(undefined)).toBe('fr');
  });
  it('traduit un message fixe', () => {
    expect(translateMessage('en', 'Commande introuvable.')).toBe('Order not found.');
    expect(translateMessage('es', 'Une caisse est déjà ouverte.')).toBe('Ya hay una caja abierta.');
  });
  it('traduit un message avec valeurs variables', () => {
    expect(translateMessage('en', 'Remboursement maximum : 30000.')).toBe('Maximum refund: 30000.');
    expect(translateMessage('pt', '« Thiep » : choisissez entre 1 et 2 option(s) dans « Sauce ».'))
      .toBe('«Thiep»: escolha entre 1 e 2 opção(ões) em «Sauce».');
  });
  it('garde le français quand le message est inconnu ou la langue est le français', () => {
    expect(translateMessage('en', 'Message inconnu')).toBe('Message inconnu');
    expect(translateMessage('fr', 'Commande introuvable.')).toBe('Commande introuvable.');
  });
  it('chaque traduction garde les mêmes valeurs variables que le français', () => {
    for (const [fr, t] of Object.entries(MESSAGES)) {
      const ph = (s: string) => (s.match(/\{\d\}/g) ?? []).sort().join();
      for (const v of [t.en, t.es, t.pt]) expect(ph(v)).toBe(ph(fr));
    }
  });
});

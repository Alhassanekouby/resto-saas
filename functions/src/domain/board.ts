/**
 * Écran public (module 08) et salle (module 05).
 */

/** Ce que l'écran public affiche pour un statut de commande, ou null s'il doit disparaître. */
export function boardStatusFor(orderStatus: string): 'preparing' | 'ready' | null {
  switch (orderStatus) {
    case 'new':
    case 'accepted':
    case 'preparing':
      return 'preparing';
    case 'ready':
      return 'ready';
    default:
      return null; // servie, terminée, annulée : n'apparaît plus
  }
}

/** Statuts d'une table. */
export const TABLE_STATUSES = ['free', 'occupied', 'cleaning'] as const;

/** Une commande ne peut être remise au client que si elle est prête. */
export function canMarkServed(orderStatus: string): boolean {
  return orderStatus === 'ready';
}

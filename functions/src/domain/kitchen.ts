/**
 * Écran cuisine (module 07) : répartition d'une commande entre les postes
 * de préparation et calcul du statut de la commande.
 */
import { OrderLine } from './orders';

/** Poste utilisé quand un produit n'en a pas. */
export const DEFAULT_STATION = 'cuisine_chaude';

export type TaskStatus = 'pending' | 'in_progress' | 'done';

export interface KitchenItem {
  lineIndex: number;
  name: string;
  quantity: number;
  options: string[];
  note: string | null;
  allergens: string[];
}

/**
 * K1 — Une commande qui touche plusieurs postes est découpée :
 * chaque poste reçoit uniquement ses lignes.
 */
export function planKitchenTasks(lines: OrderLine[]): Map<string, KitchenItem[]> {
  const plan = new Map<string, KitchenItem[]>();
  lines.forEach((line, lineIndex) => {
    const station = line.station ?? DEFAULT_STATION;
    const items = plan.get(station) ?? [];
    items.push({
      lineIndex,
      name: line.name,
      quantity: line.quantity,
      options: line.options.map((o) => o.name),
      note: line.note,
      allergens: line.allergens,
    });
    plan.set(station, items);
  });
  return plan;
}

/** Transitions autorisées pour un poste. */
export function nextTaskStatus(current: TaskStatus, action: 'start' | 'done'): TaskStatus {
  if (action === 'start' && current === 'pending') return 'in_progress';
  if (action === 'done' && (current === 'pending' || current === 'in_progress')) return 'done';
  throw new Error(`Action « ${action} » impossible depuis l'état « ${current} ».`);
}

/**
 * K2 — Statut de la commande d'après ses postes :
 * prête seulement quand TOUS les postes ont terminé.
 */
export function orderStatusFromTasks(statuses: TaskStatus[]): 'new' | 'preparing' | 'ready' {
  if (statuses.length > 0 && statuses.every((s) => s === 'done')) return 'ready';
  if (statuses.some((s) => s !== 'pending')) return 'preparing';
  return 'new';
}

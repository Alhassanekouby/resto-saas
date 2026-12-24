import { z } from 'zod';
import { COMPANY_ROLES } from './roles';
import { COUNTRIES } from './countries';

const trimmed = (min: number, max: number) => z.string().trim().min(min).max(max);

/** Code court lisible : lettres majuscules, chiffres et tirets. */
const code = z.string().trim().toUpperCase().regex(/^[A-Z0-9-]{2,12}$/, 'Code invalide (2 à 12 caractères : A-Z, 0-9, -)');

export const createCompanySchema = z.object({
  legalName: trimmed(2, 120),
  commercialName: trimmed(2, 120),
  country: z.string().refine((c) => c in COUNTRIES, 'Pays non pris en charge'),
  /** Identifiant fiscal : NIF en Guinée, NINEA au Sénégal. */
  taxId: z.string().trim(),
  rccm: trimmed(5, 40),
  headOfficeAddress: trimmed(5, 200),
  phone: trimmed(6, 25),
  email: z.string().trim().toLowerCase().email(),
  legalRepresentative: trimmed(2, 120),
  admin: z.object({
    email: z.string().trim().toLowerCase().email(),
    firstName: trimmed(1, 60),
    lastName: trimmed(1, 60),
  }),
}).superRefine((data, ctx) => {
  const country = COUNTRIES[data.country];
  if (country && !country.taxIdPattern.test(data.taxId)) {
    ctx.addIssue({ code: z.ZodIssueCode.custom, path: ['taxId'], message: `${country.taxIdLabel} invalide` });
  }
});
export type CreateCompanyInput = z.infer<typeof createCompanySchema>;

const hhmm = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Heure au format HH:MM');

export const createRestaurantSchema = z.object({
  companyId: z.string().min(1),
  name: trimmed(2, 120),
  code,
  address: trimmed(5, 200),
  phone: trimmed(6, 25),
  email: z.string().trim().toLowerCase().email().optional(),
  cuisineType: trimmed(2, 60).optional(),
  timezone: z.string().optional(),
  capacity: z.number().int().min(0).max(5000).optional(),
  defaultVatRateCode: z.string().default('normal'),
  openingHours: z
    .array(
      z.object({
        day: z.number().int().min(1).max(7), // 1 = lundi ... 7 = dimanche
        opens: hhmm,
        closes: hhmm,
      }),
    )
    .max(21)
    .default([]),
});
export type CreateRestaurantInput = z.infer<typeof createRestaurantSchema>;

export const inviteEmployeeSchema = z.object({
  companyId: z.string().min(1),
  email: z.string().trim().toLowerCase().email(),
  firstName: trimmed(1, 60),
  lastName: trimmed(1, 60),
  phone: trimmed(6, 25).optional(),
  role: z.enum(COMPANY_ROLES),
  restaurantIds: z.array(z.string().min(1)).max(50).default([]),
});
export type InviteEmployeeInput = z.infer<typeof inviteEmployeeSchema>;

export const ORDER_CHANNELS = ['qr', 'waiter', 'kiosk'] as const;

export const createOrderSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  channel: z.enum(ORDER_CHANNELS),
  orderType: z.enum(['dine_in', 'takeaway']),
  tableLabel: z.string().trim().regex(/^[A-Za-z0-9 -]{1,12}$/, 'Table invalide').optional(),
  customerName: z.string().trim().max(60).optional(),
  note: z.string().trim().max(200).optional(),
  /** Clé unique générée par l'application : un double clic ne crée pas deux commandes. */
  idempotencyKey: z.string().regex(/^[A-Za-z0-9_-]{16,64}$/, 'Clé de commande invalide'),
  /** Total affiché au client ; s'il diffère du calcul serveur, la commande est refusée. */
  expectedTotal: z.number().int().min(0).optional(),
  items: z
    .array(
      z.object({
        productId: z.string().min(1),
        quantity: z.number().int().min(1).max(99),
        selections: z
          .array(z.object({ group: z.string().max(60), choices: z.array(z.string().max(60)).max(20) }))
          .max(20)
          .default([]),
        note: z.string().trim().max(140).optional(),
      }),
    )
    .min(1, 'La commande est vide.')
    .max(50),
}).superRefine((d, ctx) => {
  if (d.orderType === 'dine_in' && d.channel !== 'kiosk' && !d.tableLabel) {
    ctx.addIssue({ code: z.ZodIssueCode.custom, path: ['tableLabel'], message: 'Numéro de table requis sur place.' });
  }
});
export type CreateOrderInput = z.infer<typeof createOrderSchema>;

export const updateKitchenTaskSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  taskId: z.string().min(1).max(200),
  action: z.enum(['start', 'done']),
});

export const markOrderServedSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  orderId: z.string().min(1).max(64),
});

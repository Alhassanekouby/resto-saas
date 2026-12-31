import { z } from 'zod';
import { ELECTRONIC_METHODS } from './paymentCatalog';
import { USERNAME_PATTERN } from './credentials';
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
  /** Ville : filtre de la galaxie partenaire. */
  city: trimmed(2, 80).optional(),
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
  /** E-mail, OU identifiant + mot de passe pour un employé sans e-mail. */
  email: z.string().trim().toLowerCase().email().optional(),
  username: z.string().trim().toLowerCase().regex(USERNAME_PATTERN,
    'Identifiant : 3 à 30 caractères (lettres minuscules, chiffres, . _ -).').optional(),
  password: z.string().min(1).max(128).optional(),
  firstName: trimmed(1, 60),
  lastName: trimmed(1, 60),
  phone: trimmed(6, 25).optional(),
  role: z.enum(COMPANY_ROLES),
  restaurantIds: z.array(z.string().min(1)).max(50).default([]),
}).refine((d) => Boolean(d.email) || (Boolean(d.username) && Boolean(d.password)), {
  message: 'Indiquez un e-mail, ou un identifiant et un mot de passe.', path: ['email'],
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
  /** Code promo (client connecté avec un compte). */
  couponCode: z.string().trim().toUpperCase().regex(/^[A-Z0-9-]{3,24}$/, 'Code promo invalide').optional(),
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

// ---------- Sprint 6 — Paiements, caisse, annulations ----------
const ids = {
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
};
const idempotencyKey = z.string().regex(/^[A-Za-z0-9_-]{16,64}$/, 'Clé de paiement invalide');
const amount = z.number().int('Montant entier requis').positive('Montant positif requis').max(1_000_000_000_000);
/** Motif obligatoire pour toute annulation ou tout remboursement (scénarios 19 et 20). */
const reason = z.string().trim().min(3, 'Motif obligatoire (3 caractères minimum).').max(200);

export const openCashSessionSchema = z.object({
  ...ids,
  openingFloat: z.number().int().min(0).max(1_000_000_000_000),
});

export const closeCashSessionSchema = z.object({
  ...ids,
  sessionId: z.string().min(1).max(64),
  countedCash: z.number().int().min(0).max(1_000_000_000_000),
  note: z.string().trim().max(300).optional(),
});

export const recordCashPaymentSchema = z.object({
  ...ids,
  orderId: z.string().min(1).max(64),
  amount,
  /** Somme remise par le client, pour calculer la monnaie. */
  tendered: z.number().int().min(0).max(1_000_000_000_000).optional(),
  /** Pourboire laissé par le client, en plus de l'addition. */
  tip: z.number().int().min(0).max(1_000_000_000_000).default(0),
  idempotencyKey,
});

const electronicMethod = z.enum(ELECTRONIC_METHODS);
/** Téléphone obligatoire pour le mobile money, inutile pour une carte. */
const phoneForMethod = (d: { method: string; phone?: string }) => d.method === 'card' || (d.phone ?? '').length >= 8;

export const initiateMobilePaymentSchema = z.object({
  ...ids,
  orderId: z.string().min(1).max(64),
  amount,
  method: electronicMethod,
  phone: z.string().trim().max(20).optional(),
  /** Pourboire : prélevé en plus du montant de l'addition. */
  tip: z.number().int().min(0).max(1_000_000_000_000).default(0),
  idempotencyKey,
}).refine(phoneForMethod, { message: 'Numéro de téléphone requis pour le mobile money.', path: ['phone'] });

/** Client : paiement en ligne du reste à payer de SA commande. */
export const initiateOnlinePaymentSchema = z.object({
  ...ids,
  orderId: z.string().min(1).max(64),
  method: electronicMethod,
  phone: z.string().trim().max(20).optional(),
  idempotencyKey,
}).refine(phoneForMethod, { message: 'Numéro de téléphone requis pour le mobile money.', path: ['phone'] });

export const paymentOptionsSchema = z.object({ ...ids });

export const savePaymentProvidersSchema = z.object({
  providers: z.record(z.string(), z.object({
    enabled: z.boolean(),
    mode: z.enum(['sandbox', 'live']).default('sandbox'),
  })),
});

export const simulateMobilePaymentSchema = z.object({
  ...ids,
  paymentId: z.string().min(1).max(64),
  outcome: z.enum(['succeeded', 'failed']),
});

export const providerNotificationSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  paymentId: z.string().min(1).max(64),
  providerRef: z.string().min(1).max(100),
  status: z.enum(['succeeded', 'failed']),
  amount: z.number().int().positive(),
});

export const cancelOrderSchema = z.object({
  ...ids,
  orderId: z.string().min(1).max(64),
  reason,
});

export const refundPaymentSchema = z.object({
  ...ids,
  paymentId: z.string().min(1).max(64),
  amount,
  reason,
  idempotencyKey,
});

// Super administrateur : cycle de vie du compte d'une entreprise.
export const manageCompanySchema = z.object({
  companyId: z.string().min(1),
  action: z.enum(['suspend', 'reactivate', 'cancel', 'delete']),
  reason: z.string().trim().min(3, 'Motif obligatoire (3 caractères minimum)').max(300),
  confirmName: z.string().max(200).optional(),
});

const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Date invalide (AAAA-MM-JJ)');

// Tableau de bord : extraction Excel ou PDF.
export const exportDashboardSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  from: day,
  to: day,
  format: z.enum(['xlsx', 'pdf']),
}).refine((d) => d.from <= d.to, { message: 'La date de fin doit suivre la date de début.', path: ['to'] });

// ---------------------------------------------------------------------------
// Fidélité : comptes clients, coupons, parrainage
// ---------------------------------------------------------------------------
const couponCode = z.string().trim().toUpperCase()
  .regex(/^[A-Z0-9-]{3,24}$/, 'Code invalide (3 à 24 lettres, chiffres ou tirets)');
const reward = z.object({
  type: z.enum(['percent', 'fixed']),
  value: z.number().int().min(1).max(100000000),
}).refine((r) => r.type !== 'percent' || r.value <= 100, { message: 'Pourcentage entre 1 et 100' });

export const saveCustomerProfileSchema = z.object({
  companyId: z.string().min(1),
  displayName: z.string().trim().min(2, 'Nom trop court').max(60),
  phone: z.string().trim().max(30).optional(),
  referralCode: couponCode.optional(),
});

export const companyOnlySchema = z.object({ companyId: z.string().min(1) });

export const previewCouponSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  code: couponCode,
  items: z.array(z.object({
    productId: z.string().min(1),
    quantity: z.number().int().min(1).max(99),
    selections: z.array(z.object({ group: z.string().max(60), choices: z.array(z.string().max(60)).max(20) }))
      .max(20).default([]),
  })).min(1).max(50),
});

export const saveCouponSchema = z.object({
  companyId: z.string().min(1),
  couponId: z.string().min(1).max(64).optional(),
  code: couponCode.optional(),
  label: z.string().trim().max(60).optional(),
  type: z.enum(['percent', 'fixed']),
  value: z.number().int().min(1).max(100000000),
  minOrder: z.number().int().min(0).max(100000000).optional(),
  maxDiscount: z.number().int().min(0).max(100000000).optional(),
  validFrom: day.optional(),
  validUntil: day.optional(),
  usageLimit: z.number().int().min(1).max(1000000).optional(),
  perCustomerLimit: z.number().int().min(0).max(1000).default(1),
  customerUid: z.string().min(1).max(128).optional(),
  active: z.boolean().default(true),
})
  .refine((d) => d.type !== 'percent' || d.value <= 100, { message: 'Pourcentage entre 1 et 100', path: ['value'] })
  .refine((d) => !d.validFrom || !d.validUntil || d.validFrom <= d.validUntil,
    { message: 'La date de fin doit suivre la date de début.', path: ['validUntil'] });

export const setCustomerStatusSchema = z.object({
  companyId: z.string().min(1),
  customerUid: z.string().min(1).max(128),
  status: z.enum(['active', 'blocked']),
  reason: z.string().trim().min(3, 'Motif obligatoire (3 caractères minimum)').max(300),
});

export const saveLoyaltySettingsSchema = z.object({
  companyId: z.string().min(1),
  referralEnabled: z.boolean(),
  refereeReward: reward,
  referrerReward: reward,
  rewardMinOrder: z.number().int().min(0).max(100000000).default(0),
  rewardValidityDays: z.number().int().min(1).max(365).default(60),
});

// ---------------------------------------------------------------------------
// Galaxie partenaire (super administrateur) et addition
// ---------------------------------------------------------------------------
export const setPlatformSettingsSchema = z.object({
  marketplaceEnabled: z.boolean(),
});

export const setCompanyMarketplaceSchema = z.object({
  companyId: z.string().min(1),
  listed: z.boolean(),
});

export const issueBillSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  orderId: z.string().min(1).max(64),
});

// ---------------------------------------------------------------------------
// Commission de la plateforme (super administrateur)
// ---------------------------------------------------------------------------
const money = z.number().int().min(0).max(1_000_000_000);
export const saveCommissionSettingsSchema = z.object({
  enabled: z.boolean(),
  percentBp: z.number().int().min(0).max(5000),
  fixedByCurrency: z.record(z.string().regex(/^[A-Z]{3}$/), money).default({}),
  showOnOrders: z.boolean().default(true),
  schedule: z.object({
    frequency: z.enum(['manual', 'weekly', 'monthly']),
    weekday: z.number().int().min(1).max(7).default(1),
    monthDay: z.number().int().min(1).max(28).default(1),
    dueDays: z.number().int().min(0).max(90).default(7),
  }),
});

export const setCompanyCommissionSchema = z.object({
  companyId: z.string().min(1),
  mode: z.enum(['default', 'custom', 'exempt']),
  percentBp: z.number().int().min(0).max(5000).optional(),
  fixed: money.optional(),
});

export const createRemittanceSchema = z.object({
  companyId: z.string().min(1),
  /** Commissions perçues jusqu'à ce jour inclus. */
  upTo: day,
  dueDays: z.number().int().min(0).max(90).optional(),
  note: z.string().trim().max(300).optional(),
});

export const remittanceActionSchema = z.object({
  remittanceId: z.string().min(1).max(128),
  method: z.string().trim().max(60).optional(),
  reference: z.string().trim().max(120).optional(),
  note: z.string().trim().max(300).optional(),
});

export const cancelRemittanceSchema = z.object({
  remittanceId: z.string().min(1).max(128),
  reason: z.string().trim().min(3, 'Motif obligatoire (3 caractères minimum)').max(300),
});

export const waiveCommissionSchema = z.object({
  commissionId: z.string().min(1).max(128),
  reason: z.string().trim().min(3, 'Motif obligatoire (3 caractères minimum)').max(300),
});

export const exportCommissionsSchema = z.object({
  from: day,
  to: day,
  companyId: z.string().min(1).optional(),
  format: z.enum(['xlsx', 'pdf']),
}).refine((d) => d.from <= d.to, { message: 'La date de fin doit suivre la date de début.', path: ['to'] });

export const remittanceTrackingSchema = z.object({
  from: day,
  to: day,
  companyId: z.string().min(1).optional(),
  status: z.enum(['all', 'paid', 'pending', 'late', 'cancelled']).default('all'),
  format: z.enum(['json', 'xlsx', 'pdf']).default('json'),
}).refine((d) => d.from <= d.to, { message: 'La date de fin doit suivre la date de début.', path: ['to'] });

export const revealCustomerContactSchema = z.object({
  companyId: z.string().min(1),
  customerUid: z.string().min(1).max(128),
});

export const sendOrderMessageSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  orderId: z.string().min(1).max(64),
  text: z.string().trim().min(1, 'Message vide.').max(1000, 'Message trop long (1000 caractères maximum).'),
});

export const listOrderMessagesSchema = z.object({
  companyId: z.string().min(1),
  restaurantId: z.string().min(1),
  orderId: z.string().min(1).max(64),
});

export const setUserCredentialsSchema = z.object({
  targetUid: z.string().min(1).max(128),
  /** Nouvel e-mail de connexion, ou nouvel identifiant (employé sans e-mail). */
  email: z.string().trim().toLowerCase().email().optional(),
  username: z.string().trim().toLowerCase().regex(USERNAME_PATTERN,
    'Identifiant : 3 à 30 caractères (lettres minuscules, chiffres, . _ -).').optional(),
  password: z.string().min(1).max(128).optional(),
  /** Obliger la personne à choisir son propre mot de passe à la connexion. */
  mustChangePassword: z.boolean().default(true),
}).refine((d) => !(d.email && d.username), { message: 'E-mail OU identifiant, pas les deux.', path: ['username'] })
  .refine((d) => Boolean(d.email || d.username || d.password), { message: 'Rien à modifier.', path: ['password'] });

export const companyAccountsSchema = z.object({ companyId: z.string().min(1) });

const directProvider = z.enum(['orange_money', 'wave', 'mtn_momo']);

export const merchantAccountRefSchema = z.object({ ...ids, provider: directProvider });

export const saveMerchantAccountSchema = z.object({
  ...ids,
  provider: directProvider,
  mode: z.enum(['sandbox', 'live']).default('sandbox'),
  enabled: z.boolean().default(true),
  /** Champ secret vide = valeur précédente conservée. */
  fields: z.record(z.string(), z.string().max(500)).default({}),
});

export const checkPaymentStatusSchema = z.object({ ...ids, paymentId: z.string().min(1).max(64) });

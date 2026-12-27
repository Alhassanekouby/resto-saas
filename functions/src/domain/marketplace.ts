/**
 * Galaxie partenaire : annuaire public de tous les restaurants de la
 * plateforme (localisation, contacts, commande en ligne), activé par le
 * super administrateur. Une fiche publique par établissement ouvert, dans
 * marketplace/{entreprise}_{établissement}, reconstruite à chaque changement.
 */
import { COUNTRIES } from './countries';

export interface MarketplaceEntry {
  companyId: string;
  restaurantId: string;
  name: string;
  companyName: string;
  city: string | null;
  /** Ville sans accents ni majuscules : filtre et tri. */
  cityKey: string | null;
  address: string | null;
  phone: string | null;
  email: string | null;
  country: string | null;
  currency: string | null;
  cuisineType: string | null;
  gps: { lat: number; lng: number } | null;
  logoUrl: string | null;
  /** Visible du public : entreprise active et incluse, établissement ouvert. */
  listed: boolean;
}

export function entryId(companyId: string, restaurantId: string): string {
  return `${companyId}_${restaurantId}`;
}

export function cityKey(city: unknown): string | null {
  if (typeof city !== 'string' || !city.trim()) return null;
  return city.trim().normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ');
}

const str = (v: unknown): string | null => (typeof v === 'string' && v.trim() ? v.trim() : null);

function gpsOf(v: unknown): { lat: number; lng: number } | null {
  const g = v as { lat?: unknown; lng?: unknown } | null | undefined;
  if (!g || typeof g.lat !== 'number' || typeof g.lng !== 'number') return null;
  if (Math.abs(g.lat) > 90 || Math.abs(g.lng) > 180) return null;
  return { lat: g.lat, lng: g.lng };
}

/** Fiche publique d'un établissement, ou null s'il ne doit pas figurer. */
export function buildEntry(
  companyId: string,
  restaurantId: string,
  company: Record<string, unknown> | undefined,
  restaurant: Record<string, unknown> | undefined,
): MarketplaceEntry | null {
  if (!company || !restaurant) return null;
  if (company.status === 'deleted') return null;
  const country = str(company.country);
  return {
    companyId,
    restaurantId,
    name: str(restaurant.name) ?? '',
    companyName: str(company.commercialName) ?? '',
    city: str(restaurant.city),
    cityKey: cityKey(restaurant.city),
    address: str(restaurant.address),
    phone: str(restaurant.phone),
    email: str(restaurant.email),
    country,
    currency: str(restaurant.currency) ?? (country ? COUNTRIES[country]?.currency ?? null : null),
    cuisineType: str(restaurant.cuisineType),
    gps: gpsOf(restaurant.gps),
    logoUrl: str(restaurant.logoUrl),
    listed: company.status === 'active'
      && company.marketplaceListed !== false
      && restaurant.status === 'active',
  };
}

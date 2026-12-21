import { setGlobalOptions } from 'firebase-functions/v2';

// Région la plus proche du Sénégal disponible, cohérente avec Firestore.
setGlobalOptions({ region: 'europe-west1', maxInstances: 10 });

export { createCompany } from './handlers/createCompany';
export { createRestaurant } from './handlers/createRestaurant';
export { inviteEmployee } from './handlers/inviteEmployee';

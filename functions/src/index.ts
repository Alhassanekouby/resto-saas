import { setGlobalOptions } from 'firebase-functions/v2';

// Région européenne la plus proche de l'Afrique de l'Ouest, cohérente avec Firestore.
setGlobalOptions({ region: 'europe-west1', maxInstances: 10 });

export { createCompany } from './handlers/createCompany';
export { createRestaurant } from './handlers/createRestaurant';
export { inviteEmployee } from './handlers/inviteEmployee';
export { createOrder } from './handlers/createOrder';
export { updateKitchenTask } from './handlers/updateKitchenTask';
export { markOrderServed } from './handlers/markOrderServed';
export { openCashSession, closeCashSession } from './handlers/cashSession';
export { recordCashPayment, initiateMobilePayment, simulateMobilePayment, paymentWebhook } from './handlers/payments';
export { cancelOrder } from './handlers/cancelOrder';
export { refundPayment } from './handlers/refundPayment';

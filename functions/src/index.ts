import { setGlobalOptions } from 'firebase-functions/v2';

// Région européenne la plus proche de l'Afrique de l'Ouest, cohérente avec Firestore.
setGlobalOptions({ region: 'europe-west1', maxInstances: 10 });

export { createCompany } from './handlers/createCompany';
export { manageCompany } from './handlers/manageCompany';
export { exportDashboard } from './handlers/exportDashboard';
export {
  saveCustomerProfile, customerAccount, deleteCustomerAccount, previewCoupon,
  saveCoupon, setCustomerStatus, saveLoyaltySettings,
} from './handlers/loyalty';
export { onOrderUpdated } from './handlers/orderEvents';
export { issueBill } from './handlers/issueBill';
export {
  saveCommissionSettings, setCompanyCommission, createRemittance, runRemittanceCycle, scheduledRemittances,
  declareRemittancePayment, confirmRemittance, cancelRemittance, waiveCommission, exportCommissions, onCommissionWritten, remittanceTrackingReport, commissionBalance,
} from './handlers/commission';
export {
  onRestaurantWritten, onCompanyUpdated, setPlatformSettings, setCompanyMarketplace,
} from './handlers/marketplace';
export { createRestaurant } from './handlers/createRestaurant';
export { inviteEmployee } from './handlers/inviteEmployee';
export { createOrder } from './handlers/createOrder';
export { updateKitchenTask } from './handlers/updateKitchenTask';
export { markOrderServed } from './handlers/markOrderServed';
export { openCashSession, closeCashSession } from './handlers/cashSession';
export {
  recordCashPayment, initiateMobilePayment, simulateMobilePayment, paymentWebhook,
  initiateOnlinePayment, paymentOptions, paymentProviderWebhook, paymentProvidersStatus, savePaymentProviders,
  checkPaymentStatus,
} from './handlers/payments';
export { cancelOrder } from './handlers/cancelOrder';
export { refundPayment } from './handlers/refundPayment';

export { revealCustomerContact, encryptExistingData } from './handlers/security';
export { sendOrderMessage, listOrderMessages } from './handlers/chat';
export { setUserCredentials, passwordChanged, companyAccounts } from './handlers/credentials';
export {
  listMerchantAccounts, saveMerchantAccount, testMerchantAccount, deleteMerchantAccount,
} from './handlers/merchantAccounts';

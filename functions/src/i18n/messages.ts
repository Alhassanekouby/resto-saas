/**
 * Traductions des messages renvoyés par les Cloud Functions.
 * Clé : le message français du code ; {0}, {1}… = valeurs variables.
 */
export const MESSAGES: Record<string, { en: string; es: string; pt: string }> = {
  "{0} invalide": {
    "en": "Invalid {0}",
    "es": "{0} no válido",
    "pt": "{0} inválido"
  },
  "{0} paiement(s) mobile money en attente : attendez leur confirmation ou leur échec.": {
    "en": "{0} mobile money payment(s) pending: wait for them to be confirmed or to fail.",
    "es": "{0} pago(s) con dinero móvil pendiente(s): espere su confirmación o su fallo.",
    "pt": "{0} pagamento(s) com dinheiro móvel pendente(s): aguarde a confirmação ou a falha."
  },
  "Action « {0} » impossible depuis l'état « {1} ».": {
    "en": "Action \"{0}\" is not possible from status \"{1}\".",
    "es": "Acción «{0}» imposible desde el estado «{1}».",
    "pt": "Ação «{0}» impossível a partir do estado «{1}»."
  },
  "Aucun rôle attribué à ce compte.": {
    "en": "No role assigned to this account.",
    "es": "Ningún rol asignado a esta cuenta.",
    "pt": "Nenhuma função atribuída a esta conta."
  },
  "Aucune caisse ouverte. Ouvrez la caisse avant d'encaisser.": {
    "en": "No register open. Open the register before collecting payments.",
    "es": "Ninguna caja abierta. Abra la caja antes de cobrar.",
    "pt": "Nenhum caixa aberto. Abra o caixa antes de receber."
  },
  "Ce compte est un compte éditeur.": {
    "en": "This is a platform account.",
    "es": "Esta cuenta es una cuenta del editor.",
    "pt": "Esta conta é uma conta do editor."
  },
  "Ce rôle doit être rattaché à au moins un établissement.": {
    "en": "This role must be linked to at least one restaurant.",
    "es": "Este rol debe estar vinculado al menos a un establecimiento.",
    "pt": "Esta função deve estar ligada a pelo menos um estabelecimento."
  },
  "Cet établissement ne prend pas de commandes.": {
    "en": "This restaurant is not taking orders.",
    "es": "Este establecimiento no acepta pedidos.",
    "pt": "Este estabelecimento não está a aceitar pedidos."
  },
  "Cette adresse e-mail est déjà rattachée à une autre entreprise.": {
    "en": "This email address is already linked to another company.",
    "es": "Esta dirección de correo ya está vinculada a otra empresa.",
    "pt": "Este endereço de e-mail já está ligado a outra empresa."
  },
  "Cette caisse est déjà clôturée.": {
    "en": "This register is already closed.",
    "es": "Esta caja ya está cerrada.",
    "pt": "Este caixa já está encerrado."
  },
  "Cette commande a été annulée.": {
    "en": "This order has been cancelled.",
    "es": "Este pedido ha sido cancelado.",
    "pt": "Este pedido foi cancelado."
  },
  "Cette commande est annulée.": {
    "en": "This order is cancelled.",
    "es": "Este pedido está cancelado.",
    "pt": "Este pedido está cancelado."
  },
  "Cette commande est déjà entièrement payée.": {
    "en": "This order is already fully paid.",
    "es": "Este pedido ya está totalmente pagado.",
    "pt": "Este pedido já está totalmente pago."
  },
  "Cette commande existe déjà.": {
    "en": "This order already exists.",
    "es": "Este pedido ya existe.",
    "pt": "Este pedido já existe."
  },
  "Cette commande ne peut plus être annulée.": {
    "en": "This order can no longer be cancelled.",
    "es": "Este pedido ya no se puede cancelar.",
    "pt": "Este pedido já não pode ser cancelado."
  },
  "Cette entreprise est suspendue.": {
    "en": "This company is suspended.",
    "es": "Esta empresa está suspendida.",
    "pt": "Esta empresa está suspensa."
  },
  "Choix en double dans « {0} ».": {
    "en": "Duplicate choice in \"{0}\".",
    "es": "Opción repetida en «{0}».",
    "pt": "Escolha repetida em «{0}»."
  },
  "Clé de commande invalide": {
    "en": "Invalid order key",
    "es": "Clave de pedido no válida",
    "pt": "Chave de pedido inválida"
  },
  "Clé de paiement invalide": {
    "en": "Invalid payment key",
    "es": "Clave de pago no válida",
    "pt": "Chave de pagamento inválida"
  },
  "Code invalide (2 à 12 caractères : A-Z, 0-9, -)": {
    "en": "Invalid code (2 to 12 characters: A-Z, 0-9, -)",
    "es": "Código no válido (de 2 a 12 caracteres: A-Z, 0-9, -)",
    "pt": "Código inválido (2 a 12 caracteres: A-Z, 0-9, -)"
  },
  "Commande déjà encaissée : remboursez d'abord le client.": {
    "en": "Order already paid: refund the customer first.",
    "es": "Pedido ya cobrado: reembolse primero al cliente.",
    "pt": "Pedido já recebido: reembolse primeiro o cliente."
  },
  "Commande en préparation : un responsable doit l'annuler.": {
    "en": "Order being prepared: a manager must cancel it.",
    "es": "Pedido en preparación: un responsable debe cancelarlo.",
    "pt": "Pedido em preparação: um responsável deve cancelá-lo."
  },
  "Commande introuvable.": {
    "en": "Order not found.",
    "es": "Pedido no encontrado.",
    "pt": "Pedido não encontrado."
  },
  "Connexion requise.": {
    "en": "Sign-in required.",
    "es": "Debe iniciar sesión.",
    "pt": "É necessário iniciar sessão."
  },
  "Données invalides.": {
    "en": "Invalid data.",
    "es": "Datos no válidos.",
    "pt": "Dados inválidos."
  },
  "Entreprise introuvable.": {
    "en": "Company not found.",
    "es": "Empresa no encontrada.",
    "pt": "Empresa não encontrada."
  },
  "Fuseau horaire inconnu : {0}": {
    "en": "Unknown time zone: {0}",
    "es": "Zona horaria desconocida: {0}",
    "pt": "Fuso horário desconhecido: {0}"
  },
  "Heure au format HH:MM": {
    "en": "Time in HH:MM format",
    "es": "Hora en formato HH:MM",
    "pt": "Hora no formato HH:MM"
  },
  "La commande est vide.": {
    "en": "The order is empty.",
    "es": "El pedido está vacío.",
    "pt": "O pedido está vazio."
  },
  "La notification ne correspond pas au paiement.": {
    "en": "The notification does not match the payment.",
    "es": "La notificación no corresponde al pago.",
    "pt": "A notificação não corresponde ao pagamento."
  },
  "La session de caisse n'est plus ouverte.": {
    "en": "The cash session is no longer open.",
    "es": "La sesión de caja ya no está abierta.",
    "pt": "A sessão de caixa já não está aberta."
  },
  "Le choix « {0} » n'est pas disponible.": {
    "en": "Choice \"{0}\" is not available.",
    "es": "La opción «{0}» no está disponible.",
    "pt": "A escolha «{0}» não está disponível."
  },
  "Le code {0} est déjà utilisé.": {
    "en": "Code {0} is already in use.",
    "es": "El código {0} ya está en uso.",
    "pt": "O código {0} já está a ser utilizado."
  },
  "Le montant compté doit être un entier positif ou nul.": {
    "en": "The counted amount must be a whole number of zero or more.",
    "es": "El importe contado debe ser un entero positivo o cero.",
    "pt": "O valor contado deve ser um número inteiro positivo ou zero."
  },
  "Le montant doit être un entier positif.": {
    "en": "The amount must be a positive whole number.",
    "es": "El importe debe ser un entero positivo.",
    "pt": "O valor deve ser um número inteiro positivo."
  },
  "Le montant du remboursement doit être un entier positif.": {
    "en": "The refund amount must be a positive whole number.",
    "es": "El importe del reembolso debe ser un entero positivo.",
    "pt": "O valor do reembolso deve ser um número inteiro positivo."
  },
  "Le montant dépasse le reste à payer ({0}).": {
    "en": "The amount exceeds the balance due ({0}).",
    "es": "El importe supera el resto por pagar ({0}).",
    "pt": "O valor ultrapassa o restante a pagar ({0})."
  },
  "Le montant reçu est inférieur au montant à payer.": {
    "en": "The amount received is less than the amount due.",
    "es": "El importe recibido es inferior al importe a pagar.",
    "pt": "O valor recebido é inferior ao valor a pagar."
  },
  "Le paiement mobile money n'est pas encore activé.": {
    "en": "Mobile money payment is not enabled yet.",
    "es": "El pago con dinero móvil aún no está activado.",
    "pt": "O pagamento com dinheiro móvel ainda não está ativado."
  },
  "Le prestataire n'a pas répondu. Le paiement est annulé, réessayez.": {
    "en": "The provider did not respond. The payment is cancelled, please try again.",
    "es": "El proveedor no respondió. El pago se ha cancelado, inténtelo de nuevo.",
    "pt": "O prestador não respondeu. O pagamento foi cancelado, tente novamente."
  },
  "Les prix du menu ont changé. Vérifiez votre panier.": {
    "en": "Menu prices have changed. Please check your cart.",
    "es": "Los precios del menú han cambiado. Revise su carrito.",
    "pt": "Os preços do menu mudaram. Verifique o seu carrinho."
  },
  "Montant entier requis": {
    "en": "Whole amount required",
    "es": "Se requiere un importe entero",
    "pt": "É necessário um valor inteiro"
  },
  "Montant positif requis": {
    "en": "Positive amount required",
    "es": "Se requiere un importe positivo",
    "pt": "É necessário um valor positivo"
  },
  "Motif obligatoire (3 caractères minimum).": {
    "en": "Reason required (at least 3 characters).",
    "es": "Motivo obligatorio (mínimo 3 caracteres).",
    "pt": "Motivo obrigatório (mínimo 3 caracteres)."
  },
  "Notification illisible.": {
    "en": "Unreadable notification.",
    "es": "Notificación ilegible.",
    "pt": "Notificação ilegível."
  },
  "Numéro de table requis sur place.": {
    "en": "Table number required for eat-in.",
    "es": "Número de mesa obligatorio para comer aquí.",
    "pt": "Número da mesa obrigatório para comer aqui."
  },
  "Numéro de téléphone invalide.": {
    "en": "Invalid phone number.",
    "es": "Número de teléfono no válido.",
    "pt": "Número de telefone inválido."
  },
  "Option « {0} » inconnue pour « {1} ».": {
    "en": "Unknown option \"{0}\" for \"{1}\".",
    "es": "Opción «{0}» desconocida para «{1}».",
    "pt": "Opção «{0}» desconhecida para «{1}»."
  },
  "Paiement inconnu.": {
    "en": "Unknown payment.",
    "es": "Pago desconocido.",
    "pt": "Pagamento desconhecido."
  },
  "Paiement introuvable.": {
    "en": "Payment not found.",
    "es": "Pago no encontrado.",
    "pt": "Pagamento não encontrado."
  },
  "Pays non pris en charge": {
    "en": "Country not supported",
    "es": "País no admitido",
    "pt": "País não suportado"
  },
  "Pays non pris en charge : {0}": {
    "en": "Country not supported: {0}",
    "es": "País no admitido: {0}",
    "pt": "País não suportado: {0}"
  },
  "Quantité invalide pour « {0} » (maximum {1}).": {
    "en": "Invalid quantity for \"{0}\" (maximum {1}).",
    "es": "Cantidad no válida para «{0}» (máximo {1}).",
    "pt": "Quantidade inválida para «{0}» (máximo {1})."
  },
  "Remboursement maximum : {0}.": {
    "en": "Maximum refund: {0}.",
    "es": "Reembolso máximo: {0}.",
    "pt": "Reembolso máximo: {0}."
  },
  "Session de caisse introuvable.": {
    "en": "Cash session not found.",
    "es": "Sesión de caja no encontrada.",
    "pt": "Sessão de caixa não encontrada."
  },
  "Session expirée, rechargez la page.": {
    "en": "Session expired, please reload the page.",
    "es": "Sesión caducada, recargue la página.",
    "pt": "Sessão expirada, recarregue a página."
  },
  "Seul le super administrateur peut créer une entreprise.": {
    "en": "Only the super administrator can create a company.",
    "es": "Solo el superadministrador puede crear una empresa.",
    "pt": "Só o superadministrador pode criar uma empresa."
  },
  "Seul un paiement encaissé peut être remboursé.": {
    "en": "Only a collected payment can be refunded.",
    "es": "Solo se puede reembolsar un pago cobrado.",
    "pt": "Só um pagamento recebido pode ser reembolsado."
  },
  "Seul un responsable peut effectuer un remboursement.": {
    "en": "Only a manager can issue a refund.",
    "es": "Solo un responsable puede hacer un reembolso.",
    "pt": "Só um responsável pode fazer um reembolso."
  },
  "Seule une commande prête peut être remise au client.": {
    "en": "Only a ready order can be handed to the customer.",
    "es": "Solo un pedido listo puede entregarse al cliente.",
    "pt": "Só um pedido pronto pode ser entregue ao cliente."
  },
  "Seuls l'administrateur et le propriétaire peuvent créer un établissement.": {
    "en": "Only the administrator and the owner can create a restaurant.",
    "es": "Solo el administrador y el propietario pueden crear un establecimiento.",
    "pt": "Só o administrador e o proprietário podem criar um estabelecimento."
  },
  "Simulation : validez ou refusez le paiement depuis l'écran caisse.": {
    "en": "Simulation: approve or decline the payment from the register screen.",
    "es": "Simulación: apruebe o rechace el pago desde la pantalla de caja.",
    "pt": "Simulação: aprove ou recuse o pagamento no ecrã do caixa."
  },
  "Simulation disponible uniquement en développement.": {
    "en": "Simulation available in development only.",
    "es": "Simulación disponible solo en desarrollo.",
    "pt": "Simulação disponível apenas em desenvolvimento."
  },
  "Table invalide": {
    "en": "Invalid table",
    "es": "Mesa no válida",
    "pt": "Mesa inválida"
  },
  "Taux de TVA inconnu : {0}": {
    "en": "Unknown VAT rate: {0}",
    "es": "Tipo de IVA desconocido: {0}",
    "pt": "Taxa de IVA desconhecida: {0}"
  },
  "Taux de TVA inconnu pour « {0} ».": {
    "en": "Unknown VAT rate for \"{0}\".",
    "es": "Tipo de IVA desconocido para «{0}».",
    "pt": "Taxa de IVA desconhecida para «{0}»."
  },
  "Ticket introuvable.": {
    "en": "Ticket not found.",
    "es": "Ticket no encontrado.",
    "pt": "Ticket não encontrado."
  },
  "Un gérant ne peut affecter que ses propres établissements.": {
    "en": "A manager can only assign their own restaurants.",
    "es": "Un gerente solo puede asignar sus propios establecimientos.",
    "pt": "Um gerente só pode atribuir os seus próprios estabelecimentos."
  },
  "Un paiement mobile money est en attente sur cette commande.": {
    "en": "A mobile money payment is pending on this order.",
    "es": "Hay un pago con dinero móvil pendiente en este pedido.",
    "pt": "Há um pagamento com dinheiro móvel pendente neste pedido."
  },
  "Un produit de votre panier n'existe plus.": {
    "en": "A product in your cart no longer exists.",
    "es": "Un producto de su carrito ya no existe.",
    "pt": "Um produto do seu carrinho já não existe."
  },
  "Une caisse est déjà ouverte.": {
    "en": "A register is already open.",
    "es": "Ya hay una caja abierta.",
    "pt": "Já há um caixa aberto."
  },
  "Une entreprise avec ce {0} existe déjà.": {
    "en": "A company with this {0} already exists.",
    "es": "Ya existe una empresa con este {0}.",
    "pt": "Já existe uma empresa com este {0}."
  },
  "Votre rôle ne permet pas cette action.": {
    "en": "Your role does not allow this action.",
    "es": "Su rol no permite esta acción.",
    "pt": "A sua função não permite esta ação."
  },
  "Votre rôle ne permet pas d'attribuer le rôle « {0} ».": {
    "en": "Your role does not allow assigning the role \"{0}\".",
    "es": "Su rol no permite asignar el rol «{0}».",
    "pt": "A sua função não permite atribuir a função «{0}»."
  },
  "Votre rôle ne permet pas d'annuler une commande.": {
    "en": "Your role does not allow cancelling an order.",
    "es": "Su rol no permite cancelar un pedido.",
    "pt": "A sua função não permite cancelar um pedido."
  },
  "Votre rôle ne permet pas d'inviter des employés.": {
    "en": "Your role does not allow inviting employees.",
    "es": "Su rol no permite invitar a empleados.",
    "pt": "A sua função não permite convidar funcionários."
  },
  "Vous n'appartenez pas à cette entreprise.": {
    "en": "You do not belong to this company.",
    "es": "Usted no pertenece a esta empresa.",
    "pt": "Não pertence a esta empresa."
  },
  "Vous n'avez pas accès à cet établissement.": {
    "en": "You do not have access to this restaurant.",
    "es": "No tiene acceso a este establecimiento.",
    "pt": "Não tem acesso a este estabelecimento."
  },
  "Vous ne pouvez pas modifier votre propre rôle.": {
    "en": "You cannot change your own role.",
    "es": "No puede modificar su propio rol.",
    "pt": "Não pode alterar a sua própria função."
  },
  "Vous ne pouvez pas saisir de commande pour cet établissement.": {
    "en": "You cannot enter orders for this restaurant.",
    "es": "No puede registrar pedidos para este establecimiento.",
    "pt": "Não pode registar pedidos para este estabelecimento."
  },
  "« {0} » : choisissez {1} option(s) dans « {2} ».": {
    "en": "\"{0}\": choose {1} option(s) in \"{2}\".",
    "es": "«{0}»: elija {1} opción(es) en «{2}».",
    "pt": "«{0}»: escolha {1} opção(ões) em «{2}»."
  },
  "« {0} » : choisissez entre {1} et {2} option(s) dans « {3} ».": {
    "en": "\"{0}\": choose between {1} and {2} option(s) in \"{3}\".",
    "es": "«{0}»: elija entre {1} y {2} opción(es) en «{3}».",
    "pt": "«{0}»: escolha entre {1} e {2} opção(ões) em «{3}»."
  },
  "« {0} » n'est plus disponible.": {
    "en": "\"{0}\" is no longer available.",
    "es": "«{0}» ya no está disponible.",
    "pt": "«{0}» já não está disponível."
  },
  "Établissement introuvable.": {
    "en": "Restaurant not found.",
    "es": "Establecimiento no encontrado.",
    "pt": "Estabelecimento não encontrado."
  },
  "Établissement(s) introuvable(s) : {0}": {
    "en": "Restaurant(s) not found: {0}",
    "es": "Establecimiento(s) no encontrado(s): {0}",
    "pt": "Estabelecimento(s) não encontrado(s): {0}"
  },
  "Un ticket ne peut être émis que pour une commande entièrement payée.": {
    "en": "A receipt can only be issued for a fully paid order.",
    "es": "Solo se puede emitir un ticket para un pedido totalmente pagado.",
    "pt": "Só pode ser emitido um recibo para um pedido totalmente pago."
  },
  "Ce compte a été supprimé.": {
    "en": "This account has been deleted.",
    "es": "Esta cuenta ha sido eliminada.",
    "pt": "Esta conta foi eliminada."
  },
  "Ce compte est déjà suspendu.": {
    "en": "This account is already suspended.",
    "es": "Esta cuenta ya está suspendida.",
    "pt": "Esta conta já está suspensa."
  },
  "Ce compte est déjà actif.": {
    "en": "This account is already active.",
    "es": "Esta cuenta ya está activa.",
    "pt": "Esta conta já está ativa."
  },
  "Cet abonnement est déjà résilié.": {
    "en": "This subscription is already cancelled.",
    "es": "Esta suscripción ya está rescindida.",
    "pt": "Esta assinatura já está rescindida."
  },
  "Le nom saisi ne correspond pas au nom commercial de l'entreprise.": {
    "en": "The name entered does not match the company's trade name.",
    "es": "El nombre introducido no coincide con el nombre comercial de la empresa.",
    "pt": "O nome introduzido não corresponde ao nome comercial da empresa."
  },
  "Seuls la direction et le gérant de l'établissement voient le tableau de bord.": {
    "en": "Only management and the restaurant manager can see the dashboard.",
    "es": "Solo la dirección y el gerente del establecimiento ven el panel de control.",
    "pt": "Só a direção e o gerente do estabelecimento veem o painel de controlo."
  },
  "Période trop longue (366 jours au maximum).": {
    "en": "Period too long (366 days maximum).",
    "es": "Periodo demasiado largo (366 días como máximo).",
    "pt": "Período demasiado longo (366 dias no máximo)."
  },
  "La date de fin doit suivre la date de début.": {
    "en": "The end date must come after the start date.",
    "es": "La fecha de fin debe ser posterior a la de inicio.",
    "pt": "A data de fim deve ser posterior à data de início."
  },
  "Motif obligatoire (3 caractères minimum)": {
    "en": "Reason required (3 characters minimum)",
    "es": "Motivo obligatorio (3 caracteres como mínimo)",
    "pt": "Motivo obrigatório (3 caracteres no mínimo)"
  },
  "Date invalide (AAAA-MM-JJ)": {
    "en": "Invalid date (YYYY-MM-DD)",
    "es": "Fecha no válida (AAAA-MM-DD)",
    "pt": "Data inválida (AAAA-MM-DD)"
  },
  "Créez un compte ou connectez-vous pour accéder à cet espace.": {
    "en": "Create an account or sign in to access this area.",
    "es": "Cree una cuenta o inicie sesión para acceder a este espacio.",
    "pt": "Crie uma conta ou inicie sessão para aceder a este espaço."
  },
  "Cet établissement n'accepte pas de comptes clients pour le moment.": {
    "en": "This restaurant does not accept customer accounts at the moment.",
    "es": "Este establecimiento no acepta cuentas de cliente por el momento.",
    "pt": "Este estabelecimento não aceita contas de cliente de momento."
  },
  "Le parrainage n'est pas proposé par cet établissement.": {
    "en": "This restaurant does not offer referrals.",
    "es": "Este establecimiento no ofrece apadrinamiento.",
    "pt": "Este estabelecimento não oferece apadrinhamento."
  },
  "Code de parrainage inconnu.": {
    "en": "Unknown referral code.",
    "es": "Código de apadrinamiento desconocido.",
    "pt": "Código de apadrinhamento desconhecido."
  },
  "Vous ne pouvez pas utiliser votre propre code.": {
    "en": "You cannot use your own code.",
    "es": "No puede usar su propio código.",
    "pt": "Não pode usar o seu próprio código."
  },
  "Ce code de parrainage n'est plus actif.": {
    "en": "This referral code is no longer active.",
    "es": "Este código de apadrinamiento ya no está activo.",
    "pt": "Este código de apadrinhamento já não está ativo."
  },
  "Complétez votre profil client pour utiliser un code promo.": {
    "en": "Complete your customer profile to use a promo code.",
    "es": "Complete su perfil de cliente para usar un código promocional.",
    "pt": "Complete o seu perfil de cliente para usar um código promocional."
  },
  "Les avantages de votre compte client sont suspendus.": {
    "en": "Your customer account benefits are suspended.",
    "es": "Las ventajas de su cuenta de cliente están suspendidas.",
    "pt": "As vantagens da sua conta de cliente estão suspensas."
  },
  "Connectez-vous à votre compte client pour utiliser un code promo.": {
    "en": "Sign in to your customer account to use a promo code.",
    "es": "Inicie sesión en su cuenta de cliente para usar un código promocional.",
    "pt": "Inicie sessão na sua conta de cliente para usar um código promocional."
  },
  "Code promo inconnu.": {
    "en": "Unknown promo code.",
    "es": "Código promocional desconocido.",
    "pt": "Código promocional desconhecido."
  },
  "Ce code promo n'est plus actif.": {
    "en": "This promo code is no longer active.",
    "es": "Este código promocional ya no está activo.",
    "pt": "Este código promocional já não está ativo."
  },
  "Ce code promo est réservé à un autre client.": {
    "en": "This promo code is reserved for another customer.",
    "es": "Este código promocional está reservado a otro cliente.",
    "pt": "Este código promocional está reservado a outro cliente."
  },
  "Ce code promo n'est pas encore valable.": {
    "en": "This promo code is not valid yet.",
    "es": "Este código promocional todavía no es válido.",
    "pt": "Este código promocional ainda não é válido."
  },
  "Ce code promo a expiré.": {
    "en": "This promo code has expired.",
    "es": "Este código promocional ha caducado.",
    "pt": "Este código promocional expirou."
  },
  "Ce code promo a atteint son nombre maximal d'utilisations.": {
    "en": "This promo code has reached its maximum number of uses.",
    "es": "Este código promocional ha alcanzado su número máximo de usos.",
    "pt": "Este código promocional atingiu o número máximo de utilizações."
  },
  "Vous avez déjà utilisé ce code promo.": {
    "en": "You have already used this promo code.",
    "es": "Ya ha usado este código promocional.",
    "pt": "Já utilizou este código promocional."
  },
  "Commande minimum pour ce code : {0}.": {
    "en": "Minimum order for this code: {0}.",
    "es": "Pedido mínimo para este código: {0}.",
    "pt": "Pedido mínimo para este código: {0}."
  },
  "Ce code promo ne donne aucune réduction sur cette commande.": {
    "en": "This promo code gives no discount on this order.",
    "es": "Este código promocional no da ningún descuento en este pedido.",
    "pt": "Este código promocional não dá desconto neste pedido."
  },
  "Coupon introuvable.": {
    "en": "Coupon not found.",
    "es": "Cupón no encontrado.",
    "pt": "Cupão não encontrado."
  },
  "Le code d'un coupon ne se modifie pas.": {
    "en": "A coupon's code cannot be changed.",
    "es": "El código de un cupón no se puede modificar.",
    "pt": "O código de um cupão não pode ser alterado."
  },
  "Ce coupon a déjà servi : son type et sa valeur ne changent plus.": {
    "en": "This coupon has already been used: its type and value can no longer change.",
    "es": "Este cupón ya se ha usado: su tipo y valor ya no cambian.",
    "pt": "Este cupão já foi usado: o tipo e o valor já não mudam."
  },
  "Client introuvable.": {
    "en": "Customer not found.",
    "es": "Cliente no encontrado.",
    "pt": "Cliente não encontrado."
  },
  "Ce code existe déjà. Choisissez-en un autre.": {
    "en": "This code already exists. Choose another one.",
    "es": "Este código ya existe. Elija otro.",
    "pt": "Este código já existe. Escolha outro."
  },
  "Réessayez dans un instant.": {
    "en": "Try again in a moment.",
    "es": "Vuelva a intentarlo en un momento.",
    "pt": "Tente novamente dentro de instantes."
  },
  "Seuls l'administrateur et le propriétaire gèrent les coupons et les clients.": {
    "en": "Only the administrator and the owner manage coupons and customers.",
    "es": "Solo el administrador y el propietario gestionan los cupones y los clientes.",
    "pt": "Só o administrador e o proprietário gerem os cupões e os clientes."
  },
  "Code invalide (3 à 24 lettres, chiffres ou tirets)": {
    "en": "Invalid code (3 to 24 letters, digits or hyphens)",
    "es": "Código no válido (de 3 a 24 letras, cifras o guiones)",
    "pt": "Código inválido (3 a 24 letras, algarismos ou hífenes)"
  },
  "Code promo invalide": {
    "en": "Invalid promo code",
    "es": "Código promocional no válido",
    "pt": "Código promocional inválido"
  },
  "Pourcentage entre 1 et 100": {
    "en": "Percentage between 1 and 100",
    "es": "Porcentaje entre 1 y 100",
    "pt": "Percentagem entre 1 e 100"
  },
  "Nom trop court": {
    "en": "Name too short",
    "es": "Nombre demasiado corto",
    "pt": "Nome demasiado curto"
  },
  "Pourboire invalide.": {
    "en": "Invalid tip.",
    "es": "Propina no válida.",
    "pt": "Gorjeta inválida."
  },
  "Pourboire trop élevé (maximum : {0}).": {
    "en": "Tip too high (maximum: {0}).",
    "es": "Propina demasiado alta (máximo: {0}).",
    "pt": "Gorjeta demasiado elevada (máximo: {0})."
  },
  "Réservé au super administrateur de la plateforme.": {
    "en": "Reserved for the platform super administrator.",
    "es": "Reservado al superadministrador de la plataforma.",
    "pt": "Reservado ao superadministrador da plataforma."
  },
  "Aucune commission à réclamer sur cette période.": {
    "en": "No fees to request for this period.",
    "es": "No hay comisiones que reclamar en este periodo.",
    "pt": "Não há comissões a reclamar neste período."
  },
  "Demande de reversement introuvable.": {
    "en": "Remittance request not found.",
    "es": "Solicitud de reembolso no encontrada.",
    "pt": "Pedido de reembolso não encontrado."
  },
  "Seuls l'administrateur et le propriétaire de l'entreprise déclarent un paiement.": {
    "en": "Only the company administrator and owner can declare a payment.",
    "es": "Solo el administrador y el propietario de la empresa declaran un pago.",
    "pt": "Só o administrador e o proprietário da empresa declaram um pagamento."
  },
  "Cette demande n'attend pas de paiement.": {
    "en": "This request is not awaiting payment.",
    "es": "Esta solicitud no espera ningún pago.",
    "pt": "Este pedido não aguarda pagamento."
  },
  "Indiquez la référence du paiement (transaction, virement…).": {
    "en": "Enter the payment reference (transaction, transfer…).",
    "es": "Indique la referencia del pago (transacción, transferencia…).",
    "pt": "Indique a referência do pagamento (transação, transferência…)."
  },
  "Cette demande est déjà soldée ou annulée.": {
    "en": "This request is already settled or cancelled.",
    "es": "Esta solicitud ya está saldada o cancelada.",
    "pt": "Este pedido já está liquidado ou cancelado."
  },
  "Une demande payée ne peut plus être annulée.": {
    "en": "A paid request can no longer be cancelled.",
    "es": "Una solicitud pagada ya no se puede cancelar.",
    "pt": "Um pedido pago já não pode ser cancelado."
  },
  "Commission introuvable.": {
    "en": "Fee not found.",
    "es": "Comisión no encontrada.",
    "pt": "Comissão não encontrada."
  },
  "Seule une commission pas encore réclamée peut être abandonnée.": {
    "en": "Only a fee not yet requested can be waived.",
    "es": "Solo se puede condonar una comisión aún no reclamada.",
    "pt": "Só uma comissão ainda não reclamada pode ser perdoada."
  },
  "Ce moyen de paiement n'est pas disponible dans ce pays.": {
    "en": "This payment method is not available in this country.",
    "es": "Este medio de pago no está disponible en este país.",
    "pt": "Este meio de pagamento não está disponível neste país."
  },
  "Ce moyen de paiement n'est pas encore activé. Encaissez en espèces.": {
    "en": "This payment method is not enabled yet. Take cash instead.",
    "es": "Este medio de pago aún no está activado. Cobre en efectivo.",
    "pt": "Este meio de pagamento ainda não está ativado. Receba em dinheiro."
  },
  "Cette commande est déjà réglée.": {
    "en": "This order is already paid.",
    "es": "Este pedido ya está pagado.",
    "pt": "Este pedido já está pago."
  },
  "Cette commande ne vous appartient pas.": {
    "en": "This order does not belong to you.",
    "es": "Este pedido no le pertenece.",
    "pt": "Este pedido não lhe pertence."
  },
  "Cette conversation ne vous concerne pas.": {
    "en": "This conversation is not yours.",
    "es": "Esta conversación no le concierne.",
    "pt": "Esta conversa não lhe diz respeito."
  },
  "La conversation de cette commande est close.": {
    "en": "The conversation for this order is closed.",
    "es": "La conversación de este pedido está cerrada.",
    "pt": "A conversa deste pedido está encerrada."
  },
  "Message trop long (1000 caractères maximum).": {
    "en": "Message too long (1,000 characters maximum).",
    "es": "Mensaje demasiado largo (1000 caracteres máximo).",
    "pt": "Mensagem demasiado longa (máximo de 1000 caracteres)."
  },
  "Message vide.": {
    "en": "Empty message.",
    "es": "Mensaje vacío.",
    "pt": "Mensagem vazia."
  },
  "Numéro de téléphone requis pour le mobile money.": {
    "en": "Phone number required for mobile money.",
    "es": "Número de teléfono obligatorio para el dinero móvil.",
    "pt": "Número de telefone obrigatório para o dinheiro móvel."
  },
  "Simulation : le client paierait par carte sur la page sécurisée du prestataire. Validez ou refusez le paiement.": {
    "en": "Simulation: the customer would pay by card on the provider's secure page. Approve or decline the payment.",
    "es": "Simulación: el cliente pagaría con tarjeta en la página segura del proveedor. Valide o rechace el pago.",
    "pt": "Simulação: o cliente pagaria com cartão na página segura do prestador. Valide ou recuse o pagamento."
  },
  "Compte introuvable.": {
    "en": "Account not found.",
    "es": "Cuenta no encontrada.",
    "pt": "Conta não encontrada."
  },
  "Cet identifiant est déjà utilisé. Choisissez-en un autre.": {
    "en": "This username is already taken. Choose another.",
    "es": "Este identificador ya está en uso. Elija otro.",
    "pt": "Este identificador já está a ser usado. Escolha outro."
  },
  "Cette adresse e-mail est déjà utilisée par un autre compte.": {
    "en": "This email address is already used by another account.",
    "es": "Esta dirección de correo ya la usa otra cuenta.",
    "pt": "Este endereço de e-mail já é usado por outra conta."
  },
  "Le mot de passe doit contenir au moins 8 caractères.": {
    "en": "The password must be at least 8 characters long.",
    "es": "La contraseña debe tener al menos 8 caracteres.",
    "pt": "A palavra-passe deve ter pelo menos 8 caracteres."
  },
  "Le mot de passe doit contenir au moins une lettre et un chiffre.": {
    "en": "The password must contain at least one letter and one digit.",
    "es": "La contraseña debe contener al menos una letra y una cifra.",
    "pt": "A palavra-passe deve conter pelo menos uma letra e um algarismo."
  },
  "Ce compte éditeur ne peut pas être modifié ici.": {
    "en": "This publisher account cannot be changed here.",
    "es": "Esta cuenta de editor no se puede modificar aquí.",
    "pt": "Esta conta de editor não pode ser alterada aqui."
  },
  "Ce compte n'appartient à aucune entreprise.": {
    "en": "This account does not belong to any company.",
    "es": "Esta cuenta no pertenece a ninguna empresa.",
    "pt": "Esta conta não pertence a nenhuma empresa."
  },
  "Ce compte n'appartient pas à votre entreprise.": {
    "en": "This account does not belong to your company.",
    "es": "Esta cuenta no pertenece a su empresa.",
    "pt": "Esta conta não pertence à sua empresa."
  },
  "Pour votre propre compte, utilisez « Changer mon mot de passe ».": {
    "en": "For your own account, use \"Change my password\".",
    "es": "Para su propia cuenta, use «Cambiar mi contraseña».",
    "pt": "Para a sua própria conta, use «Alterar a minha palavra-passe»."
  },
  "Seul un administrateur peut modifier un autre administrateur.": {
    "en": "Only an administrator can change another administrator.",
    "es": "Solo un administrador puede modificar a otro administrador.",
    "pt": "Só um administrador pode alterar outro administrador."
  },
  "Un gérant ne gère que les serveurs, cuisiniers et caissiers.": {
    "en": "A manager only manages waiters, cooks and cashiers.",
    "es": "Un gerente solo gestiona camareros, cocineros y cajeros.",
    "pt": "Um gerente só gere empregados de mesa, cozinheiros e caixas."
  },
  "Cet employé ne travaille pas dans vos établissements.": {
    "en": "This employee does not work in your restaurants.",
    "es": "Este empleado no trabaja en sus establecimientos.",
    "pt": "Este funcionário não trabalha nos seus estabelecimentos."
  },
  "Votre rôle ne permet pas de gérer les identifiants.": {
    "en": "Your role does not allow managing logins.",
    "es": "Su rol no permite gestionar los identificadores.",
    "pt": "A sua função não permite gerir os identificadores."
  },
  "Indiquez un e-mail, ou un identifiant et un mot de passe.": {
    "en": "Enter an email, or a username and a password.",
    "es": "Indique un correo, o un identificador y una contraseña.",
    "pt": "Indique um e-mail, ou um identificador e uma palavra-passe."
  },
  "Rien à modifier.": {
    "en": "Nothing to change.",
    "es": "Nada que modificar.",
    "pt": "Nada a alterar."
  },
  "Cet opérateur n'est pas proposé dans le pays de l'établissement.": {
    "en": "This operator is not available in the restaurant's country.",
    "es": "Este operador no está disponible en el país del establecimiento.",
    "pt": "Este operador não está disponível no país do estabelecimento."
  },
  "Aucun compte enregistré pour cet opérateur.": {
    "en": "No account saved for this operator.",
    "es": "Ninguna cuenta registrada para este operador.",
    "pt": "Nenhuma conta registada para este operador."
  },
  "Opérateur injoignable, réessayez.": {
    "en": "Operator unreachable, try again.",
    "es": "Operador inaccesible, vuelva a intentarlo.",
    "pt": "Operador inacessível, tente novamente."
  },
  "Le client valide le paiement Orange Money sur la page sécurisée (code reçu par SMS).": {
    "en": "The customer approves the Orange Money payment on the secure page (code received by SMS).",
    "es": "El cliente valida el pago Orange Money en la página segura (código recibido por SMS).",
    "pt": "O cliente valida o pagamento Orange Money na página segura (código recebido por SMS)."
  },
  "Le client scanne le QR code ou ouvre le lien Wave pour payer.": {
    "en": "The customer scans the QR code or opens the Wave link to pay.",
    "es": "El cliente escanea el código QR o abre el enlace de Wave para pagar.",
    "pt": "O cliente digitaliza o código QR ou abre a ligação Wave para pagar."
  },
  "Le client reçoit une demande sur son téléphone et la valide avec son code MoMo.": {
    "en": "The customer receives a request on their phone and approves it with their MoMo PIN.",
    "es": "El cliente recibe una solicitud en su teléfono y la valida con su código MoMo.",
    "pt": "O cliente recebe um pedido no telemóvel e valida-o com o seu código MoMo."
  },
  "Connexion à Orange Money réussie.": {
    "en": "Connected to Orange Money.",
    "es": "Conexión a Orange Money correcta.",
    "pt": "Ligação à Orange Money bem-sucedida."
  },
  "Connexion à Wave réussie.": {
    "en": "Connected to Wave.",
    "es": "Conexión a Wave correcta.",
    "pt": "Ligação à Wave bem-sucedida."
  },
  "Connexion à MTN MoMo réussie.": {
    "en": "Connected to MTN MoMo.",
    "es": "Conexión a MTN MoMo correcta.",
    "pt": "Ligação à MTN MoMo bem-sucedida."
  },
  "Wave a refusé la clé API.": {
    "en": "Wave rejected the API key.",
    "es": "Wave rechazó la clave API.",
    "pt": "A Wave recusou a chave API."
  },
  "Test impossible, réessayez.": {
    "en": "Test failed, try again.",
    "es": "Prueba imposible, vuelva a intentarlo.",
    "pt": "Teste impossível, tente novamente."
  }
};

/** What an online payment provider must do. Paymob is the first; see paymob.ts. */
export interface Checkout { url: string; providerRef: string }

export interface WebhookEvent {
  transactionId: string;
  orderId: string;
  providerOrder: string;
  amountCents: number;
  currency: string;
  success: boolean;
  refunded: boolean;
  voided: boolean;
  parent: boolean;
}

export interface PaymentProvider {
  readonly name: string;
  createCheckout(order: { id: string; finalPrice: number }, payer: { name?: string; email?: string; phone?: string }): Promise<Checkout>;
  verifyWebhook(input: { hmac: string; body: any }): { valid: false } | { valid: true; event: WebhookEvent };
  refund(transactionId: string, amountEgp: number): Promise<{ refundId: string }>;
}

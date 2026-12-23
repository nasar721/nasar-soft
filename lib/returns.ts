import { Invoice, InvoiceReturn, InvoiceReturnItem } from '../types.ts';

export interface ReturnRequestLine {
  productId: string;
  quantity: number;
}

export interface BuildInvoiceReturnInput {
  invoice: Invoice;
  priorReturns: InvoiceReturn[];
  lines: ReturnRequestLine[];
  settlement: InvoiceReturn['settlement'];
  notes?: string;
  now?: Date;
}

const money = (value: number): number => Math.round((value + Number.EPSILON) * 100) / 100;

/**
 * Builds a validated return document without mutating invoice, inventory, or ledger state.
 * The caller must persist the return and post its balanced journal atomically.
 */
export function buildInvoiceReturn(input: BuildInvoiceReturnInput): InvoiceReturn {
  const { invoice, priorReturns, lines, settlement } = input;
  if (!invoice?.id || !Array.isArray(invoice.items) || invoice.items.length === 0) {
    throw new Error('الفاتورة الأصلية غير صالحة أو لا تحتوي على أصناف.');
  }
  if (!Array.isArray(lines) || lines.length === 0) {
    throw new Error('أضف صنفاً واحداً على الأقل للمرتجع.');
  }

  const expectedType = invoice.type === 'SALE' ? 'SALE_RETURN' : 'SUPPLY_RETURN';
  const validSettlements = invoice.type === 'SALE'
    ? ['CASH_REFUND', 'CUSTOMER_CREDIT']
    : ['CASH_RECEIVED', 'SUPPLIER_CREDIT'];
  if (!validSettlements.includes(settlement)) {
    throw new Error('طريقة تسوية المرتجع لا تتوافق مع نوع الفاتورة.');
  }

  const requested = new Map<string, number>();
  for (const line of lines) {
    if (!line.productId || !Number.isFinite(line.quantity) || line.quantity <= 0) {
      throw new Error('تحقق من المنتج والكمية المدخلة.');
    }
    requested.set(line.productId, (requested.get(line.productId) ?? 0) + line.quantity);
  }

  const returnItems: InvoiceReturnItem[] = [];
  for (const [productId, quantity] of requested) {
    const original = invoice.items.find(item => item.productId === productId);
    if (!original) throw new Error('يوجد صنف غير تابع للفاتورة الأصلية.');
    const alreadyReturned = priorReturns
      .filter(row => row.originalInvoiceId === invoice.id)
      .flatMap(row => row.items)
      .filter(item => item.productId === productId)
      .reduce((sum, item) => sum + item.quantity, 0);
    const remaining = original.quantity - alreadyReturned;
    if (quantity > remaining + 1e-9) {
      throw new Error('الكمية المرتجعة تتجاوز المتبقي للصنف ' + original.name + '. المتبقي: ' + Math.max(0, remaining));
    }

    const ratio = quantity / original.quantity;
    const unitCostAtSale = invoice.type === 'SALE' ? original.unitCostAtSale : original.unitCostAtPurchase;
    if (!Number.isFinite(unitCostAtSale) || unitCostAtSale < 0) {
      throw new Error('لا يمكن إرجاع الصنف ' + original.name + ': لا تتوفر تكلفة تاريخية موثوقة لهذه الفاتورة القديمة.');
    }
    const subtotal = money(original.price * quantity);
    const discount = money(original.discount * ratio);
    const taxAmount = money(original.taxAmount * ratio);
    const total = money(subtotal - discount + taxAmount);
    returnItems.push({
      productId,
      name: original.name,
      quantity,
      unitPrice: original.price,
      subtotal,
      discount,
      taxAmount,
      total,
      unitCostAtSale,
      costTotal: money(unitCostAtSale * quantity)
    });
  }

  const subtotal = money(returnItems.reduce((sum, item) => sum + item.subtotal, 0));
  const totalDiscount = money(returnItems.reduce((sum, item) => sum + item.discount, 0));
  const totalTax = money(returnItems.reduce((sum, item) => sum + item.taxAmount, 0));
  const total = money(subtotal - totalDiscount + totalTax);
  if (!(total > 0) || !Number.isFinite(total)) throw new Error('قيمة المرتجع غير صالحة.');

  const now = input.now ?? new Date();
  return {
    id: 'ret_' + invoice.id + '_' + now.getTime(),
    number: 'RT-' + now.getTime().toString().slice(-6),
    originalInvoiceId: invoice.id,
    originalInvoiceNumber: invoice.number,
    type: expectedType,
    date: now.toISOString(),
    partyId: invoice.partyId,
    partyName: invoice.partyName,
    items: returnItems,
    subtotal,
    totalDiscount,
    totalTax,
    total,
    settlement,
    notes: input.notes
  };
}

/** Calculates the remaining returnable quantity for one product on an invoice. */
export function getReturnableQuantity(
  invoice: Invoice,
  priorReturns: InvoiceReturn[],
  productId: string
): number {
  const original = invoice.items.find(item => item.productId === productId);
  if (!original) return 0;
  const returned = priorReturns
    .filter(row => row.originalInvoiceId === invoice.id)
    .flatMap(row => row.items)
    .filter(item => item.productId === productId)
    .reduce((sum, item) => sum + item.quantity, 0);
  return Math.max(0, original.quantity - returned);
}

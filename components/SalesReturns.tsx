import React, { useMemo, useState } from 'react';
import { Invoice, InvoiceReturn } from '../types.ts';
import { getReturnableQuantity, ReturnRequestLine } from '../lib/returns.ts';

interface SalesReturnsProps {
  invoices: Invoice[];
  returns: InvoiceReturn[];
  onCreateReturn: (
    invoice: Invoice,
    lines: ReturnRequestLine[],
    settlement: 'CASH_REFUND' | 'CUSTOMER_CREDIT',
    notes?: string
  ) => boolean;
}

const round2 = (value: number) => Math.round((value + Number.EPSILON) * 100) / 100;
const money = (value: number) => value.toLocaleString('ar', { maximumFractionDigits: 2 });

export default function SalesReturns({ invoices, returns, onCreateReturn }: SalesReturnsProps) {
  const salesInvoices = invoices.filter(invoice => invoice.type === 'SALE');
  const [invoiceId, setInvoiceId] = useState('');
  const [quantities, setQuantities] = useState<Record<string, string>>({});
  const [settlement, setSettlement] = useState<'CASH_REFUND' | 'CUSTOMER_CREDIT'>('CASH_REFUND');
  const [notes, setNotes] = useState('');

  const invoice = salesInvoices.find(row => row.id === invoiceId) ?? null;
  const duplicateProducts = useMemo(() => {
    if (!invoice) return false;
    return new Set(invoice.items.map(item => item.productId)).size !== invoice.items.length;
  }, [invoice]);

  const requestedLines = useMemo(() => Object.entries(quantities)
    .map(([productId, raw]) => ({ productId, quantity: Number(raw) }))
    .filter(line => Number.isFinite(line.quantity) && line.quantity > 0), [quantities]);

  const requestedTotal = useMemo(() => {
    if (!invoice) return 0;
    const amounts = requestedLines.reduce((totals, line) => {
      const item = invoice.items.find(row => row.productId === line.productId);
      if (!item) return totals;
      const ratio = line.quantity / item.quantity;
      totals.subtotal += round2(item.price * line.quantity);
      totals.discount += round2(item.discount * ratio);
      totals.tax += round2(item.taxAmount * ratio);
      return totals;
    }, { subtotal: 0, discount: 0, tax: 0 });
    return round2(round2(amounts.subtotal) - round2(amounts.discount) + round2(amounts.tax));
  }, [invoice, requestedLines]);

  const availableSettlement = useMemo(() => {
    if (!invoice) return 0;
    const used = returns
      .filter(row => row.originalInvoiceId === invoice.id && row.settlement === settlement)
      .reduce((sum, row) => sum + row.total, 0);
    const original = settlement === 'CASH_REFUND' ? invoice.paidAmount : invoice.balanceAmount;
    return Math.max(0, original - used);
  }, [invoice, returns, settlement]);

  const hasLegacyCost = Boolean(invoice && requestedLines.some(line => {
    const item = invoice.items.find(row => row.productId === line.productId);
    return !item || !Number.isFinite(item.unitCostAtSale) || (item.unitCostAtSale ?? -1) < 0;
  }));

  const submit = () => {
    if (!invoice || requestedLines.length === 0 || duplicateProducts || hasLegacyCost) return;
    const saved = onCreateReturn(invoice, requestedLines, settlement, notes.trim() || undefined);
    if (!saved) return;
    setQuantities({});
    setNotes('');
    setInvoiceId('');
  };

  return (
    <div className="space-y-5 pb-24">
      <div className="rounded-3xl bg-white border border-slate-100 p-6 space-y-3">
        <h3 className="text-lg font-black text-slate-800">مرتجع مبيعات</h3>
        <p className="text-xs leading-6 text-slate-500">اختر فاتورة مبيعات أصلية، ثم حدد الكميات المراد إرجاعها. لا يسمح النظام بتجاوز الكميات المتبقية أو تسوية مبلغ أكبر من الجزء المدفوع أو الآجل المتاح.</p>
        <label className="block text-xs font-bold text-slate-600">الفاتورة الأصلية</label>
        <select
          value={invoiceId}
          onChange={event => { setInvoiceId(event.target.value); setQuantities({}); }}
          className="w-full rounded-2xl bg-slate-50 border border-slate-200 p-4 text-sm font-bold"
        >
          <option value="">اختر فاتورة مبيعات</option>
          {salesInvoices.map(row => (
            <option key={row.id} value={row.id}>{row.number} — {row.partyName} — {money(row.total)}</option>
          ))}
        </select>
      </div>

      <div className="rounded-3xl bg-white border border-slate-100 p-6 space-y-3">
        <h4 className="font-black text-slate-800">سجل مرتجعات المبيعات</h4>
        {returns.filter(row => row.type === 'SALE_RETURN').length === 0 ? (
          <p className="text-xs text-slate-400">لا توجد مرتجعات مبيعات مسجلة.</p>
        ) : returns.filter(row => row.type === 'SALE_RETURN').map(row => (
          <div key={row.id} className="flex items-center justify-between gap-3 border-t border-slate-100 pt-3">
            <div>
              <p className="text-xs font-black text-slate-700">{row.number} — {row.partyName}</p>
              <p className="text-[11px] text-slate-400">الفاتورة #{row.originalInvoiceNumber} · {new Date(row.date).toLocaleDateString('ar')}</p>
            </div>
            <strong className="text-sm text-emerald-700">{money(row.total)}</strong>
          </div>
        ))}
      </div>

      {invoice && (
        <>
          <div className="rounded-3xl bg-white border border-slate-100 p-6 space-y-4">
            <div className="flex justify-between gap-3">
              <div>
                <p className="font-black text-slate-800">#{invoice.number}</p>
                <p className="text-xs text-slate-500 mt-1">{invoice.partyName}</p>
              </div>
              <div className="text-left text-xs">
                <p className="text-slate-500">إجمالي الفاتورة</p>
                <p className="font-black text-slate-800">{money(invoice.total)}</p>
              </div>
            </div>
            {duplicateProducts && (
              <p className="rounded-xl bg-amber-50 text-amber-800 p-3 text-xs leading-5">تحتوي هذه الفاتورة على تكرار للصنف نفسه في أكثر من سطر. أوقفنا المرتجع لهذه الفاتورة مؤقتاً لتجنب احتساب كميات أو تكاليف غير دقيقة.</p>
            )}
            {invoice.items.map((item, index) => {
              const remaining = getReturnableQuantity(invoice, returns, item.productId);
              return (
                <div key={item.productId + '_' + index} className="border-t border-slate-100 pt-4 space-y-2">
                  <div className="flex justify-between gap-3">
                    <span className="text-sm font-bold text-slate-700">{item.name}</span>
                    <span className="text-xs text-slate-500">المتبقي للإرجاع: {money(remaining)}</span>
                  </div>
                  <div className="flex items-center justify-between gap-4">
                    <span className="text-xs text-slate-500">الكمية الأصلية: {money(item.quantity)}</span>
                    <input
                      type="number"
                      min="0"
                      max={remaining}
                      step="0.001"
                      disabled={remaining <= 0 || duplicateProducts}
                      value={quantities[item.productId] ?? ''}
                      onChange={event => setQuantities(prev => ({ ...prev, [item.productId]: event.target.value }))}
                      placeholder="كمية المرتجع"
                      className="w-36 rounded-xl bg-slate-50 border border-slate-200 p-3 text-sm font-bold text-left"
                    />
                  </div>
                  {item.unitCostAtSale === undefined && <p className="text-[11px] text-amber-700">لا توجد تكلفة تاريخية محفوظة لهذا الصنف؛ لا يمكن إرجاعه محاسبياً بأمان.</p>}
                </div>
              );
            })}
          </div>

          <div className="rounded-3xl bg-white border border-slate-100 p-6 space-y-4">
            <h4 className="font-black text-slate-800">طريقة التسوية</h4>
            <div className="grid grid-cols-2 gap-3">
              <button type="button" onClick={() => setSettlement('CASH_REFUND')} className={`rounded-2xl p-4 text-xs font-black border ${settlement === 'CASH_REFUND' ? 'border-emerald-500 bg-emerald-50 text-emerald-700' : 'border-slate-200 text-slate-500'}`}>رد نقدي</button>
              <button type="button" onClick={() => setSettlement('CUSTOMER_CREDIT')} className={`rounded-2xl p-4 text-xs font-black border ${settlement === 'CUSTOMER_CREDIT' ? 'border-blue-500 bg-blue-50 text-blue-700' : 'border-slate-200 text-slate-500'}`}>تخفيض ذمة العميل</button>
            </div>
            <div className="flex justify-between text-xs"><span className="text-slate-500">المتاح لهذه التسوية</span><strong>{money(availableSettlement)}</strong></div>
            <div className="flex justify-between text-sm border-t pt-4"><span className="font-bold text-slate-600">قيمة المرتجع التقديرية</span><strong className="text-lg">{money(requestedTotal)}</strong></div>
            <textarea value={notes} onChange={event => setNotes(event.target.value)} rows={2} placeholder="ملاحظات (اختياري)" className="w-full rounded-2xl bg-slate-50 border border-slate-200 p-4 text-sm" />
            {requestedTotal > availableSettlement + 0.01 && <p className="text-xs text-rose-600">قيمة المرتجع تتجاوز المبلغ المتاح لطريقة التسوية المختارة. اختر طريقة أخرى أو قلّل الكمية.</p>}
            {hasLegacyCost && <p className="text-xs text-amber-700">تحتوي الكميات المحددة على صنف بلا تكلفة تاريخية؛ لن يتم ترحيل المرتجع.</p>}
            <button type="button" onClick={submit} disabled={requestedLines.length === 0 || duplicateProducts || hasLegacyCost || requestedTotal <= 0 || requestedTotal > availableSettlement + 0.01} className="w-full rounded-2xl bg-slate-900 text-white p-4 font-black text-sm disabled:opacity-40 disabled:cursor-not-allowed">اعتماد مرتجع المبيعات</button>
          </div>
        </>
      )}
    </div>
  );
}
